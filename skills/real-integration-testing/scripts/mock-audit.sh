#!/usr/bin/env bash
# Audita archivos de test para detectar sobre-mockeo (MOCK-HEAVY) comparando el número
# de construcciones de mock contra el umbral --max-mocks y el número de aserciones.
#
# Uso:
#   mock-audit.sh [--base REF] [--max-mocks N] [--strict] [-h] [archivos...]
#
# Opciones:
#   --base REF       Analiza solo archivos de test cambiados respecto a REF en git.
#   --max-mocks N    Umbral máximo de mocks por archivo antes de marcar MOCK-HEAVY (defecto: 5).
#   --strict         Sale con código 1 si al menos un archivo queda marcado MOCK-HEAVY.
#   -h, --help       Muestra esta ayuda.
#
# Códigos de salida:
#   0  Auditoría completada (en modo reporte, o en --strict sin archivos marcados).
#   1  En modo --strict, se detectaron archivos MOCK-HEAVY.
#   2  Error de uso, ruta inexistente, referencia git inválida o enumeración de archivos
#      incompleta (falló find, sort o git; find falla si hay una carpeta ilegible): no hay informe.
set -euo pipefail

usage() {
  awk 'NR>1 { if ($0 ~ /^#/) { sub(/^# ?/, ""); print } else exit }' "$0"
}

BASE=""
MAX_MOCKS=5
STRICT=0
INPUTS=()

while (( $# )); do
  case "$1" in
    --base)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --base requiere una referencia git." >&2; exit 2; }
      BASE="$1"
      ;;
    --base=*) BASE="${1#--base=}" ;;
    --max-mocks)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --max-mocks requiere un entero >= 0." >&2; exit 2; }
      MAX_MOCKS="$1"
      ;;
    --max-mocks=*) MAX_MOCKS="${1#--max-mocks=}" ;;
    --strict) STRICT=1 ;;
    -h|--help) usage; exit 0 ;;
    --) shift; while (( $# )); do INPUTS+=("$1"); shift; done; break ;;
    -*)
      echo "Error: opción desconocida: $1" >&2
      usage >&2
      exit 2
      ;;
    *) INPUTS+=("$1") ;;
  esac
  shift
done

if [[ ! "$MAX_MOCKS" =~ ^[0-9]+$ ]]; then
  echo "Error: --max-mocks debe ser un entero no negativo (recibido: '$MAX_MOCKS')." >&2
  exit 2
