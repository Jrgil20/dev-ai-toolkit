#!/usr/bin/env bash
# Tests para skills/mutation-testing/scripts/survivors-report.py.
# Ejecución: bash tests/survivors_report_test.sh (sin red ni dependencias externas).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/mutation-testing/scripts/survivors-report.py"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_py() {
  OUT="$(python3 "$SCRIPT" "$@" 2>"$WORK/stderr")"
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

# Fixture: 6 Killed, 1 Timeout, 2 Survived, 1 NoCoverage, 1 Ignored -> detected=7, evaluable=10 -> 70.0%
cat > "$WORK/report.json" <<'EOF'
{
  "schemaVersion": "1",
  "thresholds": { "high": 80, "low": 60 },
  "files": {
    "src/domain/pricing.ts": {
      "language": "ts",
      "source": "",
      "mutants": [
        {"id": "1", "mutatorName": "ArithmeticOperator", "status": "Killed", "location": {"start": {"line": 10}}},
        {"id": "2", "mutatorName": "ArithmeticOperator", "status": "Killed", "location": {"start": {"line": 11}}},
        {"id": "3", "mutatorName": "ConditionalExpression", "status": "Killed", "location": {"start": {"line": 12}}},
        {"id": "4", "mutatorName": "ConditionalExpression", "status": "Killed", "location": {"start": {"line": 13}}},
        {"id": "5", "mutatorName": "BooleanLiteral", "status": "Killed", "location": {"start": {"line": 14}}},
        {"id": "6", "mutatorName": "BooleanLiteral", "status": "Killed", "location": {"start": {"line": 15}}},
        {"id": "7", "mutatorName": "ConditionalExpression", "status": "Timeout", "location": {"start": {"line": 16}}},
        {"id": "8", "mutatorName": "EqualityOperator", "replacement": ">=", "status": "Survived", "location": {"start": {"line": 22}}},
        {"id": "9", "mutatorName": "BlockStatement", "replacement": "{}", "status": "NoCoverage", "location": {"start": {"line": 30}}},
        {"id": "10", "mutatorName": "StringLiteral", "status": "Ignored", "location": {"start": {"line": 35}}}
      ]
    },
    "src/infra/logger.ts": {
      "language": "ts",
      "source": "",
      "mutants": [
        {"id": "11", "mutatorName": "StringLiteral", "replacement": "\"\"", "status": "Survived", "location": {"start": {"line": 5}}}
      ]
    }
  }
}
EOF

# --- 1. Score exacto y tabla completa
run_py "$WORK/report.json"
check "reporte normal: sale 0" test "$CODE" -eq 0
check "reporte normal: calcula 70.0% (7/10)" contains "$OUT" "70.0% (7/10 detectados)"
check "reporte normal: lista Survived en pricing.ts:22" contains "$OUT" 'src/domain/pricing.ts:22'
check "reporte normal: lista NoCoverage en pricing.ts:30" contains "$OUT" 'NoCoverage'
check "reporte normal: incluye bloque Instrucciones para el agente" contains "$OUT" "## Instrucciones para el agente"

# --- 2. --min-score por encima del score -> sale 1
run_py "$WORK/report.json" --min-score 80
check "min-score 80 con 70%: sale 1" test "$CODE" -eq 1
check "min-score 80: informa fallo en stderr" contains "$ERR" "UMBRAL NO CUMPLIDO"

# --- 3. --min-score igual al score -> sale 0
run_py "$WORK/report.json" --min-score 70
check "min-score 70 con 70%: sale 0" test "$CODE" -eq 0

# --- 4. --only filtra por regex (solo domain -> 7/9 = 77.8%)
run_py "$WORK/report.json" --only 'domain/'
check "--only: sale 0" test "$CODE" -eq 0
check "--only: recalcula score solo en domain (77.8%)" contains "$OUT" "77.8% (7/9 detectados)"
check "--only: excluye logger.ts" lacks "$OUT" "logger.ts"

# --- 5. --max limita filas
run_py "$WORK/report.json" --max 1
check "--max 1: muestra aviso de truncamiento" contains "$OUT" "Mostrando 1 de 3 mutantes"

# --- 6. Archivo inexistente -> sale 2
run_py "$WORK/no-existe.json"
check "archivo inexistente: sale 2" test "$CODE" -eq 2

