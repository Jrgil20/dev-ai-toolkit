#!/usr/bin/env bash
# Tests de skills/anti-slop-pipeline/scripts/mutmut-gate.py con estadísticas sintéticas.
# Uso: bash tests/mutmut_gate_test.sh   (no necesita mutmut)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/skills/anti-slop-pipeline/scripts/mutmut-gate.py"
[[ -f "$S" ]] || { echo "FAIL: no existe $S"; exit 1; }  # python3 sin script también sale con 2
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
passed=0; failed=0
# caso DESCRIPCIÓN CÓDIGO CAMPOS [ARGS]: CAMPOS modifica un JSON base de 80 killed, 20 survived, total 100
caso() {
  local desc="$1" want="$2" rc; python3 - "$3" > "$WORK/s.json" <<'PY'
import json, sys
d = dict(killed=80, survived=20, total=100, no_tests=0, skipped=0, suspicious=0, timeout=0, check_was_interrupted_by_user=0, segfault=0, pytest_error=0)
d.update(json.loads(sys.argv[1])); print(json.dumps(d))
PY
  OUT="$(python3 "$S" --stats "$WORK/s.json" "${@:4}" 2>&1)"; rc=$?
  if [[ "$rc" -eq "$want" && "$OUT" != *Traceback* ]]; then passed=$((passed+1)); else failed=$((failed+1)); echo "FAIL: $desc (código $rc): $OUT"; fi
}
raw() { printf '%s' "$2" > "$WORK/s.json"; OUT="$(python3 "$S" --stats "$WORK/s.json" 2>&1)"; local rc=$?
  if [[ "$rc" -eq 2 && "$OUT" != *Traceback* ]]; then passed=$((passed+1)); else failed=$((failed+1)); echo "FAIL: $1 (código $rc): $OUT"; fi; }

caso "80 % exacto pasa" 0 '{}'
caso "79 % falla" 1 '{"killed":79,"survived":21}'
caso "79,99 % no se redondea a 80" 1 '{"killed":7999,"survived":2001,"total":10000}'
caso "--min-score se aplica" 1 '{}' --min-score 90
caso "timeout cuenta como detectado" 0 '{"killed":70,"timeout":10}'
caso "sin tests cuenta como no detectado" 1 '{"killed":80,"survived":0,"no_tests":40,"total":120}'
caso "suspicious, segfault y pytest_error no cuentan como detectados" 1 '{"killed":70,"survived":0,"suspicious":10,"segfault":10,"pytest_error":10}'
caso "mutantes sin revisar cuentan como no detectados" 1 '{"total":200}'
caso "skipped queda fuera del total" 0 '{"killed":8,"survived":2,"skipped":90}'
caso "0 mutantes no es éxito" 2 '{"killed":0,"survived":0,"total":0}'
caso "todo skipped no es éxito" 2 '{"killed":0,"survived":0,"skipped":100}'
caso "corrida interrumpida no es éxito" 2 '{"check_was_interrupted_by_user":1}'
caso "más detectados que evaluados no es éxito" 2 '{"killed":500}'
caso "campo de otro tipo" 2 '{"killed":"80"}'
caso "booleano en lugar de número" 2 '{"killed":true}'
caso "número negativo" 2 '{"skipped":-5}'
caso "--min-score 0 se rechaza" 2 '{}' --min-score 0
caso "--min-score nan se rechaza" 2 '{}' --min-score nan
raw "JSON roto" '{"killed":'
raw "JSON que no es un objeto" '[]'
raw "faltan campos" '{"killed":100,"total":100}'
raw "archivo vacío" ''
rm "$WORK/s.json"; python3 "$S" --stats "$WORK/s.json" >/dev/null 2>&1
if [[ $? -eq 2 ]]; then passed=$((passed+1)); else failed=$((failed+1)); echo "FAIL: falta el archivo"; fi

echo "$passed passed, $failed failed"
(( failed == 0 ))
