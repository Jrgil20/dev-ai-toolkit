#!/usr/bin/env bash
# Tests para scripts/eval_kit.py.
# Ejecución: bash tests/eval_kit_test.sh (sin red ni dependencias externas).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/eval_kit.py"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_eval() {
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
env_isolated() {
  awk -F'|' '$1 != $2 || $1 !~ /eval-kit-/ { bad = 1 } END { exit bad ? 1 : 0 }' "$WORK/env.log"
}

# Árbol mínimo: dos skills propios (skills/ y standalone/), un eval válido y la
# plantilla _template con listas vacías (si validate la leyera, fallaría).
make_tree() {
  local dir="$1"
  mkdir -p "$dir/skills/demo-skill" "$dir/standalone/solo-skill" \
           "$dir/evals/demo-skill" "$dir/evals/_template"

  cat > "$dir/skills/demo-skill/SKILL.md" <<'EOF'
---
name: demo-skill
description: Demo para los tests de eval_kit.
---
EOF

  cat > "$dir/standalone/solo-skill/SKILL.md" <<'EOF'
---
name: solo-skill
description: Demo standalone para los tests de eval_kit.
---
EOF

  cat > "$dir/evals/demo-skill/triggers.yaml" <<'EOF'
must_trigger:
  - "revisa este código"
  - "haz un code review de este PR"
  - "¿está bien este cambio?"
must_not_trigger:
  - "escribe el README del repo"
  - "genera tests para esta función"
notes: "Casos redactados contra la description real."
EOF

  cat > "$dir/evals/demo-skill/prompts.md" <<'EOF'
# Prompts de demo-skill

## 1. Diff con un bug de seguridad
**Prompt:** revisa este diff que toca autenticación
**Resultado esperado:** hallazgo 🔴 con archivo:línea y veredicto ❌.
**Trayectoria:** contexto → corrección → seguridad.

## 2. Cambio solo de estilo
**Prompt:** dale una mirada a este cambio de nombres
**Resultado esperado:** solo nits 🔵 y veredicto ✅.
**Trayectoria:** contexto → mantenibilidad.
EOF

  cat > "$dir/evals/_template/triggers.yaml" <<'EOF'
must_trigger: []
must_not_trigger: []
EOF
}

# --- 1. Árbol válido
make_tree "$WORK/valid"
run_eval validate --root "$WORK/valid"
check "válido: sale 0" test "$CODE" -eq 0
check "válido: resumen con 0 errores" contains "$OUT" "Errores: 0"
check "válido: marca demo-skill OK" contains "$OUT" "OK"
check "válido: evalúa demo-skill" contains "$OUT" "demo-skill"

run_eval validate --root "$WORK/valid" --strict
check "válido --strict: sale 0" test "$CODE" -eq 0
check "válido --strict: 0 errores y 0 avisos" contains "$OUT" "Errores: 0, avisos: 0"

# --- 2. _template ignorado (listas vacías y sin prompts.md)
run_eval validate --root "$WORK/valid"
check "_template: no aparece en validate" lacks "$OUT" "_template"

run_eval list --root "$WORK/valid"
check "list: sale 0" test "$CODE" -eq 0
check "list: incluye demo-skill" contains "$OUT" "demo-skill"
check "list: no incluye _template" lacks "$OUT" "_template"

# --- 3. prompts.md ausente: WARN sin --strict, ERROR con --strict
cp -r "$WORK/valid" "$WORK/no-prompts"
rm "$WORK/no-prompts/evals/demo-skill/prompts.md"
run_eval validate --root "$WORK/no-prompts"
check "sin prompts: sale 0" test "$CODE" -eq 0
check "sin prompts: avisa con WARN" contains "$OUT" "WARN"
check "sin prompts: nombra prompts.md" contains "$OUT" "prompts.md"
run_eval validate --root "$WORK/no-prompts" --strict
check "sin prompts --strict: sale 1" test "$CODE" -eq 1
check "sin prompts --strict: lo reporta como ERROR" contains "$OUT" "ERROR"

# --- 4. Skill inexistente en skills/ y standalone/
cp -r "$WORK/valid" "$WORK/ghost"
mkdir -p "$WORK/ghost/evals/ghost-skill"
cp "$WORK/valid/evals/demo-skill/triggers.yaml" "$WORK/ghost/evals/ghost-skill/"
cp "$WORK/valid/evals/demo-skill/prompts.md" "$WORK/ghost/evals/ghost-skill/"
run_eval validate --root "$WORK/ghost"
check "skill inexistente: sale 1" test "$CODE" -eq 1
check "skill inexistente: nombra ghost-skill" contains "$OUT" "ghost-skill"
check "skill inexistente: explica dónde buscó" contains "$OUT" "skills/ghost-skill"

# --- 5. Conteos insuficientes
make_tree "$WORK/short"
cat > "$WORK/short/evals/demo-skill/triggers.yaml" <<'EOF'
must_trigger:
  - "revisa este código"
  - "haz un code review"
must_not_trigger:
  - "escribe el README"
EOF
run_eval validate --root "$WORK/short"
check "conteos: sale 1" test "$CODE" -eq 1
check "conteos: exige al menos 3 en must_trigger" contains "$OUT" "al menos 3"
check "conteos: exige al menos 2 en must_not_trigger" contains "$OUT" "al menos 2"

# --- 6. Duplicados entre must_trigger y must_not_trigger
make_tree "$WORK/dup"
cat > "$WORK/dup/evals/demo-skill/triggers.yaml" <<'EOF'
must_trigger:
  - "revisa este código"
  - "haz un code review"
  - "¿está bien este cambio?"
must_not_trigger:
  - "Revisa este código"
  - "escribe el README"
EOF
run_eval validate --root "$WORK/dup"
check "duplicados: sale 1" test "$CODE" -eq 1
check "duplicados: lo reporta" contains "$OUT" "duplicad"

# --- 7. Entradas vacías cuentan como faltantes
make_tree "$WORK/blank"
cat > "$WORK/blank/evals/demo-skill/triggers.yaml" <<'EOF'
must_trigger:
  - "revisa este código"
  - ""
  - "   "
must_not_trigger:
  - "escribe el README"
  - "genera tests"
EOF
run_eval validate --root "$WORK/blank"
check "entradas vacías: sale 1" test "$CODE" -eq 1
check "entradas vacías: reporta frases vacías" contains "$OUT" "vacía"

