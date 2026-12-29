#!/usr/bin/env bash
# Tests para skills/log-papercut/scripts/papercut.sh.
# Ejecución: bash tests/papercut_test.sh (sin red ni dependencias externas).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/log-papercut/scripts/papercut.sh"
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

# Igual que run_cmd, pero antepone un `date` falso para fijar el timestamp.
run_cmd_fixed_date() {
  OUT="$(PATH="$WORK/bin:$PATH" bash "$SCRIPT" "$@" 2>"$WORK/stderr")"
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
file_count() { find "$1" -maxdepth 1 -type f -name '*.md' 2>/dev/null | wc -l | tr -d ' '; }

# --- 0. --help documenta la interfaz y sale 0
run_cmd --help
check "--help: sale 0" test "$CODE" -eq 0
check "--help: documenta --skill" contains "$OUT" "--skill"
check "--help: documenta --title" contains "$OUT" "--title"
check "--help: documenta --expected" contains "$OUT" "--expected"
check "--help: documenta --workaround" contains "$OUT" "--workaround"
check "--help: documenta --dir" contains "$OUT" "--dir"
check "--help: documenta PAPERCUTS_ROOT" contains "$OUT" "PAPERCUTS_ROOT"

# --- 1. Creación completa con --dir temporal
run_cmd --skill verification-metrics \
  --title "Catch-rate falla con ledger vacío" \
  --expected "Sale 2 y explica que el ledger está vacío" \
  --happened "Sale 0 y no imprime nada" \
  --workaround "Revisar el CSV a mano" \
  --fix "Validar que exista al menos una fila" \
  --agent claude-code \
  --dir "$WORK/repo-a"

check "creación: sale 0" test "$CODE" -eq 0
check "creación: reporta la ruta creada" contains "$OUT" "$WORK/repo-a/papercuts/verification-metrics/"
check "creación: escribe exactamente un reporte" test "$(file_count "$WORK/repo-a/papercuts/verification-metrics")" -eq 1

# --- 1b. Aislamiento por PAPERCUTS_ROOT y precedencia de --dir
OUT="$(PAPERCUTS_ROOT="$WORK/repo-env" bash "$SCRIPT" --skill toolkit \
  --title "Aislamiento por entorno" 2>"$WORK/stderr")"
CODE=$?
check "PAPERCUTS_ROOT: sale 0" test "$CODE" -eq 0
check "PAPERCUTS_ROOT: escribe bajo la raíz indicada" \
  test "$(file_count "$WORK/repo-env/papercuts/toolkit")" -eq 1

OUT="$(PAPERCUTS_ROOT="$WORK/repo-env" bash "$SCRIPT" --skill toolkit \
  --title "Dir gana al entorno" --dir "$WORK/repo-dir" 2>"$WORK/stderr")"
CODE=$?
check "--dir: sale 0" test "$CODE" -eq 0
check "--dir: gana sobre PAPERCUTS_ROOT" \
  test "$(file_count "$WORK/repo-dir/papercuts/toolkit")" -eq 1
check "--dir: no escribe en PAPERCUTS_ROOT" \
  test "$(find "$WORK/repo-env/papercuts/toolkit" -name '*dir-gana*' | wc -l | tr -d ' ')" -eq 0

mapfile -t FILES < <(find "$WORK/repo-a/papercuts/verification-metrics" -maxdepth 1 -type f -name '*.md' | sort)
REPORT="${FILES[0]:-}"
FILE_NAME="$(basename "${REPORT:-}")"
check "nombre: timestamp y slug del título" matches "$FILE_NAME" '^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}-catch-rate-falla-con-ledger-vacio\.md$'

CONTENT="$(cat "$REPORT" 2>/dev/null || true)"
check "campos: fecha" contains "$CONTENT" "- **Fecha**: "
check "campos: skill" contains "$CONTENT" "- **Skill**: verification-metrics"
check "campos: agente" contains "$CONTENT" "- **Agente**: claude-code"
check "campos: estado open" contains "$CONTENT" "- **Estado**: open"
check "campos: objetivo" contains "$CONTENT" "## Objetivo"
check "campos: título como objetivo" contains "$CONTENT" "Catch-rate falla con ledger vacío"
check "campos: esperado" contains "$CONTENT" "## Esperado"
check "campos: esperado con valor" contains "$CONTENT" "Sale 2 y explica que el ledger está vacío"
check "campos: ocurrido" contains "$CONTENT" "## Ocurrido"
check "campos: ocurrido con valor" contains "$CONTENT" "Sale 0 y no imprime nada"
check "campos: workaround" contains "$CONTENT" "## Workaround"
check "campos: workaround con valor" contains "$CONTENT" "Revisar el CSV a mano"
check "campos: fix propuesto" contains "$CONTENT" "## Fix propuesto"
check "campos: fix con valor" contains "$CONTENT" "Validar que exista al menos una fila"

# --- 2. Slug ASCII en minúsculas: mayúsculas, acentos y puntuación
run_cmd --skill toolkit \
  --title "Flag --dry-run NO existe (v2.1)!" \
  --dir "$WORK/repo-b"
check "slug: sale 0" test "$CODE" -eq 0
mapfile -t SLUG_FILES < <(find "$WORK/repo-b/papercuts/toolkit" -maxdepth 1 -type f -name '*.md' | sort)
SLUG_NAME="$(basename "${SLUG_FILES[0]:-}")"
check "slug: normaliza ASCII y minúsculas" matches "$SLUG_NAME" '^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}-flag-dry-run-no-existe-v2-1\.md$'

# --- 3. Nunca sobrescribe (timestamp fijo para forzar colisión)
mkdir -p "$WORK/bin"
cat > "$WORK/bin/date" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "+%Y-%m-%d-%H%M%S" ]]; then
  printf '2026-12-02-101112\n'
