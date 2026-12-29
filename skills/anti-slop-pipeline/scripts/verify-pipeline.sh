#!/usr/bin/env bash
# Ejecuta un pipeline de verificación en 4 capas (cheapest-first) desde un archivo
# de configuración `<capa> | <nombre> | <comando>`.
#
# Dentro de cada capa ejecuta TODOS los checks para dar feedback completo; si algún check
# falla, imprime las últimas líneas de salida de cada fallo, marca capas posteriores como
# [SKIP] y sale con código 1.
#
# Uso:
#   verify-pipeline.sh [--config ARCHIVO] [--max-layer N] [--only-layer N]
#                      [--sample PCT] [--seed VALOR]
#                      [--timeout SEG] [--tail N] [--log ARCHIVO.tsv] [-h]
#
# Opciones:
#   --config ARCHIVO   Ruta al archivo de configuración (defecto: ./verify-pipeline.conf).
#   --max-layer N      Ejecuta desde capa 1 hasta capa N (1-4).
#   --only-layer N     Ejecuta únicamente la capa N (1-4).
#   --sample PCT       Muestreo aleatorio auditable (1-100%) SOLO en capas >= 2.
#                      La capa 1 siempre ejecuta el 100% de sus checks.
#   --seed VALOR       Semilla para reproducir exactamente una corrida con --sample.
#                      Si se omite con --sample < 100, se genera automáticamente y se imprime.
#   --timeout SEG      Tiempo máximo en segundos por check (usa `timeout` si está disponible).
#   --tail N           Líneas finales a mostrar por cada check fallido (defecto: 20).
#   --log ARCHIVO      Agrega filas TSV: timestamp\tcapa\tcheck\tPASS|FAIL|SKIP|SAMPLE_SKIP\tsegundos\tgit_sha.
#   -h, --help         Muestra esta ayuda.
#
# Entorno:
#   SKILLS_DIR         Carpeta que contiene los skills, disponible en los comandos del archivo de
#                      configuración. Por defecto, la carpeta donde está instalado este skill.
#
# Códigos de salida:
#   0  Todos los checks seleccionados pasaron (RESULTADO: OK).
#   1  Falló uno o más checks en alguna capa.
#   2  Error de uso, archivo inexistente o configuración malformada.
set -euo pipefail

usage() {
  awk 'NR>1 { if ($0 ~ /^#/) { sub(/^# ?/, ""); print } else exit }' "$0"
}

# Sin -P: si el skill es un enlace, sus vecinos son los instalados junto al enlace.
export SKILLS_DIR="${SKILLS_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"

CONFIG="./verify-pipeline.conf"
MAX_LAYER=""
ONLY_LAYER=""
SAMPLE_PCT=""
SEED=""
TIMEOUT_SEC=""
TAIL_LINES=20
LOG_FILE=""

while (( $# )); do
  case "$1" in
    --config)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --config requiere una ruta." >&2; exit 2; }
      CONFIG="$1"
      ;;
    --config=*) CONFIG="${1#--config=}" ;;
    --max-layer)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --max-layer requiere 1..4." >&2; exit 2; }
      MAX_LAYER="$1"
      ;;
    --max-layer=*) MAX_LAYER="${1#--max-layer=}" ;;
    --only-layer)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --only-layer requiere 1..4." >&2; exit 2; }
      ONLY_LAYER="$1"
      ;;
    --only-layer=*) ONLY_LAYER="${1#--only-layer=}" ;;
    --sample)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --sample requiere un entero 1..100." >&2; exit 2; }
      SAMPLE_PCT="$1"
      ;;
    --sample=*) SAMPLE_PCT="${1#--sample=}" ;;
    --seed)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --seed requiere un valor." >&2; exit 2; }
      SEED="$1"
      ;;
    --seed=*) SEED="${1#--seed=}" ;;
    --timeout)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --timeout requiere segundos > 0." >&2; exit 2; }
      TIMEOUT_SEC="$1"
      ;;
    --timeout=*) TIMEOUT_SEC="${1#--timeout=}" ;;
    --tail)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --tail requiere un entero >= 1." >&2; exit 2; }
      TAIL_LINES="$1"
      ;;
    --tail=*) TAIL_LINES="${1#--tail=}" ;;
    --log)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --log requiere una ruta." >&2; exit 2; }
      LOG_FILE="$1"
      ;;
    --log=*) LOG_FILE="${1#--log=}" ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "Error: opción desconocida: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if [[ -n "$MAX_LAYER" && -n "$ONLY_LAYER" ]]; then
  echo "Error: --max-layer y --only-layer son mutuamente excluyentes." >&2
  exit 2