# --- 8. YAML inválido
make_tree "$WORK/badyaml"
printf 'must_trigger: [sin cerrar\n' > "$WORK/badyaml/evals/demo-skill/triggers.yaml"
run_eval validate --root "$WORK/badyaml"
check "YAML inválido: sale 1" test "$CODE" -eq 1
check "YAML inválido: lo reporta" contains "$OUT" "YAML"

# --- 9. prompts.md con menos de 2 secciones
make_tree "$WORK/oneprompt"
cat > "$WORK/oneprompt/evals/demo-skill/prompts.md" <<'EOF'
# Solo un prompt

## 1. Único caso
**Prompt:** revisa esto
EOF
run_eval validate --root "$WORK/oneprompt"
check "un solo prompt: sale 1" test "$CODE" -eq 1
check "un solo prompt: exige al menos 2" contains "$OUT" "al menos 2"

# --- 10. sheet: hoja de ejecución completa
run_eval sheet demo-skill --root "$WORK/valid"
check "sheet: sale 0" test "$CODE" -eq 0
check "sheet: título de hoja" contains "$OUT" "Hoja de ejecución"
check "sheet: incluye caso que debe disparar" contains "$OUT" "revisa este código"
check "sheet: incluye caso adyacente" contains "$OUT" "escribe el README del repo"
check "sheet: columna de auto-disparo" contains "$OUT" "Auto-disparó"
check "sheet: columna de trayectoria" contains "$OUT" "Trayectoria"
check "sheet: columna de resultado" contains "$OUT" "Resultado"
check "sheet: columna de notas" contains "$OUT" "Notas"
check "sheet: recuerda la ablación" contains "$OUT" "Ablación"
check "sheet: guía 70-90 %" contains "$OUT" "70–90"
check "sheet: advierte sobre el 100 %" contains "$OUT" "100"

run_eval sheet no-existe --root "$WORK/valid"
check "sheet desconocido: sale distinto de 0" test "$CODE" -ne 0
check "sheet desconocido: explica el fallo" contains "$OUT$ERR" "no-existe"

# --- 11. list sin evals
mkdir -p "$WORK/empty"
run_eval list --root "$WORK/empty"
check "list vacío: sale 0" test "$CODE" -eq 0

# --- 12. -h sale 0 y documenta subcomandos
run_eval -h
check "-h: sale 0" test "$CODE" -eq 0
check "-h: documenta validate" contains "$OUT" "validate"
check "-h: documenta sheet" contains "$OUT" "sheet"
check "-h: documenta list" contains "$OUT" "list"
check "-h: documenta run" contains "$OUT" "run"

# --- 13. Uso inválido -> exit 2
run_eval validate --root
check "uso inválido (--root sin valor): sale 2" test "$CODE" -eq 2
run_eval
check "sin subcomando: sale 2" test "$CODE" -eq 2
run_eval validate --root "$WORK/no-existe"
check "root sin evals/: sale 1" test "$CODE" -eq 1

# --- 14. Circuito 1 (run) con un `opencode` falso: nunca se llama a un modelo ---
mkdir -p "$WORK/bin"
cat > "$WORK/bin/opencode" <<'FAKE'
#!/usr/bin/env bash
# opencode falso para tests: emite JSONL canónico según el marcador del prompt.
set -uo pipefail
if [ -n "${FAKE_OPENCODE_LOG:-}" ]; then
  printf '%s | %s\n' "$PWD" "$*" >> "$FAKE_OPENCODE_LOG"
fi
prompt=""
for arg in "$@"; do prompt="$arg"; done
if [ -n "${FAKE_ENV_LOG:-}" ]; then
  printf '%s|%s\n' "$PWD" "${PAPERCUTS_ROOT:-}" >> "$FAKE_ENV_LOG"
fi
emit() { printf '%s\n' "$1"; }
case "$prompt" in
  *FAKE-ERROR*)
    emit '{"type":"step_start","sessionID":"fake"}'
    emit '{"type":"error","sessionID":"fake","error":{"name":"ProviderAuthError","data":{"message":"missing api key"}}}'
    ;;
  *FAKE-NO-EVENTS*)
    ;;
  *FAKE-NAME*)
    emit '{"type":"tool_use","sessionID":"fake","part":{"type":"tool","tool":"skill","callID":"c1","state":{"status":"completed","input":{"name":"demo-skill"},"output":"ok"}}}'
    ;;
  *FAKE-ID*)
    emit '{"type":"tool_use","sessionID":"fake","part":{"tool":"skill","state":{"input":{"id":"demo-skill"}}}}'
    ;;
  *FAKE-RAWINPUT*)
    emit '{"type":"tool_use","sessionID":"fake","part":{"tool":"skill","state":{"rawInput":"{\"name\": \"demo-skill\"}"}}}'
    ;;
  *FAKE-ROOT*)
    emit '{"type":"tool_use","sessionID":"fake","tool":"skill","state":{"input":{"name":"demo-skill"}}}'
    ;;
  *FAKE-OTHER*)
    emit '{"type":"tool_use","sessionID":"fake","part":{"tool":"skill","state":{"input":{"name":"otro-skill"}}}}'
    ;;
  *)
    emit '{"type":"text","sessionID":"fake","part":{"type":"text","text":"sin skills"}}'
    ;;
esac
exit 0
FAKE
chmod +x "$WORK/bin/opencode"
export PATH="$WORK/bin:$PATH"

make_run_tree() {
  local dir="$1" miss="${2:-}"
  make_tree "$dir"
  local first="FAKE-NAME revisa este código"
  if [ "$miss" = "miss" ]; then
    first="FAKE-MISS revisa este código"
  fi
  cat > "$dir/evals/demo-skill/triggers.yaml" <<EOF
must_trigger:
  - "$first"
  - "FAKE-RAWINPUT revisa este otro diff"
  - "FAKE-ID revisa este módulo"
  - "FAKE-ROOT revisa esta función"
must_not_trigger:
  - "FAKE-NONE escribe el README del repo"
  - "FAKE-OTHER prepara el commit"
notes: "Fixtures del runner; el opencode falso emite JSONL."
EOF
}

