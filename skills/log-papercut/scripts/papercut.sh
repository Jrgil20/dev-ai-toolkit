#!/usr/bin/env bash
# Registra un papercut (fricción real de una herramienta o flujo de trabajo)
# en papercuts/<skill>/YYYY-MM-DD-HHMMSS-<slug>.md, sin sobrescribir.
#
# Uso:
#   papercut.sh --skill NOMBRE --title TEXTO [opciones]
#
# Requeridos:
#   --skill NOMBRE       Skill o herramienta afectada (minúsculas, números y guiones).
#   --title TEXTO        Hecho observable que se intentaba lograr (una frase).
#
# Opcionales:
#   --goal TEXTO         Qué se intentaba lograr; sin esta opción, Objetivo repite el título.
#   --expected TEXTO     Comportamiento esperado según la ayuda o documentación.
#   --happened TEXTO     Comportamiento observado (comando y salida relevante).
#   --workaround TEXTO   Alternativa aplicada para seguir trabajando.
#   --fix TEXTO          Fix propuesto para el dueño del skill o herramienta.
#   --agent NOMBRE       Agente o persona que registra el papercut.
#   --dir DIR            Raíz donde crear papercuts/ (por defecto, la raíz del repo).
#   --allow-duplicate    Crea el reporte aunque ya haya uno en estado open o triaged con el mismo título.
#   PAPERCUTS_ROOT       Variable de entorno: raíz alternativa; --dir tiene precedencia.
#   -h, --help           Muestra esta ayuda.
#
# Destino:
#   <raíz>/papercuts/<skill>/YYYY-MM-DD-HHMMSS-<slug>.md
#
# Códigos de salida:
#   0  Reporte creado.
#   1  Ya existe un reporte open o triaged del mismo skill con el mismo título (imprime su ruta),
#      o un archivo con ese nombre (nunca se sobrescribe).
#   2  Uso inválido, --skill/--title ausentes o valores inválidos.
set -euo pipefail

usage() {
  awk 'NR>1 { if ($0 ~ /^#/) { sub(/^# ?/, ""); print } else exit }' "$0"
}

die() {
  echo "Error: $*" >&2
  exit 2
}

field_or_placeholder() {
  if [[ -n "$1" ]]; then
    printf '%s' "$1"
  else
    printf '(no informado)'
  fi
}

# Convierte un título en slug ASCII en minúsculas:
# translitera acentos, reemplaza cualquier otro carácter por "-",
# colapsa guiones repetidos y recorta los de los extremos. No depende del locale.
slugify() {
  local s
  s="$(printf '%s' "$1" \
    | LC_ALL=C sed -E \
          -e 's/Á|À|Â|Ä|Ã|Å|á|à|â|ä|ã|å/a/g' \
          -e 's/É|È|Ê|Ë|é|è|ê|ë/e/g' \
          -e 's/Í|Ì|Î|Ï|í|ì|î|ï/i/g' \
          -e 's/Ó|Ò|Ô|Ö|Õ|ó|ò|ô|ö|õ/o/g' \
          -e 's/Ú|Ù|Û|Ü|ú|ù|û|ü/u/g' \
          -e 's/Ñ|ñ/n/g' \
          -e 's/Ç|ç/c/g' \
    | LC_ALL=C tr 'A-Z' 'a-z' \
    | LC_ALL=C tr -c 'a-z0-9' '-' \
    | LC_ALL=C tr -s '-' \
    | LC_ALL=C sed -e 's/^-//' -e 's/-$//')"
  printf '%s' "$s"
}