# --- 7. JSON malformado -> sale 2
echo "{no es json" > "$WORK/bad.json"
run_py "$WORK/bad.json"
check "JSON malformado: sale 2" test "$CODE" -eq 2

# --- 8. JSON sin objeto files -> sale 2
echo '{"schemaVersion":"1"}' > "$WORK/nofiles.json"
run_py "$WORK/nofiles.json"
check "sin campo files: sale 2" test "$CODE" -eq 2

# --- 9. 0 mutantes evaluables con --min-score -> N/A y sale 1 (sin falso verde)
run_py "$WORK/report.json" --only 'no-coincide' --min-score 80
check "0 evaluables + --min-score: sale 1" test "$CODE" -eq 1
check "0 evaluables: reporta N/A" contains "$OUT" "N/A (0/0 detectados)"

# --- 10. location.start.line=null no lanza TypeError
cat > "$WORK/null_line.json" <<'EOF'
{
  "schemaVersion": "1",
  "files": {
    "src/a.ts": {
      "mutants": [
        {"id": "1", "mutatorName": "Test", "status": "Survived", "location": {"start": {"line": null}}}
      ]
    }
  }
}
EOF
run_py "$WORK/null_line.json"
check "line=null: sale 0 sin excepción" test "$CODE" -eq 0
check "line=null: muestra src/a.ts:0" contains "$OUT" 'src/a.ts:0'

# --- Pending: un reporte a medias no llega a 100 % ni cumple un umbral
mutants() {  # mutants <salida> <estado...>
  local out="$1" sep="" status; shift
  { printf '{"files":{"a.ts":{"mutants":['
    for status in "$@"; do printf '%s{"status":"%s"}' "$sep" "$status"; sep=","; done
    printf ']}}}'; } > "$out"
}
mutants "$WORK/pending.json" Killed Pending
run_py "$WORK/pending.json" --min-score 100
check "Pending: --min-score 100 sale 1" test "$CODE" -eq 1
check "Pending: cuenta como no detectado" contains "$OUT" "50.0% (1/2 detectados)"
check "Pending: avisa que el reporte está incompleto" contains "$OUT" "Reporte incompleto"
check "Pending: explica el fallo" contains "$ERR" "1 mutante(s) Pending"
run_py "$WORK/pending.json" --min-score 10
check "Pending: tampoco cumple un umbral bajo" test "$CODE" -eq 1
run_py "$WORK/pending.json"
check "Pending sin umbral: sale 0 y muestra el aviso" contains "$CODE $OUT" "Reporte incompleto"
check "Pending sin umbral: sale 0" test "$CODE" -eq 0
mutants "$WORK/only-pending.json" Pending
run_py "$WORK/only-pending.json" --min-score 0
check "solo Pending: sale 1 aun con umbral 0" test "$CODE" -eq 1
KILLED=(); for ((i = 0; i < 2999; i++)); do KILLED+=(Killed); done
mutants "$WORK/almost.json" "${KILLED[@]}" Pending
run_py "$WORK/almost.json"
check "Pending: el redondeo no muestra 100 %" lacks "$OUT" "100.0%"
mutants "$WORK/done.json" Killed Timeout Ignored CompileError
run_py "$WORK/done.json" --min-score 100
check "sin Pending: 100 % sigue saliendo 0" test "$CODE" -eq 0
check "sin Pending: muestra 100 %" contains "$OUT" "100.0% (2/2 detectados)"

# --- Entrada ilegible: error de uso (2), no «umbral no cumplido» (1)
printf '{"files":{"a\xf1o.ts":{"mutants":[]}}}' > "$WORK/latin1.json"
run_py "$WORK/latin1.json" --min-score 80
check "JSON no UTF-8: sale 2" test "$CODE" -eq 2
check "JSON no UTF-8: sin traza" lacks "$ERR" "Traceback"
printf '\xff\xfe{\x00}\x00' > "$WORK/utf16.json"
run_py "$WORK/utf16.json"
check "JSON UTF-16: sale 2" test "$CODE" -eq 2
head -c 200000 /dev/zero | tr '\0' '[' > "$WORK/deep.json"
run_py "$WORK/deep.json"
check "JSON con anidamiento extremo: sale 2" test "$CODE" -eq 2

echo "survivors_report_test: $passed passed, $failed failed"
(( failed == 0 ))