make_run_tree "$WORK/run-tree"
export FAKE_ENV_LOG="$WORK/env.log"
run_eval run demo-skill --root "$WORK/run-tree" --out -
unset FAKE_ENV_LOG
check "run: sale 0" test "$CODE" -eq 0
check "run: tabla con las columnas pedidas" contains "$OUT" "| Caso | Esperado | Observado | Resultado | Duración |"
row_name="$(printf '%s\n' "$OUT" | grep -F 'FAKE-NAME' || true)"
row_raw="$(printf '%s\n' "$OUT" | grep -F 'FAKE-RAWINPUT' || true)"
row_id="$(printf '%s\n' "$OUT" | grep -F 'FAKE-ID' || true)"
row_root="$(printf '%s\n' "$OUT" | grep -F 'FAKE-ROOT' || true)"
row_none="$(printf '%s\n' "$OUT" | grep -F 'FAKE-NONE' || true)"
row_other="$(printf '%s\n' "$OUT" | grep -F 'FAKE-OTHER' || true)"
check "run: state.input.name cuenta como disparo" contains "$row_name" "✅ hit"
check "run: state.rawInput cuenta como disparo" contains "$row_raw" "✅ hit"
check "run: state.input.id cuenta como disparo" contains "$row_id" "✅ hit"
check "run: tool en la raíz cuenta como disparo" contains "$row_root" "✅ hit"
check "run: must-not sin tool_use queda ok" contains "$row_none" "✅ ok"
check "run: registra otros skills invocados" contains "$row_other" "otro-skill"
check "run: must-not con otro skill queda ok" contains "$row_other" "✅ ok"
check "run: resumen must 4/4" contains "$OUT" "must: 4/4"
check "run: resumen must-not 2/2" contains "$OUT" "must-not: 2/2"
check "run --out -: no crea runs/" test ! -d "$WORK/run-tree/evals/demo-skill/runs"
check "run: aisla cada caso con PAPERCUTS_ROOT" env_isolated
check "run: un caso por prompt" test "$(wc -l < "$WORK/env.log" | tr -d ' ')" -eq 6

# --- 15. Reporte por defecto, sin sobrescribir
make_run_tree "$WORK/file-tree"
run_eval run demo-skill --root "$WORK/file-tree"
check "run por defecto: sale 0" test "$CODE" -eq 0
check "run por defecto: avisa la ruta" contains "$OUT" "Resultados guardados en"
run_files=( "$WORK/file-tree/evals/demo-skill/runs/"*.md )
check "run por defecto: crea un reporte" test "${#run_files[@]}" -eq 1
check "run por defecto: el reporte tiene la tabla" contains "$(cat "${run_files[0]}")" "| Caso |"
run_eval run demo-skill --root "$WORK/file-tree"
run_files=( "$WORK/file-tree/evals/demo-skill/runs/"*.md )
check "run por defecto: no sobrescribe (2 corridas, 2 archivos)" test "${#run_files[@]}" -eq 2

# --- 16. --fail-on-miss: una muestra reporta, el flag decide
make_run_tree "$WORK/miss-tree" miss
run_eval run demo-skill --root "$WORK/miss-tree" --out -
check "run sin --fail-on-miss: sale 0" test "$CODE" -eq 0
check "run sin --fail-on-miss: reporta el miss" contains "$OUT" "❌ miss"
run_eval run demo-skill --root "$WORK/miss-tree" --out - --fail-on-miss
check "run --fail-on-miss: sale 1" test "$CODE" -eq 1

# --- 17. Error de proveedor: es error, no «no disparó»; si son todos, exit 2
make_tree "$WORK/error-tree"
cat > "$WORK/error-tree/evals/demo-skill/triggers.yaml" <<'EOF'
must_trigger:
  - "FAKE-ERROR revisa este código"
  - "FAKE-ERROR revisa el diff"
  - "FAKE-ERROR mira este módulo"
must_not_trigger:
  - "FAKE-ERROR escribe el README"
  - "FAKE-ERROR prepara el commit"
EOF
run_eval run demo-skill --root "$WORK/error-tree" --out -
check "error de proveedor: todos error sale 2" test "$CODE" -eq 2
check "error de proveedor: fila marcada como error" contains "$OUT" "⚠️ error"
check "error de proveedor: incluye el motivo" contains "$OUT" "ProviderAuthError"
check "error de proveedor: mensaje accionable" contains "$ERR" "todos los casos"
check "error de proveedor: no dice que no disparó" lacks "$OUT" "❌ miss"

# --- 17b. --fail-on-miss también falla con errores parciales
make_run_tree "$WORK/mixed-tree"
cat > "$WORK/mixed-tree/evals/demo-skill/triggers.yaml" <<'EOF'
must_trigger:
  - "FAKE-NAME revisa este código"
  - "FAKE-RAWINPUT revisa este otro diff"
  - "FAKE-ERROR revisa este módulo"
must_not_trigger:
  - "FAKE-NONE escribe el README del repo"
  - "FAKE-OTHER prepara el commit"
notes: "Fixture de error parcial."
EOF
run_eval run demo-skill --root "$WORK/mixed-tree" --out -
check "mixed errors sin flag: sale 0" test "$CODE" -eq 0
run_eval run demo-skill --root "$WORK/mixed-tree" --out - --fail-on-miss
check "mixed errors con --fail-on-miss: sale 1" test "$CODE" -eq 1

# --- 18. Sin eventos JSONL también es error, no «no disparó»
make_tree "$WORK/noevents-tree"
cat > "$WORK/noevents-tree/evals/demo-skill/triggers.yaml" <<'EOF'
must_trigger:
  - "FAKE-NO-EVENTS revisa este código"
  - "FAKE-NO-EVENTS revisa el diff"
  - "FAKE-NO-EVENTS mira este módulo"
must_not_trigger:
  - "FAKE-NO-EVENTS escribe el README"
  - "FAKE-NO-EVENTS prepara el commit"
EOF
run_eval run demo-skill --root "$WORK/noevents-tree" --out -
check "sin eventos: sale 2" test "$CODE" -eq 2
check "sin eventos: lo explica" contains "$OUT" "sin eventos JSONL"

# --- 19. --dry-run: imprime comandos y no ejecuta nada
make_run_tree "$WORK/dry-tree"
rm -f "$WORK/executed.log"
FAKE_OPENCODE_LOG="$WORK/executed.log" run_eval run demo-skill --root "$WORK/dry-tree" \
  --dry-run --model fake/model