fi
MAX_MOCKS=$((10#$MAX_MOCKS))

is_test_file() {
  local f="$1"
  local base="${f##*/}"
  local lower="${f,,}"
  local lower_base="${base,,}"
  [[ "$lower" == *"/__tests__/"* || "$lower" == "__tests__/"* ]] && return 0
  [[ "$lower" == *"/tests/"* || "$lower" == "tests/"* ]] && return 0
  [[ "$lower" == *"/test/"* || "$lower" == "test/"* ]] && return 0
  [[ "$lower" == *"src/test/"* ]] && return 0
  [[ "$lower_base" == *".test."* || "$lower_base" == *".spec."* ]] && return 0
  [[ "$lower_base" == *"_test."* || "$lower_base" == "test_"* ]] && return 0
  [[ "$base" == *Test.java || "$base" == *Tests.java || "$base" == *IT.java ]] && return 0
  [[ "$base" == *Test.kt || "$base" == *Spec.kt || "$base" == *Tests.cs || "$base" == *Test.cs ]] && return 0
  if [[ "$lower_base" == *".rs" && -f "$f" ]] && grep -qE '#\[(cfg\(test\)|test)\]' "$f"; then
    return 0
  fi
  return 1
}

FILES=()
declare -A SEEN=()
# Las rutas pasan por un archivo temporal para poder comprobar el estado de quien las enumera:
# dentro de `< <(...)` un fallo se perdería y parecería que no hay tests.
list_failed() { echo "Error: no pude enumerar los archivos ($1): auditoría incompleta, sin informe." >&2; exit 2; }
LIST=""
make_list() {  # solo al enumerar: auditar archivos sueltos no necesita un temporal
  [[ -z "$LIST" ]] || return 0
  LIST="$(mktemp "${TMPDIR:-/tmp}/mock-audit.XXXXXX")" || list_failed "no hay dónde crear el temporal"
  trap 'rm -f "$LIST"' EXIT
}
# Lee de stdin rutas separadas por NUL y agrega cada archivo de test una sola vez.
# Con `git -z` los nombres llegan sin comillas ni escapes, sean cuales sean sus caracteres.
add_from_git() {
  local f
  while IFS= read -r -d '' f; do
    [[ -n "$f" && -f "$f" && -z "${SEEN[$f]:-}" && ! "$f" -ef "$LIST" ]] || continue
    SEEN[$f]=1
    is_test_file "$f" && FILES+=("$f")
  done
  return 0
}
if (( ${#INPUTS[@]} > 0 )); then
  for p in "${INPUTS[@]}"; do
    if [[ -f "$p" ]]; then
      FILES+=("$p")
    elif [[ -d "$p" ]]; then
      make_list
      find "$p" \( -type d \( -name .git -o -name node_modules -o -name target -o -name .venv -o -name venv -o -name dist -o -name build -o -name .next -o -name .tox -o -name __pycache__ \) -prune \) -o \( -type f -print0 \) | LC_ALL=C sort -z > "$LIST" || list_failed "carpeta '$p'"
      while IFS= read -r -d '' f; do
        [[ -n "$f" && -f "$f" && ! "$f" -ef "$LIST" ]] || continue
        is_test_file "$f" && FILES+=("$f")
      done < "$LIST"
    else
      echo "Error: no existe la ruta '$p'." >&2
      exit 2
    fi
  done
elif [[ -n "$BASE" ]]; then
  if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "Error: --base requiere ejecutarse dentro de un repositorio git." >&2
    exit 2
  fi
  if ! git rev-parse --verify --quiet "${BASE}^{commit}" >/dev/null; then
    echo "Error: la referencia base '$BASE' no existe." >&2
    exit 2
  fi
  MERGE_BASE="$(git merge-base "$BASE" HEAD 2>/dev/null || printf '%s' "$BASE")"
  make_list
  {
    git diff -z --relative --name-only --diff-filter=AMR "$MERGE_BASE" &&
    git ls-files -z --others --exclude-standard
  } > "$LIST" || list_failed "git, cambios desde '$BASE'"
  add_from_git < "$LIST"
else
  if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "Error: indica archivos como argumento o ejecuta dentro de un repositorio git." >&2
    exit 2
  fi
  make_list
  {
    git ls-files -z &&
    git ls-files -z --others --exclude-standard
  } > "$LIST" || list_failed "git ls-files"
  add_from_git < "$LIST"
fi

if (( ${#FILES[@]} == 0 )); then
  echo "No se encontraron archivos de test para auditar."
  exit 0
fi

MOCK_RE='jest\.mock\(|vi\.mock\(|jest\.fn\(|vi\.fn\(|jest\.spyOn\(|vi\.spyOn\(|sinon\.stub\(|sinon\.mock\(|mockResolvedValue|mockReturnValue|mock\.patch|@patch\(|MagicMock\(|AsyncMock\(|\bMock\(|mocker\.patch|Mockito\.mock\(|@Mock\b|@MockBean\b|@MockitoBean\b|mockk\(|new Mock<|Substitute\.For<|gomock\.NewController'
ASSERT_RE='\bexpect\(|\bassertThat\(|\bassert_eq!|\bassert_ne!|\bassert!|\bmatches!|\bprop_assert|\bAssert\.|\brequire\.[A-Z]|\bassert\.[A-Za-z_$]|\bassert[A-Z][A-Za-z0-9_]*\(|\bassert[[:space:]]'

printf '| Archivo | Mocks | Aserciones | Testcontainers | Estado |\n'
printf '|---|---:|---:|---|---|\n'

flagged=0
tc_count=0

for f in "${FILES[@]}"; do
  shown="${f//$'\n'/\\n}"  # un salto de línea en el nombre partiría la tabla
  if [[ ! -r "$f" ]]; then
    printf '| `%s` | - | - | - | UNREADABLE |\n' "$shown"
    flagged=$((flagged + 1))
    continue
  fi
  cleaned="$(grep -Ev '^[[:space:]]*(//|#|/\*|\*|import[[:space:]]|from[[:space:]])' "$f" || true)"
  mocks="$({ printf '%s\n' "$cleaned" | grep -Eo "$MOCK_RE" || true; } | wc -l | tr -d ' ')"
  asserts="$({ printf '%s\n' "$cleaned" | grep -Eo "$ASSERT_RE" || true; } | wc -l | tr -d ' ')"
  mocks=$((10#$mocks))
  asserts=$((10#$asserts))
  if grep -iEq 'testcontainers' "$f"; then
    tc="si"
    tc_count=$((tc_count + 1))
  else
    tc="no"
  fi
  if (( mocks > MAX_MOCKS || mocks > asserts )); then
    flag="MOCK-HEAVY"
    flagged=$((flagged + 1))
  else
    flag="OK"
  fi
  printf '| `%s` | %d | %d | %s | %s |\n' "$shown" "$mocks" "$asserts" "$tc" "$flag"
done

echo ""
echo "Resumen: ${#FILES[@]} archivo(s) auditados | MOCK-HEAVY: $flagged | con Testcontainers: $tc_count (umbral --max-mocks=$MAX_MOCKS)"

if (( STRICT && flagged > 0 )); then
  exit 1
fi
exit 0