else
  printf '2026-12-02 10:11:12\n'
fi
EOF
chmod +x "$WORK/bin/date"

run_cmd_fixed_date --skill test-skill --title "Colisión" --dir "$WORK/repo-c"
FIRST="$WORK/repo-c/papercuts/test-skill/2026-12-02-101112-colision.md"
check "no sobrescritura: primer reporte creado" test -f "$FIRST"
cp "$FIRST" "$WORK/first.bak"

run_cmd_fixed_date --skill test-skill --title "Colisión" --dir "$WORK/repo-c"
check "no sobrescritura: segundo intento sale distinto de 0" test "$CODE" -ne 0
check "no sobrescritura: explica que ya existe" contains "$ERR" "existe"
check "no sobrescritura: conserva el contenido original" cmp -s "$FIRST" "$WORK/first.bak"
check "no sobrescritura: no crea archivos extra" test "$(file_count "$WORK/repo-c/papercuts/test-skill")" -eq 1

# --- 4. Skill inválido -> exit 2 y no escribe nada
run_cmd --skill "Bad_Skill" --title "Nombre inválido" --dir "$WORK/repo-d"
check "skill inválido: sale 2" test "$CODE" -eq 2
check "skill inválido: explica el formato" contains "$ERR" "skill"
check "skill inválido: no crea directorio" test ! -e "$WORK/repo-d/papercuts/Bad_Skill"

# --- 5. Argumentos inválidos -> exit 2
run_cmd --title "Sin skill" --dir "$WORK/repo-e"
check "sin --skill: sale 2" test "$CODE" -eq 2

run_cmd --skill toolkit --title "" --dir "$WORK/repo-e"
check "título vacío: sale 2" test "$CODE" -eq 2

run_cmd --skill toolkit --title "Opción desconocida" --bogus --dir "$WORK/repo-e"
check "opción desconocida: sale 2" test "$CODE" -eq 2

# --- 6. Campos opcionales ausentes usan marcador explícito
run_cmd --skill toolkit --title "Reporte mínimo" --dir "$WORK/repo-f"
check "mínimo: sale 0" test "$CODE" -eq 0
mapfile -t MIN_FILES < <(find "$WORK/repo-f/papercuts/toolkit" -maxdepth 1 -type f -name '*.md' | sort)
MIN_CONTENT="$(cat "${MIN_FILES[0]:-}" 2>/dev/null || true)"
check "mínimo: estado open" contains "$MIN_CONTENT" "- **Estado**: open"
check "mínimo: workaround no informado" contains "$MIN_CONTENT" "## Workaround"
check "mínimo: conserva todas las secciones" contains "$MIN_CONTENT" "## Fix propuesto"