check "dry-run: sale 0" test "$CODE" -eq 0
check "dry-run: muestra el comando base" contains "$OUT" "opencode run --format json --archived"
check "dry-run: incluye --model" contains "$OUT" "--model fake/model"
check "dry-run: incluye los prompts" contains "$OUT" "FAKE-NAME"
check "dry-run: no ejecuta opencode" test ! -f "$WORK/executed.log"
check "dry-run: no escribe reporte" test ! -d "$WORK/dry-tree/evals/demo-skill/runs"

# --- 20. --case filtra el grupo
run_eval run demo-skill --root "$WORK/run-tree" --case must-not --out -
check "run --case must-not: sale 0" test "$CODE" -eq 0
check "run --case must-not: incluye N1" contains "$OUT" "N1"
check "run --case must-not: omite D1" lacks "$OUT" "D1"

# --- 21. --json y skill inexistente
run_eval run demo-skill --root "$WORK/run-tree" --json --out -
check "run --json: sale 0" test "$CODE" -eq 0
check "run --json: incluye el skill" contains "$OUT" '"skill": "demo-skill"'
check "run --json: incluye un hit" contains "$OUT" '"result": "hit"'
run_eval run ghost --root "$WORK/run-tree"
check "run skill inexistente: sale 2" test "$CODE" -eq 2
check "run skill inexistente: lo explica" contains "$ERR" "ghost"

# --- 22. Aviso si el skill no está instalado en el HOME del circuito
make_run_tree "$WORK/notinstalled-tree"
OLD_HOME="$HOME"
export HOME="$WORK/fake-home"
mkdir -p "$HOME"
run_eval run demo-skill --root "$WORK/notinstalled-tree" --out -
export HOME="$OLD_HOME"
check "no instalado: avisa por stderr" contains "$ERR" "no está instalado"
check "no instalado: no bloquea la corrida" test "$CODE" -eq 0
check "no instalado: lo registra en el reporte" contains "$OUT" "Aviso:"

# --- 23. Instalación por proyecto: .claude/skills en el cwd
mkdir -p "$WORK/proj/.claude/skills/demo-skill"
OUT="$(cd "$WORK/proj" && python3 "$SCRIPT" run demo-skill --root "$WORK/run-tree" --dry-run 2>"$WORK/stderr")"
CODE=$?
check "proyecto: sale 0" test "$CODE" -eq 0
check "proyecto: no avisa de no instalado" lacks "$(cat "$WORK/stderr")" "no está instalado"

# --- 24. Circuito 1 con --runner agy y un `agy` falso (stream-json) ---
cat > "$WORK/bin/agy" <<'FAKE'
#!/usr/bin/env bash
# agy falso para tests: emite JSONL de --output-format stream-json según marcador.
set -uo pipefail
if [ -n "${FAKE_AGY_LOG:-}" ]; then
  printf '%s | %s\n' "$PWD" "$*" >> "$FAKE_AGY_LOG"
fi
if [ -n "${FAKE_AGY_ENV_LOG:-}" ]; then
  printf '%s|%s\n' "$PWD" "${PAPERCUTS_ROOT:-}" >> "$FAKE_AGY_ENV_LOG"
fi
prompt=""
while [ "$#" -gt 0 ]; do
  if [ "$1" = "-p" ] && [ "$#" -ge 2 ]; then
    prompt="$2"
    shift 2
  else
    shift
  fi
done
emit() { printf '%s\n' "$1"; }
case "$prompt" in
  *AGY-NO-EVENTS*)
    ;;
  *AGY-ERROR*)
    emit '{"event":"init","conversation_id":"fake-agy"}'
    emit '[agy] print timeout after 60s with turn in progress; returning partial output'
    emit '{"event":"result","result":{"conversation_id":"fake-agy","status":"ERROR","error":"print timeout after 60s","finished_reason":"print_timeout"}}'
    exit 3
    ;;
  *AGY-READ*)
    emit '{"event":"init","conversation_id":"fake-agy"}'
    emit '{"event":"step_update","step_update":{"step_index":2,"state":"DONE","step_type":"tool","tool_name":"read_file","tool_info":{"name":"read_file","parameters":{"Path":"/home/user/.gemini/antigravity-cli/skills/demo-skill/SKILL.md"}}}}'
    emit '{"event":"result","result":{"conversation_id":"fake-agy","status":"OK"}}'
    ;;
  *AGY-VIEW*)
    emit '{"event":"init","conversation_id":"fake-agy"}'
    emit '{"event":"step_update","step_update":{"step_index":2,"state":"DONE","step_type":"tool","tool_name":"view_file","tool_info":{"name":"view_file","parameters":{"path":"/tmp/proj/.agent/skills/demo-skill/SKILL.md"}}}}'
    emit '{"event":"result","result":{"conversation_id":"fake-agy","status":"OK"}}'
    ;;
  *AGY-STANDALONE*)
    emit '{"event":"init","conversation_id":"fake-agy"}'
    emit '{"event":"step_update","step_update":{"step_index":2,"state":"DONE","step_type":"tool","tool_name":"read_file","tool_info":{"name":"read_file","parameters":{"Path":"/repo/standalone/demo-skill/SKILL.md"}}}}'
    emit '{"event":"result","result":{"conversation_id":"fake-agy","status":"OK"}}'
    ;;
  *AGY-OTHER*)
    emit '{"event":"init","conversation_id":"fake-agy"}'
    emit '{"event":"step_update","step_update":{"step_index":2,"state":"DONE","step_type":"tool","tool_name":"read_file","tool_info":{"name":"read_file","parameters":{"Path":"/home/user/.gemini/antigravity-cli/skills/otro-skill/SKILL.md"}}}}'
    emit '{"event":"result","result":{"conversation_id":"fake-agy","status":"OK"}}'
    ;;
  *)
    emit '{"event":"init","conversation_id":"fake-agy"}'
    emit '{"event":"step_update","step_update":{"step_index":1,"state":"DONE","step_type":"agent_response"}}'
    emit '{"event":"result","result":{"conversation_id":"fake-agy","status":"OK"}}'
    ;;
esac
exit 0
FAKE
chmod +x "$WORK/bin/agy"

make_agy_tree() {
  local dir="$1"
  make_tree "$dir"
  cat > "$dir/evals/demo-skill/triggers.yaml" <<'EOF'
must_trigger:
  - "AGY-READ revisa este código"
  - "AGY-VIEW revisa este diff"
  - "AGY-STANDALONE audita este módulo"
must_not_trigger:
  - "AGY-NONE escribe el README"
  - "AGY-OTHER prepara el commit"
notes: "Fixtures para --runner agy."
EOF
}