fi

if [[ -n "$MAX_LAYER" && ! "$MAX_LAYER" =~ ^[1-4]$ ]]; then
  echo "Error: --max-layer debe estar entre 1 y 4." >&2
  exit 2
fi

if [[ -n "$ONLY_LAYER" && ! "$ONLY_LAYER" =~ ^[1-4]$ ]]; then
  echo "Error: --only-layer debe estar entre 1 y 4." >&2
  exit 2
fi

if [[ -n "$SAMPLE_PCT" && ( ! "$SAMPLE_PCT" =~ ^[0-9]+$ || "$SAMPLE_PCT" -lt 1 || "$SAMPLE_PCT" -gt 100 ) ]]; then
  echo "Error: --sample debe ser un entero entre 1 y 100." >&2
  exit 2
fi

if [[ -n "$TIMEOUT_SEC" && ( ! "$TIMEOUT_SEC" =~ ^[0-9]+$ || "$TIMEOUT_SEC" -lt 1 ) ]]; then
  echo "Error: --timeout debe ser un entero >= 1." >&2
  exit 2
fi

if [[ ! "$TAIL_LINES" =~ ^[0-9]+$ || "$TAIL_LINES" -lt 1 ]]; then
  echo "Error: --tail debe ser un entero >= 1." >&2
  exit 2
fi

if [[ ! -f "$CONFIG" ]]; then
  echo "Error: no existe el archivo de configuración '$CONFIG'." >&2
  exit 2
fi

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

LAYERS=()
NAMES=()
CMDS=()
lineno=0

