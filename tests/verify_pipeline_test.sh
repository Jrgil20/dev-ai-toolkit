#!/usr/bin/env bash
# Tests para skills/anti-slop-pipeline/scripts/verify-pipeline.sh.
# Ejecución: bash tests/verify_pipeline_test.sh (sin red ni dependencias externas).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/anti-slop-pipeline/scripts/verify-pipeline.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_pipe() {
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

# --- 1. Todos pasan -> sale 0 y RESULTADO: OK
cat > "$WORK/ok.conf" <<'EOF'
# comentario
1 | lint | echo ok-lint
2 | review | echo ok-review
3 | tests | echo ok-tests
4 | integ | echo ok-integ
EOF

run_pipe --config "$WORK/ok.conf"
check "todo OK: sale 0" test "$CODE" -eq 0
check "todo OK: imprime PASS L1" contains "$OUT" "[PASS] L1 lint"
check "todo OK: imprime PASS L4" contains "$OUT" "[PASS] L4 integ"
check "todo OK: imprime RESULTADO: OK" contains "$OUT" "RESULTADO: OK"

# --- 2. Falla en L1 corre todos los checks de L1 pero salta L3 con [SKIP]
cat > "$WORK/fail_l1.conf" <<'EOF'
1 | check-a | echo fallo-a && exit 1
1 | check-b | echo ok-b
3 | slow-test | echo no-deberia-correr
EOF

run_pipe --config "$WORK/fail_l1.conf" --log "$WORK/history.tsv"
check "falla L1: sale 1" test "$CODE" -eq 1
check "falla L1: reporta FAIL en check-a" contains "$OUT" "[FAIL] L1 check-a"
check "falla L1: ejecuta check-b de la misma capa" contains "$OUT" "[PASS] L1 check-b"
check "falla L1: marca L3 como SKIP" contains "$OUT" "[SKIP] L3 slow-test"
check "falla L1: imprime tail del fallo" contains "$OUT" "fallo-a"
check "falla L1: imprime RESULTADO: FALLA en capa 1 (1 de 2 checks fallaron)" contains "$OUT" "RESULTADO: FALLA en capa 1 (1 de 2 checks fallaron)"

# Verificar TSV generado por --log
LOG_CONTENT="$(cat "$WORK/history.tsv")"
check "--log: escribe 3 filas TSV" test "$(wc -l < "$WORK/history.tsv" | tr -d ' ')" -eq 3
check "--log: registra FAIL para check-a" contains "$LOG_CONTENT" $'\tL1\tcheck-a\tFAIL\t'
check "--log: registra PASS para check-b" contains "$LOG_CONTENT" $'\tL1\tcheck-b\tPASS\t'
check "--log: registra SKIP para slow-test" contains "$LOG_CONTENT" $'\tL3\tslow-test\tSKIP\t'

# --- 3. --max-layer limita capas
run_pipe --config "$WORK/ok.conf" --max-layer 2
check "--max-layer 2: sale 0" test "$CODE" -eq 0
check "--max-layer 2: ejecuta L2" contains "$OUT" "[PASS] L2 review"
check "--max-layer 2: omite L3" lacks "$OUT" "L3 tests"

# --- 4. --only-layer ejecuta solo esa capa
run_pipe --config "$WORK/ok.conf" --only-layer 3
check "--only-layer 3: sale 0" test "$CODE" -eq 0
check "--only-layer 3: ejecuta L3" contains "$OUT" "[PASS] L3 tests"
check "--only-layer 3: omite L1" lacks "$OUT" "L1 lint"

# --- 5. --timeout 1 corta un sleep 3 y cuenta como FAIL
cat > "$WORK/timeout.conf" <<'EOF'
1 | slow | sleep 3
EOF
if command -v timeout >/dev/null 2>&1; then
  run_pipe --config "$WORK/timeout.conf" --timeout 1
  check "--timeout 1: sale 1" test "$CODE" -eq 1
  check "--timeout 1: marca FAIL con timeout" contains "$OUT" "[FAIL] L1 slow"
  check "--timeout 1: indica timeout 1s" contains "$OUT" "timeout 1s"
else
  echo "SKIP: binario timeout no disponible"
fi

# --- 6. Línea malformada -> sale 2
cat > "$WORK/bad.conf" <<'EOF'
1 | sin-comando
EOF
run_pipe --config "$WORK/bad.conf"
check "línea malformada: sale 2" test "$CODE" -eq 2
check "línea malformada: explica error" contains "$ERR" "malformada"

# --- 7. Capa fuera de rango -> sale 2
cat > "$WORK/bad_layer.conf" <<'EOF'
9 | fuera | echo x
EOF
run_pipe --config "$WORK/bad_layer.conf"
check "capa 9 inválida: sale 2" test "$CODE" -eq 2

# --- 8. Archivo inexistente -> sale 2
run_pipe --config "$WORK/no-existe.conf"
check "config inexistente: sale 2" test "$CODE" -eq 2

echo "verify_pipeline_test: $passed passed, $failed failed"
(( failed == 0 ))