# Imprime el primer reporte sin cerrar del skill cuyo título normalizado es igual a $2.
find_duplicate() {
  local dir="$1" full_slug="$2" file line title state
  for file in "$dir"/*.md; do
    [[ -f "$file" && -r "$file" ]] || continue
    title=""; state=""
    while IFS= read -r line || [[ -n "$line" ]]; do
      case "$line" in
        '# Papercut: '*) [[ -n "$title" ]] || title="${line#\# Papercut: }" ;;
        '- **Estado**: '*) state="${line#*: }"; break ;;
        '## '*) break ;;
      esac
    done < "$file"
    case "$state" in fixed*|wontfix*|duplicate*) continue ;; esac
    if [[ -n "$title" && "$(slugify "$title")" == "$full_slug" ]]; then
      printf '%s' "$file"
      return 0
    fi
  done
  return 1
}

SKILL=""
TITLE=""
GOAL=""
ALLOW_DUPLICATE=0
EXPECTED=""
HAPPENED=""
WORKAROUND=""
FIX=""
AGENT=""
DIR=""

while (( $# )); do
  case "$1" in
    --skill)
      [[ $# -ge 2 ]] || die "--skill requiere un valor."
      SKILL="$2"; shift ;;
    --title)
      [[ $# -ge 2 ]] || die "--title requiere un valor."
      TITLE="$2"; shift ;;
    --goal)
      [[ $# -ge 2 ]] || die "--goal requiere un valor."
      GOAL="$2"; shift ;;
    --allow-duplicate)
      ALLOW_DUPLICATE=1 ;;
    --expected)
      [[ $# -ge 2 ]] || die "--expected requiere un valor."
      EXPECTED="$2"; shift ;;
    --happened)
      [[ $# -ge 2 ]] || die "--happened requiere un valor."
      HAPPENED="$2"; shift ;;
    --workaround)
      [[ $# -ge 2 ]] || die "--workaround requiere un valor."
      WORKAROUND="$2"; shift ;;
    --fix)
      [[ $# -ge 2 ]] || die "--fix requiere un valor."
      FIX="$2"; shift ;;
    --agent)
      [[ $# -ge 2 ]] || die "--agent requiere un valor."
      AGENT="$2"; shift ;;
    --dir)
      [[ $# -ge 2 ]] || die "--dir requiere un valor."
      DIR="$2"; shift ;;
    -h|--help)
      usage
      exit 0 ;;
    *)
      echo "Error: argumento desconocido: $1" >&2
      usage >&2
      exit 2 ;;
  esac
  shift
done

[[ -n "$SKILL" ]] || die "falta --skill (nombre del skill o herramienta afectada)."
[[ -n "$TITLE" ]] || die "falta --title (hecho observable que se intentaba lograr)."
[[ -n "${TITLE//[[:space:]]/}" ]] || die "--title no puede estar vacío."

if [[ ! "$SKILL" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
  die "--skill '$SKILL' inválido; usa minúsculas ASCII, números y guiones (ej. verification-metrics)."
fi

SCRIPT_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(dirname -- "$SCRIPT_PATH")"
REPO_ROOT="$(readlink -f -- "$SCRIPT_DIR/../../..")"
ROOT_DIR="${DIR:-${PAPERCUTS_ROOT:-$REPO_ROOT}}"

if [[ -e "$ROOT_DIR" && ! -d "$ROOT_DIR" ]]; then
  die "--dir '$ROOT_DIR' existe y no es un directorio."
fi

FULL_SLUG="$(slugify "$TITLE")"
SLUG="${FULL_SLUG:0:60}"
SLUG="${SLUG%-}"
[[ -n "$SLUG" ]] || die "--title no produce un slug ASCII utilizable; agrega texto o números."

STAMP="$(date '+%Y-%m-%d-%H%M%S')"
FECHA="$(date '+%Y-%m-%d %H:%M:%S')"
OUT_DIR="$ROOT_DIR/papercuts/$SKILL"
DEST="$OUT_DIR/$STAMP-$SLUG.md"

if (( ! ALLOW_DUPLICATE )) && DUPLICATE="$(find_duplicate "$OUT_DIR" "$FULL_SLUG")"; then
  echo "Error: ya existe un reporte sin cerrar con ese título: '$DUPLICATE'. Agrega ahí una ocurrencia fechada; si la causa es otra, cambia el título o usa --allow-duplicate." >&2
  exit 1
fi

mkdir -p -- "$OUT_DIR"

if [ -e "$DEST" ]; then
  echo "Error: ya existe '$DEST'; no se sobrescribe. Espera un segundo o ajusta el título." >&2
  exit 1
fi

TITLE_ONE_LINE="${TITLE//$'\n'/ }"

{
  printf '# Papercut: %s\n\n' "$TITLE_ONE_LINE"
  printf -- '- **Fecha**: %s\n' "$FECHA"
  printf -- '- **Skill**: %s\n' "$SKILL"
  printf -- '- **Agente**: %s\n' "$(field_or_placeholder "$AGENT")"
  printf -- '- **Estado**: open\n\n'
  printf '## Objetivo\n\n%s\n\n' "${GOAL:-$TITLE}"
  printf '## Esperado\n\n%s\n\n' "$(field_or_placeholder "$EXPECTED")"
  printf '## Ocurrido\n\n%s\n\n' "$(field_or_placeholder "$HAPPENED")"
  printf '## Workaround\n\n%s\n\n' "$(field_or_placeholder "$WORKAROUND")"
  printf '## Fix propuesto\n\n%s\n' "$(field_or_placeholder "$FIX")"
} > "$DEST"

echo "Reporte creado: $DEST"
