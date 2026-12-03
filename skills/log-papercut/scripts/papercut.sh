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
#   --expected TEXTO     Comportamiento esperado según la ayuda o documentación.
#   --happened TEXTO     Comportamiento observado (comando y salida relevante).
#   --workaround TEXTO   Alternativa aplicada para seguir trabajando.
#   --fix TEXTO          Fix propuesto para el dueño del skill o herramienta.
#   --agent NOMBRE       Agente o persona que registra el papercut.
#   --dir DIR            Raíz donde crear papercuts/ (por defecto, la raíz del repo).
#   PAPERCUTS_ROOT       Variable de entorno: raíz alternativa; --dir tiene precedencia.
#   -h, --help           Muestra esta ayuda.
#
# Destino:
#   <raíz>/papercuts/<skill>/YYYY-MM-DD-HHMMSS-<slug>.md
#
# Códigos de salida:
#   0  Reporte creado.
#   1  Ya existe un archivo con ese nombre (nunca se sobrescribe).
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
# colapsa guiones repetidos y recorta los de los extremos.
slugify() {
  local s
  s="$(printf '%s' "$1" \
    | sed -e 's/[ÁÀÂÄÃÅáàâäãå]/a/g' \
          -e 's/[ÉÈÊËéèêë]/e/g' \
          -e 's/[ÍÌÎÏíìîï]/i/g' \
          -e 's/[ÓÒÔÖÕóòôöõ]/o/g' \
          -e 's/[ÚÙÛÜúùûü]/u/g' \
          -e 's/[Ññ]/n/g' \
          -e 's/[Çç]/c/g' \
    | LC_ALL=C tr 'A-Z' 'a-z' \
    | LC_ALL=C tr -c 'a-z0-9' '-' \
    | LC_ALL=C tr -s '-' \
    | sed -e 's/^-//' -e 's/-$//')"
  s="${s:0:60}"
  s="${s%-}"
  printf '%s' "$s"
}

SKILL=""
TITLE=""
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

SLUG="$(slugify "$TITLE")"
[[ -n "$SLUG" ]] || die "--title no produce un slug ASCII utilizable; agrega texto o números."

STAMP="$(date '+%Y-%m-%d-%H%M%S')"
FECHA="$(date '+%Y-%m-%d %H:%M:%S')"
OUT_DIR="$ROOT_DIR/papercuts/$SKILL"
DEST="$OUT_DIR/$STAMP-$SLUG.md"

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
  printf '## Objetivo\n\n%s\n\n' "$TITLE"
  printf '## Esperado\n\n%s\n\n' "$(field_or_placeholder "$EXPECTED")"
  printf '## Ocurrido\n\n%s\n\n' "$(field_or_placeholder "$HAPPENED")"
  printf '## Workaround\n\n%s\n\n' "$(field_or_placeholder "$WORKAROUND")"
  printf '## Fix propuesto\n\n%s\n' "$(field_or_placeholder "$FIX")"
} > "$DEST"

echo "Reporte creado: $DEST"