while IFS= read -r raw_line || [[ -n "$raw_line" ]]; do
  lineno=$((lineno + 1))
  line="$(trim "$raw_line")"
  [[ -z "$line" || "$line" == \#* ]] && continue

  if [[ "$line" != *"|"*"|"* ]]; then
    echo "Error: línea $lineno malformada en '$CONFIG' (formato esperado: <capa> | <nombre> | <comando>)." >&2
    exit 2
  fi

  layer_raw="${line%%|*}"
  rest="${line#*|}"
  name_raw="${rest%%|*}"
  cmd_raw="${rest#*|}"

  layer="$(trim "$layer_raw")"
  name="$(trim "$name_raw")"
  cmd="$(trim "$cmd_raw")"

  if [[ ! "$layer" =~ ^[1-4]$ ]]; then
    echo "Error: capa inválida '$layer' en línea $lineno de '$CONFIG' (debe ser 1..4)." >&2
    exit 2
  fi
  if [[ -z "$name" || -z "$cmd" ]]; then
    echo "Error: nombre o comando vacío en línea $lineno de '$CONFIG'." >&2
    exit 2
  fi

  LAYERS+=("$layer")
  NAMES+=("$name")
  CMDS+=("$cmd")
done < "$CONFIG"

if (( ${#LAYERS[@]} == 0 )); then
  echo "Error: '$CONFIG' no contiene ningún check." >&2
  exit 2
fi

GIT_SHA="$(git rev-parse --short HEAD 2>/dev/null || echo "nogit")"
HAS_TIMEOUT=0
command -v timeout >/dev/null 2>&1 && HAS_TIMEOUT=1

log_tsv() {
  [[ -n "$LOG_FILE" ]] || return 0
  local layer="$1" name="$2" status="$3" secs="$4"
  local ts
  ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  mkdir -p "$(dirname "$LOG_FILE")"
  printf '%s\tL%s\t%s\t%s\t%s\t%s\n' "$ts" "$layer" "$name" "$status" "$secs" "$GIT_SHA" >> "$LOG_FILE"
}

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

SELECTED_LAYERS=()
if [[ -n "$ONLY_LAYER" ]]; then
  SELECTED_LAYERS=("$ONLY_LAYER")
else
  limit="${MAX_LAYER:-4}"
  for l in 1 2 3 4; do
    (( l <= limit )) && SELECTED_LAYERS+=("$l")
  done
fi

if [[ -n "$SAMPLE_PCT" && "$SAMPLE_PCT" -lt 100 ]]; then
  if [[ -z "$SEED" ]]; then
    SEED="$(python3 -c 'import secrets; print(secrets.token_hex(4))')"
  fi
  echo "SEED: ${SEED} (muestreo ${SAMPLE_PCT}% en capas >= 2; capa 1 siempre 100%)"
elif [[ -n "$SEED" ]]; then
  echo "SEED: ${SEED}"
fi

sample_indices() {
  local layer="$1" pct="$2" seed="$3"
  shift 3
  python3 - "$layer" "$pct" "$seed" "$@" <<'PY'
import math, random, sys
layer = sys.argv[1]
pct = int(sys.argv[2])
seed = sys.argv[3]
idxs = [int(x) for x in sys.argv[4:]]
k = max(1, math.ceil(len(idxs) * pct / 100.0))
k = min(k, len(idxs))
rng = random.Random(f"{seed}:L{layer}")
picked = sorted(rng.sample(idxs, k))
for p in picked:
    print(p)
PY
}

failed_layer=0
failed_in_layer=0
total_in_layer=0
TOTAL_EXECUTED=0

for current_layer in "${SELECTED_LAYERS[@]}"; do
  layer_indices=()
  for i in "${!LAYERS[@]}"; do
    [[ "${LAYERS[$i]}" == "$current_layer" ]] && layer_indices+=("$i")
  done
  (( ${#layer_indices[@]} > 0 )) || continue

  if (( failed_layer > 0 )); then
    for idx in "${layer_indices[@]}"; do
      echo "[SKIP] L${current_layer} ${NAMES[$idx]}"
      log_tsv "$current_layer" "${NAMES[$idx]}" "SKIP" "0"
    done
    continue
  fi

  unset SAMPLED_SET
  declare -A SAMPLED_SET=()
  use_sample=0
  if [[ -n "$SAMPLE_PCT" && "$SAMPLE_PCT" -lt 100 && "$current_layer" -ge 2 ]]; then
    use_sample=1
    while IFS= read -r picked_idx; do
      [[ -n "$picked_idx" ]] && SAMPLED_SET["$picked_idx"]=1
    done < <(sample_indices "$current_layer" "$SAMPLE_PCT" "$SEED" "${layer_indices[@]}")
  fi

  layer_fails=0
  executed_in_layer=0
  fail_names=()
  fail_logs=()

  for idx in "${layer_indices[@]}"; do
    name="${NAMES[$idx]}"
    if (( use_sample )) && [[ -z "${SAMPLED_SET[$idx]+x}" ]]; then
      echo "[OMIT-SAMPLE] L${current_layer} ${name}"
      log_tsv "$current_layer" "$name" "SAMPLE_SKIP" "0"
      continue
    fi

    executed_in_layer=$((executed_in_layer + 1))
    TOTAL_EXECUTED=$((TOTAL_EXECUTED + 1))
    cmd="${CMDS[$idx]}"
    out_file="$TMP_DIR/check_${idx}.log"
    start_s=$SECONDS

    set +e
    if [[ -n "$TIMEOUT_SEC" && "$HAS_TIMEOUT" -eq 1 ]]; then
      timeout "$TIMEOUT_SEC" bash -o pipefail -c "$cmd" >"$out_file" 2>&1
      rc=$?
    else
      bash -o pipefail -c "$cmd" >"$out_file" 2>&1
      rc=$?
    fi
    set -e

    elapsed=$(( SECONDS - start_s ))

    if (( rc == 0 )); then
      echo "[PASS] L${current_layer} ${name} (${elapsed}s)"
      log_tsv "$current_layer" "$name" "PASS" "$elapsed"
    else
      if [[ -n "$TIMEOUT_SEC" && "$HAS_TIMEOUT" -eq 1 && "$rc" -eq 124 ]]; then
        echo "[FAIL] L${current_layer} ${name} (${elapsed}s, timeout ${TIMEOUT_SEC}s)"
      else
        echo "[FAIL] L${current_layer} ${name} (${elapsed}s, exit ${rc})"
      fi
      log_tsv "$current_layer" "$name" "FAIL" "$elapsed"
      layer_fails=$((layer_fails + 1))
      fail_names+=("$name")
      fail_logs+=("$out_file")
    fi
  done

  if (( layer_fails > 0 )); then
    failed_layer="$current_layer"
    failed_in_layer="$layer_fails"
    total_in_layer="$executed_in_layer"
    for k in "${!fail_names[@]}"; do
      echo "--- Últimas ${TAIL_LINES} líneas de L${current_layer} ${fail_names[$k]} ---"
      tail -n "$TAIL_LINES" "${fail_logs[$k]}" || true
    done
  fi
done

if (( TOTAL_EXECUTED == 0 )); then
  echo "RESULTADO: FALLA (0 checks ejecutados: la selección de capas/checks está vacía)" >&2
  exit 1
fi

if (( failed_layer > 0 )); then
  echo "RESULTADO: FALLA en capa ${failed_layer} (${failed_in_layer} de ${total_in_layer} checks fallaron)"
  exit 1
fi

echo "RESULTADO: OK"
exit 0