# --- 7. --goal separa el objetivo del título
run_cmd --skill toolkit --title "El flag falla" --goal "Validar el catálogo" --dir "$WORK/repo-g"
check "--goal: sale 0" test "$CODE" -eq 0
GOAL_CONTENT="$(cat "$WORK"/repo-g/papercuts/toolkit/*-el-flag-falla.md 2>/dev/null)"
check "--goal: se escribe en Objetivo" contains "$GOAL_CONTENT" $'## Objetivo\n\nValidar el catálogo\n'
check "--goal: el título no cambia" contains "$GOAL_CONTENT" "# Papercut: El flag falla"
run_cmd --skill toolkit --title "Sin valor" --dir "$WORK/repo-g" --goal
check "--goal sin valor: sale 2" test "$CODE" -eq 2
check "--help: documenta --goal" contains "$(bash "$SCRIPT" --help)" "--goal"

# --- 8. Duplicado: se detecta antes de crear, sin depender del segundo
DUP="$WORK/repo-h/papercuts/toolkit"
mkdir -p "$DUP"
OLD_REPORT="$DUP/2026-01-01-000000-el-comando-falla-con-tildes-aqui.md"
printf '# Papercut: El comando falla con tildes aquí\n\n- **Fecha**: 2026-01-01 00:00:00\n- **Estado**: open\n' > "$OLD_REPORT"
run_cmd --skill toolkit --title "El comando falla con tildes aquí" --dir "$WORK/repo-h"
check "duplicado: sale 1" test "$CODE" -eq 1
check "duplicado: imprime la ruta existente" contains "$ERR" "$OLD_REPORT"
check "duplicado: no crea archivo" test "$(file_count "$DUP")" -eq 1
run_cmd --skill toolkit --title "EL COMANDO falla, con tildes aqui!" --dir "$WORK/repo-h"
check "duplicado: ignora mayúsculas, tildes y puntuación" test "$CODE" -eq 1
run_cmd --skill otro --title "El comando falla con tildes aquí" --dir "$WORK/repo-h"
check "duplicado: otro skill no cuenta" test "$CODE" -eq 0
run_cmd --skill toolkit --title "El comando falla con tildes" --dir "$WORK/repo-h"
check "duplicado: un título más corto no cuenta" test "$CODE" -eq 0
run_cmd --skill toolkit --title "El comando falla con tildes aquí" --allow-duplicate --dir "$WORK/repo-h"
check "--allow-duplicate: crea el reporte" test "$CODE" -eq 0
for state in fixed wontfix duplicate; do
  mkdir -p "$WORK/repo-$state/papercuts/toolkit"
  sed "s/: open/: $state/" "$OLD_REPORT" > "$WORK/repo-$state/papercuts/toolkit/2026-01-01-000000-viejo.md"
  run_cmd --skill toolkit --title "El comando falla con tildes aquí" --dir "$WORK/repo-$state"
  check "reporte $state: la recurrencia se puede registrar" test "$CODE" -eq 0
done
LONG="Un título muy largo que supera los sesenta caracteres del nombre de archivo"
run_cmd --skill toolkit --title "$LONG dos" --dir "$WORK/repo-j"
run_cmd_fixed_date --skill toolkit --title "$LONG tres" --dir "$WORK/repo-j"
check "títulos largos distintos: no se confunden" test "$CODE" -eq 0

# --- 9. El slug no depende del locale
for loc in C POSIX; do
  LC_ALL=$loc run_cmd --skill toolkit --title "SECCIÓN inválida: Ñandú, çà y Über" --dir "$WORK/repo-loc-$loc"
  check "slug con LC_ALL=$loc: translitera" test "$(basename "$WORK/repo-loc-$loc"/papercuts/toolkit/*.md | cut -c19-)" = "seccion-invalida-nandu-ca-y-uber.md"
done

echo "papercut_test: $passed passed, $failed failed"
(( failed == 0 ))