make_agy_tree "$WORK/agy-tree"
export FAKE_AGY_ENV_LOG="$WORK/agy-env.log"
run_eval run demo-skill --runner agy --root "$WORK/agy-tree" --out -
unset FAKE_AGY_ENV_LOG
check "agy run: sale 0" test "$CODE" -eq 0
check "agy run: reporta Runner: agy" contains "$OUT" "- Runner: agy"
agy_read="$(printf '%s\n' "$OUT" | grep -F 'AGY-READ' || true)"
agy_view="$(printf '%s\n' "$OUT" | grep -F 'AGY-VIEW' || true)"
agy_standalone="$(printf '%s\n' "$OUT" | grep -F 'AGY-STANDALONE' || true)"
agy_none="$(printf '%s\n' "$OUT" | grep -F 'AGY-NONE' || true)"
agy_other="$(printf '%s\n' "$OUT" | grep -F 'AGY-OTHER' || true)"
check "agy run: read_file skills/ cuenta como hit" contains "$agy_read" "✅ hit"
check "agy run: view_file .agent/skills/ cuenta como hit" contains "$agy_view" "✅ hit"
check "agy run: read_file standalone/ cuenta como hit" contains "$agy_standalone" "✅ hit"
check "agy run: must-not sin lectura de skill queda ok" contains "$agy_none" "✅ ok"
check "agy run: registra otro skill leído" contains "$agy_other" "otro-skill"
check "agy run: must-not con otro skill queda ok" contains "$agy_other" "✅ ok"
check "agy run: resumen must 3/3" contains "$OUT" "must: 3/3"
check "agy run: resumen must-not 2/2" contains "$OUT" "must-not: 2/2"
check "agy run: aisla cada caso con PAPERCUTS_ROOT" bash -c '
  while IFS="|" read -r d p; do
    [ -n "$d" ] && [ "$d" = "$p" ] || exit 1
  done < "'"$WORK"'/agy-env.log"
'

# --- 25. --runner agy errores, sin eventos, dry-run y json ---
make_tree "$WORK/agy-err-tree"
cat > "$WORK/agy-err-tree/evals/demo-skill/triggers.yaml" <<'EOF'
must_trigger:
  - "AGY-ERROR caso 1"
  - "AGY-ERROR caso 2"
  - "AGY-ERROR caso 3"
must_not_trigger:
  - "AGY-ERROR caso 4"
  - "AGY-ERROR caso 5"
EOF
run_eval run demo-skill --runner agy --root "$WORK/agy-err-tree" --out -
check "agy error: todos error sale 2" test "$CODE" -eq 2
check "agy error: fila marcada como error" contains "$OUT" "⚠️ error"
check "agy error: incluye motivo de result.error" contains "$OUT" "print timeout after 60s"
check "agy error: no dice miss" lacks "$OUT" "❌ miss"
check "agy error: hint menciona agy" contains "$ERR" "agy -p"

make_tree "$WORK/agy-noev-tree"
cat > "$WORK/agy-noev-tree/evals/demo-skill/triggers.yaml" <<'EOF'
must_trigger:
  - "AGY-NO-EVENTS caso 1"
  - "AGY-NO-EVENTS caso 2"
  - "AGY-NO-EVENTS caso 3"
must_not_trigger:
  - "AGY-NO-EVENTS caso 4"
  - "AGY-NO-EVENTS caso 5"
EOF
run_eval run demo-skill --runner agy --root "$WORK/agy-noev-tree" --out -
check "agy sin eventos: sale 2" test "$CODE" -eq 2
check "agy sin eventos: lo explica" contains "$OUT" "sin eventos JSONL"

rm -f "$WORK/agy-executed.log"
FAKE_AGY_LOG="$WORK/agy-executed.log" run_eval run demo-skill --runner agy \
  --root "$WORK/agy-tree" --dry-run --model gemini-3.8-flash-medium --timeout 45
check "agy dry-run: sale 0" test "$CODE" -eq 0
check "agy dry-run: muestra agy -p" contains "$OUT" "agy -p"
check "agy dry-run: muestra stream-json" contains "$OUT" "--output-format stream-json"
check "agy dry-run: muestra --print-timeout" contains "$OUT" "--print-timeout 45s"
check "agy dry-run: incluye --model" contains "$OUT" "--model gemini-3.8-flash-medium"
check "agy dry-run: no ejecuta agy" test ! -f "$WORK/agy-executed.log"

run_eval run demo-skill --runner agy --root "$WORK/agy-tree" --json --out -
check "agy json: sale 0" test "$CODE" -eq 0
check "agy json: incluye runner agy" contains "$OUT" '"runner": "agy"'
check "agy json: incluye hit" contains "$OUT" '"result": "hit"'

# --- 26. --runner agy detección de instalación ---
OLD_HOME="$HOME"
export HOME="$WORK/agy-fake-home"
mkdir -p "$HOME"
run_eval run demo-skill --runner agy --root "$WORK/agy-tree" --dry-run
check "agy no instalado: avisa ruta antigravity" contains "$ERR" "antigravity-cli/skills"

mkdir -p "$HOME/.gemini/antigravity-cli/skills/demo-skill"
run_eval run demo-skill --runner agy --root "$WORK/agy-tree" --dry-run
check "agy instalado global: no avisa" lacks "$ERR" "no está instalado"

rm -rf "$HOME/.gemini/antigravity-cli/skills/demo-skill"
mkdir -p "$WORK/agy-proj/.agent/skills/demo-skill"
OUT="$(cd "$WORK/agy-proj" && python3 "$SCRIPT" run demo-skill --runner agy --root "$WORK/agy-tree" --dry-run 2>"$WORK/stderr")"
CODE=$?
export HOME="$OLD_HOME"
check "agy instalado proyecto (.agent/skills): sale 0" test "$CODE" -eq 0
check "agy instalado proyecto (.agent/skills): no avisa" lacks "$(cat "$WORK/stderr")" "no está instalado"

