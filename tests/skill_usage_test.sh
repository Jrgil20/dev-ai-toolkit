#!/usr/bin/env bash
# Tests para scripts/skill_usage.py (telemetría local de uso de skills).
# Ejecución: bash tests/skill_usage_test.sh (sin red ni dependencias externas).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/skill_usage.py"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

# Nunca se usa el HOME real: todo state-dir de estos tests vive en $WORK.
run_sc() {
  OUT="$(python3 "$SCRIPT" "$@" 2>"$WORK/stderr")"
  CODE=$?
  ERR="$(cat "$WORK/stderr")"
}

run_hook() {
  OUT="$(printf '%s' "$1" | python3 "$SCRIPT" log --from-hook --state-dir "$2" 2>"$WORK/stderr")"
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
matches() { [[ "$1" =~ $2 ]]; }
lines_of() { wc -l < "$1" | tr -d ' '; }

# Campo de la última línea JSONL registrada.
field() {
  python3 -c 'import json,sys; print(json.loads(sys.argv[1])[sys.argv[2]])' \
    "$(tail -n 1 "$1")" "$2"
}

# Evalúa una expresión Python sobre el reporte --json guardado en $OUT.
report_json() {
  printf '%s' "$OUT" | python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"
}

# --- 1. log: registro por defecto (trigger manual, commit del repo, ts UTC ISO 8601)
STATE="$WORK/state"
run_sc log --skill code-review --state-dir "$STATE"
check "log: sale 0" test "$CODE" -eq 0
check "log: crea el archivo de estado" test -f "$STATE/usage.jsonl"
check "log: escribe una línea" test "$(lines_of "$STATE/usage.jsonl")" -eq 1
check "log: guarda el skill" test "$(field "$STATE/usage.jsonl" skill)" = "code-review"
check "log: trigger por defecto manual" test "$(field "$STATE/usage.jsonl" trigger)" = "manual"
check "log: source por defecto unknown" test "$(field "$STATE/usage.jsonl" source)" = "unknown"
check "log: commit no vacío" test -n "$(field "$STATE/usage.jsonl" commit)"
check "log: commit es SHA corto o unknown" matches "$(field "$STATE/usage.jsonl" commit)" '^([0-9a-f]{7,40}|unknown)$'
check "log: ts UTC ISO 8601" matches "$(field "$STATE/usage.jsonl" ts)" '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'
check "log: registro con exactamente {ts,skill,trigger,source,commit}" test \
  "$(python3 -c 'import json,sys; print(sorted(json.loads(open(sys.argv[1]).readline())))' "$STATE/usage.jsonl")" \
  = "['commit', 'skill', 'source', 'trigger', 'ts']"
check "log: sin ruido en stdout" test -z "$OUT"
check "log: sin ruido en stderr" test -z "$ERR"

# --- 2. log: --trigger auto y --source
run_sc log --skill test-strategy --trigger auto --source claude-code --state-dir "$STATE"
check "log auto: sale 0" test "$CODE" -eq 0
check "log auto: dos líneas" test "$(lines_of "$STATE/usage.jsonl")" -eq 2
check "log auto: trigger auto" test "$(field "$STATE/usage.jsonl" trigger)" = "auto"
check "log auto: source claude-code" test "$(field "$STATE/usage.jsonl" source)" = "claude-code"

# --- 3. log: nombre inválido -> exit 2 sin escribir
run_sc log --skill "Code_Review" --state-dir "$STATE"
check "nombre inválido: sale 2" test "$CODE" -eq 2
check "nombre inválido: explica el error" contains "$ERR" "inválido"
check "nombre inválido: no escribe" test "$(lines_of "$STATE/usage.jsonl")" -eq 2

run_sc log --skill "../fuera" --state-dir "$STATE"
check "nombre con ruta: sale 2" test "$CODE" -eq 2
check "nombre con ruta: no escribe" test "$(lines_of "$STATE/usage.jsonl")" -eq 2

# --- 4. log: trigger inválido -> exit 2
run_sc log --skill code-review --trigger siempre --state-dir "$STATE"
check "trigger inválido: sale 2" test "$CODE" -eq 2
check "trigger inválido: no escribe" test "$(lines_of "$STATE/usage.jsonl")" -eq 2

# --- 5. log --from-hook: skill desde tool_input.skill, trigger auto
HOOK="$WORK/hook"
run_hook '{"tool_name":"Skill","tool_input":{"skill":"code-review"},"session_id":"x"}' "$HOOK"
check "hook válido: sale 0" test "$CODE" -eq 0
check "hook válido: escribe una línea" test "$(lines_of "$HOOK/usage.jsonl")" -eq 1
check "hook válido: skill desde tool_input.skill" test "$(field "$HOOK/usage.jsonl" skill)" = "code-review"
check "hook válido: trigger auto" test "$(field "$HOOK/usage.jsonl" trigger)" = "auto"

# fallback tool_input.name
run_hook '{"tool_input":{"name":"ddd-patterns"}}' "$HOOK"
check "hook fallback name: skill correcto" test "$(field "$HOOK/usage.jsonl" skill)" = "ddd-patterns"

# fallback skill en la raíz
run_hook '{"skill":"tech-docs"}' "$HOOK"
check "hook fallback raíz: skill correcto" test "$(field "$HOOK/usage.jsonl" skill)" = "tech-docs"

# --- 6. hook sin skill: exit 0, silencioso, sin escribir
run_hook '{"tool_name":"Skill","tool_input":{}}' "$HOOK"
check "hook sin skill: sale 0" test "$CODE" -eq 0
check "hook sin skill: no escribe" test "$(lines_of "$HOOK/usage.jsonl")" -eq 3
check "hook sin skill: stdout vacío" test -z "$OUT"
check "hook sin skill: stderr vacío" test -z "$ERR"

run_hook '{}' "$HOOK"
check "hook objeto vacío: sale 0" test "$CODE" -eq 0
check "hook objeto vacío: no escribe" test "$(lines_of "$HOOK/usage.jsonl")" -eq 3

# --- 7. hook con JSON malformado o stdin vacío: exit 0, silencioso, sin escribir
run_hook '{esto no es json' "$HOOK"
check "hook JSON roto: sale 0" test "$CODE" -eq 0
check "hook JSON roto: no escribe" test "$(lines_of "$HOOK/usage.jsonl")" -eq 3
check "hook JSON roto: stdout vacío" test -z "$OUT"
check "hook JSON roto: stderr vacío" test -z "$ERR"

run_hook '' "$HOOK"
check "hook stdin vacío: sale 0" test "$CODE" -eq 0
check "hook stdin vacío: no escribe" test "$(lines_of "$HOOK/usage.jsonl")" -eq 3

# --- 8. hook: un nombre inválido nunca rompe la sesión (exit 0, sin escribir)
run_hook '{"tool_input":{"skill":"Nope!"}}' "$HOOK"
check "hook nombre inválido: sale 0" test "$CODE" -eq 0
check "hook nombre inválido: no escribe" test "$(lines_of "$HOOK/usage.jsonl")" -eq 3

# --- 9. report legible con fixture: fechas relativas a hoy, línea rota y trigger extraño
FIX="$WORK/fixtures"
mkdir -p "$FIX"
python3 - "$FIX/usage.jsonl" <<'PY'
import datetime as dt, json, sys
now = dt.datetime.now(dt.timezone.utc)
def iso(days):
    return (now - dt.timedelta(days=days)).strftime("%Y-%m-%dT%H:%M:%SZ")
rows = [
    {"ts": iso(2), "skill": "code-review", "trigger": "auto", "source": "claude-code", "commit": "abc1234"},
    {"ts": iso(0), "skill": "code-review", "trigger": "manual", "source": "cli", "commit": "abc1234"},
    {"ts": iso(5), "skill": "test-strategy", "trigger": "auto", "source": "claude-code", "commit": "abc1234"},
    {"ts": iso(200), "skill": "test-strategy", "trigger": "auto", "source": "claude-code", "commit": "abc1234"},
]
with open(sys.argv[1], "w", encoding="utf-8") as f:
    for row in rows:
        f.write(json.dumps(row) + "\n")
    f.write("not-json\n")
    f.write(json.dumps({"ts": iso(1), "skill": "roto", "trigger": "raro"}) + "\n")
PY

run_sc report --state-dir "$FIX"
check "report: sale 0" test "$CODE" -eq 0
check "report: total de eventos del periodo" contains "$OUT" "Total de eventos: 3"
check "report: reparto global auto/manual" contains "$OUT" "auto: 2 | manual: 1"
check "report: lista code-review con 2 usos" contains "$OUT" "code-review"
check "report: incluye último uso" contains "$OUT" "último"
check "report: avisa de la línea malformada" contains "$ERR" "aviso"
check "report: nombra la línea rota" contains "$ERR" "línea 5"
check "report: avisa del registro inválido" contains "$ERR" "línea 6"
check "report: sección de skills sin uso" contains "$OUT" "sin uso"
check "report: incluye un skill propio sin uso (ddd-patterns)" contains "$OUT" "ddd-patterns"
check "report: el skill sin uso trae su fecha added" matches "$OUT" "ddd-patterns \(added [0-9]{4}-[0-9]{2}-[0-9]{2}\)"

# --- 10. report --days filtra por periodo
run_sc report --state-dir "$FIX" --days 365
check "--days 365: sale 0" test "$CODE" -eq 0
check "--days 365: incluye el evento viejo (4)" contains "$OUT" "Total de eventos: 4"

run_sc report --state-dir "$FIX" --days 1
check "--days 1: sale 0" test "$CODE" -eq 0
check "--days 1: solo el evento de hoy" contains "$OUT" "Total de eventos: 1"

# --- 11. report --json
run_sc report --state-dir "$FIX" --days 30 --json
check "report --json: sale 0" test "$CODE" -eq 0
check "report --json: total 3" test "$(report_json 'd["total"]')" -eq 3
check "report --json: auto 2" test "$(report_json 'd["auto"]')" -eq 2
check "report --json: manual 1" test "$(report_json 'd["manual"]')" -eq 1
check "report --json: dos skills usados" test "$(report_json 'len(d["skills"])')" -eq 2
check "report --json: code-review con 2 usos" test \
  "$(report_json '[s["uses"] for s in d["skills"] if s["skill"] == "code-review"][0]')" -eq 2
check "report --json: test-strategy con 1 uso en el periodo" test \
  "$(report_json '[s["uses"] for s in d["skills"] if s["skill"] == "test-strategy"][0]')" -eq 1
check "report --json: último uso de test-strategy no es el viejo" test \
  "$(report_json '[s["last_used"] for s in d["skills"] if s["skill"] == "test-strategy"][0] > "2020"')" = "True"
check "report --json: 2 líneas malformadas ignoradas" test "$(report_json 'd["malformed"]')" -eq 2
check "report --json: ddd-patterns está sin uso" test \
  "$(report_json 'any(u["skill"] == "ddd-patterns" for u in d["unused"])')" = "True"
check "report --json: code-review no está sin uso" test \
  "$(report_json 'any(u["skill"] == "code-review" for u in d["unused"])')" = "False"
check "report --json: el skill sin uso trae added" matches \
  "$(report_json '[u["added"] for u in d["unused"] if u["skill"] == "ddd-patterns"][0]')" \
  '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'

# --- 12. report sin archivo de estado: exit 0, total 0
run_sc report --state-dir "$WORK/vacio"
check "report sin estado: sale 0" test "$CODE" -eq 0
check "report sin estado: total 0" contains "$OUT" "Total de eventos: 0"

# --- 13. privacidad: nunca se guardan prompts, rutas ni contenido
PRIV="$WORK/priv"
run_hook '{"tool_name":"Skill","tool_input":{"skill":"code-review","prompt":"secreto-del-prompt","args":"/home/persona/proyecto"},"cwd":"/home/persona/proyecto","transcript_path":"/home/persona/.claude/sesion.jsonl"}' "$PRIV"
check "privacidad: el hook escribe el uso" test "$(lines_of "$PRIV/usage.jsonl")" -eq 1
check "privacidad: sin prompt" lacks "$(cat "$PRIV/usage.jsonl")" "secreto-del-prompt"
check "privacidad: sin rutas" lacks "$(cat "$PRIV/usage.jsonl")" "/home/persona"
check "privacidad: sin transcript" lacks "$(cat "$PRIV/usage.jsonl")" "transcript_path"
check "privacidad: solo los 5 campos" test \
  "$(python3 -c 'import json,sys; print(sorted(json.loads(open(sys.argv[1]).readline())))' "$PRIV/usage.jsonl")" \
  = "['commit', 'skill', 'source', 'trigger', 'ts']"

# --- 14. precedencia del estado: --state-dir > $DEV_AI_TOOLKIT_STATE_DIR > XDG > HOME
ENVDIR="$WORK/env-state"
CLIDIR="$WORK/cli-state"
OUT="$(DEV_AI_TOOLKIT_STATE_DIR="$ENVDIR" python3 "$SCRIPT" log --skill code-review \
  --state-dir "$CLIDIR" 2>"$WORK/stderr")"
CODE=$?
ERR="$(cat "$WORK/stderr")"
check "precedencia: --state-dir gana al entorno" test -f "$CLIDIR/usage.jsonl"
check "precedencia: el entorno no se toca" test ! -e "$ENVDIR/usage.jsonl"

OUT="$(DEV_AI_TOOLKIT_STATE_DIR="$ENVDIR" python3 "$SCRIPT" log --skill code-review 2>"$WORK/stderr")"
CODE=$?
ERR="$(cat "$WORK/stderr")"
check "precedencia: usa \$DEV_AI_TOOLKIT_STATE_DIR" test -f "$ENVDIR/usage.jsonl"

OUT="$(env -u DEV_AI_TOOLKIT_STATE_DIR XDG_STATE_HOME="$WORK/xdg" HOME="$WORK/home-xdg" \
  python3 "$SCRIPT" log --skill code-review 2>"$WORK/stderr")"
CODE=$?
ERR="$(cat "$WORK/stderr")"
check "precedencia: XDG_STATE_HOME/dev-ai-toolkit" test -f "$WORK/xdg/dev-ai-toolkit/usage.jsonl"
check "precedencia: XDG no usa el HOME real" test ! -e "$WORK/home-xdg/.local/state/dev-ai-toolkit/usage.jsonl"

OUT="$(env -u DEV_AI_TOOLKIT_STATE_DIR -u XDG_STATE_HOME HOME="$WORK/home-plano" \
  python3 "$SCRIPT" log --skill code-review 2>"$WORK/stderr")"
CODE=$?
ERR="$(cat "$WORK/stderr")"
check "precedencia: ~/.local/state/dev-ai-toolkit" test -f "$WORK/home-plano/.local/state/dev-ai-toolkit/usage.jsonl"

# report también acepta --state-dir vía entorno
OUT="$(DEV_AI_TOOLKIT_STATE_DIR="$FIX" python3 "$SCRIPT" report --json 2>"$WORK/stderr")"
CODE=$?
check "report: lee el estado desde el entorno" test "$CODE" -eq 0
check "report: entorno da el mismo total" contains "$OUT" '"total": 3'

# --- 15. -h
run_sc -h
check "-h: sale 0" test "$CODE" -eq 0
check "-h: documenta log" contains "$OUT" "log"
check "-h: documenta report" contains "$OUT" "report"
check "-h: documenta --from-hook" contains "$OUT" "--from-hook"

# --- 16. --skill y --from-hook son mutuamente excluyentes
OUT="$(printf '{}' | python3 "$SCRIPT" log --from-hook --skill code-review \
  --state-dir "$WORK/conflict" 2>"$WORK/stderr")"
CODE=$?
check "hook+skill: sale 2" test "$CODE" -eq 2
check "hook+skill: explica el conflicto" contains "$(cat "$WORK/stderr")" "not allowed with"
check "hook+skill: no escribe estado" test ! -e "$WORK/conflict/usage.jsonl"

# --- 17. hook con 'plugin:skill': guarda solo el nombre del skill
PLUG="$WORK/plugin"
run_hook '{"tool_input":{"skill":"mi-plugin:code-review"}}' "$PLUG"
check "hook plugin:skill: sale 0" test "$CODE" -eq 0
check "hook plugin:skill: guarda el skill sin prefijo" test "$(field "$PLUG/usage.jsonl" skill)" = "code-review"
check "hook plugin:skill: no guarda el plugin" lacks "$(cat "$PLUG/usage.jsonl")" "mi-plugin"
run_hook '{"tool_input":{"skill":"mi-plugin:../fuera"}}' "$PLUG"
check "hook plugin:nombre inválido: sale 0" test "$CODE" -eq 0
check "hook plugin:nombre inválido: no escribe" test "$(lines_of "$PLUG/usage.jsonl")" -eq 1

# --- 18. --source: rutas, espacios, saltos, vacío o más de 40 caracteres nunca se guardan
SRC="$WORK/source"
LONG="$(printf 'a%.0s' {1..41})"
for value in "/home/persona/proyecto" "con espacios" $'dos\nlineas' $'final\n' "" "-guion" "$LONG"; do
  label="$(printf '%q' "$value")"
  run_sc log --skill code-review "--source=$value" --state-dir "$SRC"
  check "source inválido $label: manual sale 2" test "$CODE" -eq 2
  check "source inválido $label: lo explica" contains "$ERR" "--source inválido"
  OUT="$(printf '{"skill":"code-review"}' | python3 "$SCRIPT" log --from-hook "--source=$value" --state-dir "$SRC" 2>&1)"
  CODE=$?
  check "source inválido $label: hook sale 0" test "$CODE" -eq 0
  check "source inválido $label: hook en silencio" test -z "$OUT"
  check "source inválido $label: no escribe" test ! -e "$SRC/usage.jsonl"
done
run_sc log --skill code-review --source "${LONG:1}" --state-dir "$SRC"
check "source de 40 caracteres: se acepta" test "$(field "$SRC/usage.jsonl" source)" = "${LONG:1}"

echo "skill_usage_test: $passed passed, $failed failed"
(( failed == 0 ))
