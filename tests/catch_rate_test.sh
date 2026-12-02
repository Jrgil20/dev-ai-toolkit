#!/usr/bin/env bash
# Tests para skills/verification-metrics/scripts/catch-rate.sh.
# Ejecución: bash tests/catch_rate_test.sh (sin red ni dependencias externas).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/verification-metrics/scripts/catch-rate.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_cmd() {
  OUT="$(bash "$SCRIPT" "$@" 2>"$WORK/stderr")"
  CODE=$?
  ERR="$(cat "$WORK/stderr")"
}

check() {
  local desc="$1"; shift
  if "$@"; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "FAIL: $desc"
  fi
}
contains() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }

cat > "$WORK/ledger.csv" <<'EOF'
fecha,id,detectado_por,capa,descripcion,regla_agregada
2026-10-15,PR-10,humano,revision,Bug viejo sin regla,no
2026-11-05,PR-20,pipeline,L1,Import prohibido en domain,n/a
2026-11-10,PR-21,pipeline,L3,Mutante sobreviviente en descuento,n/a
2026-11-12,PR-22,pipeline,L4,Constraint UNIQUE en PostgreSQL,n/a
2026-11-18,PR-23,humano,revision,Endpoint sin requireSession,si
2026-11-25,PR-24,humano,revision,"Casteo req.body as DTO, sin Zod",no
EOF

# --- 1. Total completo: 3 pipeline, 3 humano -> 50.0%, deuda=2 (PR-10 y PR-24)
run_cmd "$WORK/ledger.csv"
check "completo: sale 0" test "$CODE" -eq 0
check "completo: tasa 50.0%" contains "$OUT" "50.0%"
check "completo: muestra 6 eventos (3/3)" contains "$OUT" "6 (pipeline: 3 | humano: 3)"
check "completo: deuda tiene 2 pendientes" contains "$OUT" "Deuda de trinquete (2 pendiente(s))"
check "completo: incluye PR-24 en deuda" contains "$OUT" "[PR-24]"
check "completo: excluye PR-23 (regla_agregada=si) de deuda" lacks "$OUT" "[PR-23]"

# --- 2. Filtro --since 2026-11-01: 3 pipeline, 2 humano -> 60.0%, deuda=1 (PR-24)
run_cmd "$WORK/ledger.csv" --since 2026-11-01
check "--since: sale 0" test "$CODE" -eq 0
check "--since: tasa 60.0%" contains "$OUT" "60.0%"
check "--since: deuda 1 pendiente" contains "$OUT" "Deuda de trinquete (1 pendiente(s))"
check "--since: excluye PR-10 viejo" lacks "$OUT" "[PR-10]"

# --- 3. --min-rate por encima -> sale 1; por debajo -> sale 0
run_cmd "$WORK/ledger.csv" --since 2026-11-01 --min-rate 75
check "--min-rate 75 con 60%: sale 1" test "$CODE" -eq 1
check "--min-rate 75: informa umbral en stderr" contains "$ERR" "UMBRAL NO CUMPLIDO"

run_cmd "$WORK/ledger.csv" --since 2026-11-01 --min-rate 60
check "--min-rate 60 con 60%: sale 0" test "$CODE" -eq 0

# --- 4. Encabezado inválido -> sale 2
printf 'date,id,who,layer,desc,rule\n2026-11-01,1,pipeline,L1,x,n/a\n' > "$WORK/bad.csv"
run_cmd "$WORK/bad.csv"
check "encabezado inválido: sale 2" test "$CODE" -eq 2
check "encabezado inválido: explica error" contains "$ERR" "encabezado inválido"

# --- 5. Archivo inexistente -> sale 2
run_cmd "$WORK/no-existe.csv"
check "archivo inexistente: sale 2" test "$CODE" -eq 2

echo "catch_rate_test: $passed passed, $failed failed"
(( failed == 0 ))