# --- 27. Ctrl-C, SIGTERM, SIGHUP y timeout terminan el CLI y a sus hijos del mismo grupo ---
# El CLI falso abre un FIFO y lo comparte con su hijo. El arnés no depende de esperas fijas:
# sabe que ambos arrancaron porque escriben su PID, y que murieron porque el FIFO llega a EOF.
make_tree "$WORK/sig-tree"
mkdir -p "$WORK/sig-bin"
cat > "$WORK/sig-bin/opencode" <<'EOF'
#!/usr/bin/env bash
exec 9>"$SIG_FIFO"
bash -c 'echo "nieto $$" >&9; while :; do sleep 1; done' &
echo "cli $$" >&9
[ "$SIG_MODE" = huerfano ] && exit 0
wait
EOF
cp "$WORK/sig-bin/opencode" "$WORK/sig-bin/agy"
chmod +x "$WORK/sig-bin/opencode" "$WORK/sig-bin/agy"
cat > "$WORK/harness.py" <<'PY'
"""harness.py SCRIPT ROOT WORK SEÑAL|timeout MODO RUNNER -> 'rc=N muertos=si|no tmp=N'."""
import os
import select
import signal
import subprocess
import sys
import time

script, root, work, how, mode, runner = sys.argv[1:7]
fifo = os.path.join(work, "fifo")
tmp = os.path.join(work, "sig-tmp")
os.makedirs(tmp, exist_ok=True)
if os.path.exists(fifo):
    os.unlink(fifo)
os.mkfifo(fifo)
fd = os.open(fifo, os.O_RDONLY | os.O_NONBLOCK)
env = dict(os.environ, SIG_FIFO=fifo, SIG_MODE=mode, TMPDIR=tmp,
           PATH=os.path.join(work, "sig-bin") + os.pathsep + os.environ["PATH"])
# SIGINT puede llegar ignorada desde el shell; el hijo debe empezar con el valor por defecto.
signal.signal(signal.SIGINT, signal.default_int_handler)
proc = subprocess.Popen(
    [sys.executable, script, "run", "demo-skill", "--root", root, "--runner", runner,
     "--case", "must", "--timeout", "1" if how == "timeout" else "600", "--out", "-"],
    env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def read(seconds, stop):
    """Lee el FIFO hasta que stop(datos, eof) sea cierto; False si se agota el margen."""
    global data
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        eof = False
        if select.select([fd], [], [], 0.05)[0]:
            chunk = os.read(fd, 4096)
            eof = not chunk
            data += chunk
        if stop(data, eof):
            return True
        if eof:
            time.sleep(0.01)
    return False


data = b""
started = read(60, lambda seen, _eof: seen.count(b"\n") >= 2 or proc.poll() is not None)
if how != "timeout":
    os.killpg(proc.pid, getattr(signal, how))   # como la terminal: a todo el grupo
try:
    rc = proc.wait(timeout=60)
except subprocess.TimeoutExpired:
    rc = "colgado"
    proc.kill()
# Si algo sobrevive no hay EOF; este margen solo se consume entero cuando el test falla.
dead = read(5, lambda _seen, eof: eof) and started and data.count(b"\n") >= 2
if not dead:
    for line in data.decode().splitlines():
        try:
            os.kill(int(line.split()[1]), signal.SIGKILL)
        except (ProcessLookupError, ValueError, IndexError):
            pass
print(f"rc={rc} muertos={'si' if dead else 'no'} tmp={len(os.listdir(tmp))}")
PY
sig_check() {  # sig_check <descripción> <esperado> <señal|timeout> <modo> <runner>
  local got
  got="$(python3 "$WORK/harness.py" "$SCRIPT" "$WORK/sig-tree" "$WORK" "$3" "$4" "$5" 2>&1)"
  check "$1: esperado '$2', obtenido '$got'" test "$got" = "$2"
}
sig_check "SIGINT (opencode)" "rc=130 muertos=si tmp=0" SIGINT normal opencode
sig_check "SIGINT (agy)" "rc=130 muertos=si tmp=0" SIGINT normal agy
sig_check "SIGTERM" "rc=143 muertos=si tmp=0" SIGTERM normal opencode
sig_check "SIGHUP" "rc=129 muertos=si tmp=0" SIGHUP normal opencode
sig_check "SIGINT con el CLI ya terminado y un hijo vivo" "rc=130 muertos=si tmp=0" SIGINT huerfano opencode
sig_check "timeout" "rc=2 muertos=si tmp=0" timeout normal opencode
sig_check "timeout con el CLI ya terminado y un hijo vivo" "rc=2 muertos=si tmp=0" timeout huerfano opencode

# --- 28. Entradas inválidas se rechazan antes de ejecutar; la salida no UTF-8 no pierde resultados ---
mkdir -p "$WORK/raw-bin"
cat > "$WORK/raw-bin/opencode" <<'EOF'
#!/usr/bin/env bash
echo x >> "$RAW_LOG"
eval "${RAW_HOOK:-}"
printf '\377\376\n{"type":"text"}\n'
EOF
chmod +x "$WORK/raw-bin/opencode"
export RAW_LOG="$WORK/raw.log"
for value in -1 0 nan inf 1e300 abc; do
  rm -f "$RAW_LOG"
  PATH="$WORK/raw-bin:$PATH" run_eval run demo-skill --root "$WORK/sig-tree" --out - "--timeout=$value"
  check "--timeout $value: sale 2" test "$CODE" -eq 2
  check "--timeout $value: no ejecuta casos" test ! -e "$RAW_LOG"
done
mkdir -p "$WORK/out-dir"; : > "$WORK/out-file"
for target in "$WORK/out-dir" "$WORK/out-file/sub/r.md"; do
  rm -f "$RAW_LOG"
  PATH="$WORK/raw-bin:$PATH" run_eval run demo-skill --root "$WORK/sig-tree" --out "$target"
  check "--out inválido: sale 2" test "$CODE" -eq 2
  check "--out inválido: no ejecuta casos" test ! -e "$RAW_LOG"
  check "--out inválido: sin traza" lacks "$ERR" "Traceback"
done
PATH="$WORK/raw-bin:$PATH" run_eval run demo-skill --root "$WORK/sig-tree" --out -
check "salida no UTF-8: sale 0" test "$CODE" -eq 0
check "salida no UTF-8: conserva los 5 casos" contains "$OUT" "- Casos: 5"

# --- 29. El destino del informe se comprueba antes de gastar casos y nunca queda a medias ---
raw_run() {  # raw_run <árbol> [args...]: corrida con RAW_LOG limpio
  local tree="$1"; shift
  rm -f "$RAW_LOG"
  PATH="$WORK/raw-bin:$PATH" run_eval run demo-skill --root "$tree" "$@"
}
check_rejected() {  # check_rejected <descripción>
  check "$1: sale 2" test "$CODE" -eq 2
  check "$1: no ejecuta casos" test ! -e "$RAW_LOG"
  check "$1: explica" contains "$ERR" "no se puede escribir"
  check "$1: sin traza" lacks "$ERR" "Traceback"
}
file_mode() { ls -ld "$1" | cut -c1-10; }

DEST="$WORK/dest"; mkdir -p "$DEST"
raw_run "$WORK/sig-tree" --out "$DEST/$(printf 'n%.0s' {1..300}).md"
check_rejected "--out con nombre demasiado largo"

make_tree "$WORK/runs-tree"
if (( EUID != 0 )); then   # root ignora los permisos
  printf 'previo\n' > "$DEST/ro.md"; chmod 0444 "$DEST/ro.md"
  raw_run "$WORK/sig-tree" --out "$DEST/ro.md"
  check_rejected "--out 0444"
  check "--out 0444: conserva el contenido" test "$(cat "$DEST/ro.md")" = previo
  check "--out 0444: conserva el modo" test "$(file_mode "$DEST/ro.md")" = "-r--r--r--"

  mkdir -p "$WORK/ro-dir"; printf 'previo\n' > "$WORK/ro-dir/old.md"; chmod 0555 "$WORK/ro-dir"
  raw_run "$WORK/sig-tree" --out "$WORK/ro-dir/new.md"
  check_rejected "--out en carpeta 0555"
  raw_run "$WORK/sig-tree" --out "$WORK/ro-dir/old.md"
  check "archivo escribible en carpeta 0555: sale 0" test "$CODE" -eq 0
  check "archivo escribible en carpeta 0555: reemplaza el contenido" contains "$(cat "$WORK/ro-dir/old.md")" "- Casos: 5"
  check "archivo escribible en carpeta 0555: sin restos del anterior" lacks "$(cat "$WORK/ro-dir/old.md")" "previo"
  chmod 0755 "$WORK/ro-dir"

  mkdir -p "$WORK/runs-tree/evals/demo-skill/runs"; chmod 0555 "$WORK/runs-tree/evals/demo-skill/runs"
  raw_run "$WORK/runs-tree"
  check_rejected "runs/ 0555"
  chmod 0755 "$WORK/runs-tree/evals/demo-skill/runs"

  # os.replace saltaría un 0444 puesto durante la corrida.
  mkdir -p "$WORK/rec-ro"
  printf 'previo\n' > "$DEST/late.md"
  TMPDIR="$WORK/rec-ro" RAW_HOOK="chmod 0444 '$DEST/late.md'" raw_run "$WORK/sig-tree" --out "$DEST/late.md"
  check "0444 durante la corrida: sale 2" test "$CODE" -eq 2
  check "0444 durante la corrida: conserva el contenido" test "$(cat "$DEST/late.md")" = previo
  check "0444 durante la corrida: guarda el informe aparte" contains "$(cat "$WORK/rec-ro"/* 2>/dev/null)" "- Casos: 5"
  check "0444 durante la corrida: sin traza" lacks "$ERR" "Traceback"
else
  echo "SKIP: destinos sin permiso de escritura (root los ignora)"
fi
rm -rf "$WORK/runs-tree/evals/demo-skill/runs"; : > "$WORK/runs-tree/evals/demo-skill/runs"
raw_run "$WORK/runs-tree"
check_rejected "runs/ es un archivo"

# El destino deja de servir durante la corrida (vale también para root).
mkdir -p "$WORK/swap" "$WORK/rec"
TMPDIR="$WORK/rec" RAW_HOOK="[ ! -d '$WORK/swap' ] || { rm -rf '$WORK/swap'; : > '$WORK/swap'; }" \
  raw_run "$WORK/sig-tree" --out "$WORK/swap/r.md"
rec_files=( "$WORK/rec"/* )
check "destino perdido: sale 2" test "$CODE" -eq 2
check "destino perdido: ejecutó los 5 casos" test "$(wc -l < "$RAW_LOG" | tr -d ' ')" -eq 5
check "destino perdido: un solo archivo de recuperación" test "${#rec_files[@]}" -eq 1
check "destino perdido: recupera los 5 casos" contains "$(cat "${rec_files[0]}" 2>/dev/null)" "- Casos: 5"
check "destino perdido: informa de la ruta" contains "$ERR" "${rec_files[0]}"
check "destino perdido: sin traza" lacks "$ERR" "Traceback"

# El informe (> 1 KB por el nombre del modelo) no cabe en ningún sitio: sale por stdout y el
# previo no se toca.
mkdir -p "$WORK/full" "$WORK/full-tmp"; printf 'previo\n' > "$WORK/full/r.md"
OUT="$( (ulimit -f 1; PATH="$WORK/raw-bin:$PATH" TMPDIR="$WORK/full-tmp" \
  python3 "$SCRIPT" run demo-skill --root "$WORK/sig-tree" --out "$WORK/full/r.md" \
  --model "$(printf 'm%.0s' {1..3000})") 2>&1)"; CODE=$?
check "escritura imposible: sale 2" test "$CODE" -eq 2
check "escritura imposible: imprime el informe" contains "$OUT" "- Casos: 5"
check "escritura imposible: sin traza" lacks "$OUT" "Traceback"
check "escritura imposible: conserva el informe anterior" test "$(cat "$WORK/full/r.md")" = previo
check "escritura imposible: sin temporales" test "$(ls -A "$WORK/full" "$WORK/full-tmp" | grep -c eval-kit)" -eq 0

rm -rf "$DEST"; mkdir -p "$DEST"
printf 'previo\n' > "$DEST/r.md"; chmod 0640 "$DEST/r.md"
RAW_HOOK='kill -TERM "$PPID"' raw_run "$WORK/sig-tree" --out "$DEST/r.md"
check "corrida interrumpida: sale 143" test "$CODE" -eq 143
check "corrida interrumpida: conserva el informe anterior" test "$(cat "$DEST/r.md")" = previo
raw_run "$WORK/sig-tree" --out "$DEST/r.md"
check "--out existente: sale 0" test "$CODE" -eq 0
check "--out existente: guarda el informe" contains "$(cat "$DEST/r.md")" "- Casos: 5"
check "--out existente: reemplaza todo el contenido" lacks "$(cat "$DEST/r.md")" "previo"
check "--out existente: conserva el modo" test "$(file_mode "$DEST/r.md")" = "-rw-r-----"
printf 'previo\n' > "$DEST/r.md"; ln -s r.md "$DEST/link.md"
raw_run "$WORK/sig-tree" --out "$DEST/link.md"
check "--out enlace: sigue siendo un enlace" test -L "$DEST/link.md"
check "--out enlace: escribe en su destino" contains "$(cat "$DEST/r.md")" "- Casos: 5"
old_umask="$(umask)"; umask 027
raw_run "$WORK/sig-tree" --out "$DEST/new.md"
umask "$old_umask"
check "--out nuevo: respeta umask" test "$(file_mode "$DEST/new.md")" = "-rw-r-----"
check "--out: sin temporales" test "$(ls -A "$DEST" | tr '\n' ' ')" = "link.md new.md r.md "
raw_run "$WORK/sig-tree" --out /dev/stdout
check "--out /dev/stdout: sale 0" test "$CODE" -eq 0
check "--out /dev/stdout: imprime el informe" contains "$OUT" "- Casos: 5"

# --- 30. La estrategia de guardado se decide antes de evaluar: reemplazo o reescritura en su sitio ---
check_unsaveable() {  # check_unsaveable <descripción> <archivo> <ls -l previo>
  check_rejected "$1"
  check "$1: dice por qué" contains "$ERR" "no se podría conservar el informe anterior"
  check "$1: mismo modo, tamaño y mtime" test "$(ls -ld "$2")" = "$3"
  chmod u+r "$2"
  check "$1: conserva el contenido" test "$(cat "$2")" = previo
  check "$1: sin archivo de recuperación" test -z "$(ls -A "$WORK/rec30")"
}
LINKS="$WORK/links"; mkdir -p "$LINKS" "$WORK/rec30"
if (( EUID != 0 )); then
  mkdir -p "$WORK/wo-dir"; printf 'previo\n' > "$WORK/wo-dir/r.md"
  touch -t 200101010000 "$WORK/wo-dir/r.md"; chmod 0200 "$WORK/wo-dir/r.md"; chmod 0555 "$WORK/wo-dir"
  before="$(ls -ld "$WORK/wo-dir/r.md")"
  TMPDIR="$WORK/rec30" raw_run "$WORK/sig-tree" --out "$WORK/wo-dir/r.md"
  check_unsaveable "0200 en carpeta 0555" "$WORK/wo-dir/r.md" "$before"
  check "0200 en carpeta 0555: sin temporales" test "$(ls -A "$WORK/wo-dir")" = r.md
  chmod 0755 "$WORK/wo-dir"; chmod 0200 "$WORK/wo-dir/r.md"
  raw_run "$WORK/sig-tree" --out "$WORK/wo-dir/r.md"
  check "0200 en carpeta 0755: sale 0" test "$CODE" -eq 0
  check "0200 en carpeta 0755: conserva el modo" test "$(file_mode "$WORK/wo-dir/r.md")" = "--w-------"
  chmod u+r "$WORK/wo-dir/r.md"
  check "0200 en carpeta 0755: guarda el informe" contains "$(cat "$WORK/wo-dir/r.md")" "- Casos: 5"

  printf 'previo\n' > "$LINKS/wo.md"; ln "$LINKS/wo.md" "$LINKS/wo2.md"
  touch -t 200101010000 "$LINKS/wo.md"; chmod 0200 "$LINKS/wo.md"
  before="$(ls -ld "$LINKS/wo.md")"
  TMPDIR="$WORK/rec30" raw_run "$WORK/sig-tree" --out "$LINKS/wo.md"
  check_unsaveable "enlaces duros 0200" "$LINKS/wo.md" "$before"
  check "enlaces duros 0200: siguen enlazados" test "$LINKS/wo.md" -ef "$LINKS/wo2.md"
  rm -f "$LINKS/wo.md" "$LINKS/wo2.md"
else
  echo "SKIP: destinos 0200 (root ignora los permisos)"
fi

printf 'previo\n' > "$LINKS/a.md"; ln "$LINKS/a.md" "$LINKS/b.md"
OUT="$( (ulimit -f 1; PATH="$WORK/raw-bin:$PATH" TMPDIR="$WORK/rec30" \
  python3 "$SCRIPT" run demo-skill --root "$WORK/sig-tree" --out "$LINKS/a.md" \
  --model "$(printf 'm%.0s' {1..3000})") 2>&1)"; CODE=$?
check "enlaces duros, escritura imposible: sale 2" test "$CODE" -eq 2
check "enlaces duros, escritura imposible: imprime el informe" contains "$OUT" "- Casos: 5"
check "enlaces duros, escritura imposible: sin traza" lacks "$OUT" "Traceback"
check "enlaces duros, escritura imposible: ambos conservan lo anterior" \
  test "$(cat "$LINKS/a.md" "$LINKS/b.md" | tr '\n' ' ')" = "previo previo "
printf 'previo %.0s' {1..3000} > "$LINKS/a.md"   # más largo que el informe: hay que truncar
raw_run "$WORK/sig-tree" --out "$LINKS/a.md"
check "enlaces duros: sale 0" test "$CODE" -eq 0
check "enlaces duros: mismo inodo" test "$LINKS/a.md" -ef "$LINKS/b.md"
check "enlaces duros: el otro nombre tiene el informe nuevo" contains "$(cat "$LINKS/b.md")" "- Casos: 5"
check "enlaces duros: sin restos del anterior" lacks "$(cat "$LINKS/b.md")" "previo"
check "enlaces duros: sin temporales" test "$(ls -A "$LINKS" | tr '\n' ' ')" = "a.md b.md "
unset RAW_LOG
make_tree "$WORK/hidden"; mkdir -p "$WORK/hidden/evals/.cache"
run_eval validate --root "$WORK/hidden" --strict
check "carpeta oculta en evals/: se ignora" test "$CODE" -eq 0
printf 'must_trigger:\n  - "\377"\n' > "$WORK/hidden/evals/demo-skill/triggers.yaml"
run_eval validate --root "$WORK/hidden"
check "triggers.yaml no UTF-8: sale 1" test "$CODE" -eq 1
check "triggers.yaml no UTF-8: sin traza" lacks "$ERR" "Traceback"

echo "eval_kit_test: $passed passed, $failed failed"
(( failed == 0 ))
