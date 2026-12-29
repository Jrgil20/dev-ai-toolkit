#!/usr/bin/env bash
# Bloquea y verifica archivos de oráculo (contratos y tests de aceptación) mediante SHA-256
# para impedir que un agente implementador modifique el criterio de evaluación.
#
# Uso:
#   oracle-lock.sh lock   [--file MANIFIESTO] <ruta...>
#   oracle-lock.sh verify [--file MANIFIESTO]
#   oracle-lock.sh list   [--file MANIFIESTO]
#   oracle-lock.sh -h | --help
#
# Opciones:
#   --file MANIFIESTO   Archivo de manifiesto (por defecto: .oracle-lock).
#
# Códigos de salida:
#   0  Operación completada y oráculo intacto.
#   1  verify detectó diferencias (MODIFICADO, FALTA o NUEVO en directorio bloqueado).
#   2  Error de uso, ruta inexistente o manifiesto ausente/inválido.
set -euo pipefail

usage() {
  awk 'NR>1 { if ($0 ~ /^#/) { sub(/^# ?/, ""); print } else exit }' "$0"
}

sha256_file() {
  local f="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$f" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$f" | awk '{print $1}'
  else
    echo "Error: se requiere sha256sum o shasum." >&2
    exit 2
  fi
}

normalize_rel() {
  local p="$1"
  # Quita ./ inicial repetido y / final
  while [[ "$p" == ./* ]]; do p="${p#./}"; done
  while [[ "$p" != "/" && "$p" == */ ]]; do p="${p%/}"; done
  if [[ "$p" == /* ]]; then
    local cwd_prefix="$PWD/"
    if [[ "$p" == "$cwd_prefix"* ]]; then
      p="${p#"$cwd_prefix"}"
    else
      echo "Error: la ruta '$1' está fuera del directorio actual ($PWD)." >&2
      return 2
    fi
  fi
  if [[ "$p" == ".." || "$p" == ../* || "$p" == */../* || "$p" == */.. ]]; then
    echo "Error: no se permiten rutas relativas fuera del directorio actual: '$1'." >&2
    return 2
  fi
  printf '%s' "$p"
}

if (( $# == 0 )); then
  usage >&2
  exit 2
fi

CMD="$1"
shift

case "$CMD" in
  -h|--help) usage; exit 0 ;;
  lock|verify|list) ;;
  *)
    echo "Error: subcomando desconocido: $CMD (usa lock|verify|list)." >&2
    usage >&2
    exit 2
    ;;
esac

LOCK_FILE=".oracle-lock"
ARGS=()

while (( $# )); do
  case "$1" in
    --file)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --file requiere una ruta." >&2; exit 2; }
      LOCK_FILE="$1"
      ;;
    --file=*) LOCK_FILE="${1#--file=}" ;;
    -h|--help) usage; exit 0 ;;
    --) shift; while (( $# )); do ARGS+=("$1"); shift; done; break ;;
    -*)
      echo "Error: opción desconocida: $1" >&2
      exit 2
      ;;
    *) ARGS+=("$1") ;;
  esac
  shift
done

LOCK_FILE_NORM="$(normalize_rel "$LOCK_FILE" 2>/dev/null || printf '%s' "$LOCK_FILE")"

case "$CMD" in
  lock)
    if (( ${#ARGS[@]} == 0 )); then
      echo "Error: 'lock' requiere al menos un archivo o directorio." >&2
      exit 2
    fi
    TMP_DIRS="$(mktemp)"
    TMP_FILES="$(mktemp)"
    TMP_OUT="$(mktemp)"
    trap 'rm -f "$TMP_DIRS" "$TMP_FILES" "$TMP_OUT"' EXIT

    for raw in "${ARGS[@]}"; do
      if [[ ! -e "$raw" ]]; then
        echo "Error: no existe la ruta '$raw'." >&2
        exit 2
      fi
      norm="$(normalize_rel "$raw")"
      if [[ -L "$norm" ]]; then
        echo "Error: no se permiten symlinks en el oráculo bloqueado: '$raw'." >&2
        exit 2
      elif [[ -d "$norm" ]]; then
        printf '%s\n' "$norm" >> "$TMP_DIRS"
        while IFS= read -r -d '' f; do
          if [[ -L "$f" ]]; then
            echo "Error: no se permiten symlinks en el oráculo bloqueado: '$f'." >&2
            exit 2
          fi
          fnorm="$(normalize_rel "$f")"
          [[ "$fnorm" == "$LOCK_FILE_NORM" ]] && continue
          printf '%s\n' "$fnorm" >> "$TMP_FILES"
        done < <(find "$norm" \( -type f -o -type l \) -print0)
      elif [[ -f "$norm" ]]; then
        [[ "$norm" == "$LOCK_FILE_NORM" ]] && continue
        printf '%s\n' "$norm" >> "$TMP_FILES"
      else
        echo "Error: '$raw' no es un archivo regular ni un directorio." >&2
        exit 2
      fi
    done

    {
      echo "# oracle-lock v1"
      if [[ -s "$TMP_DIRS" ]]; then
        while IFS= read -r d; do
          [[ -n "$d" ]] && printf '# dir: %s\n' "$d"
        done < <(LC_ALL=C sort -u "$TMP_DIRS")
      fi
      if [[ -s "$TMP_FILES" ]]; then
        while IFS= read -r f; do
          [[ -n "$f" ]] || continue
          h="$(sha256_file "$f")"
          printf '%s  %s\n' "$h" "$f"
        done < <(LC_ALL=C sort -u "$TMP_FILES")
      fi
    } > "$TMP_OUT"

    mkdir -p "$(dirname "$LOCK_FILE")"
    chmod 644 "$TMP_OUT"
    mv "$TMP_OUT" "$LOCK_FILE"
    locked_count="$(grep -cv '^#' "$LOCK_FILE" || true)"
    echo "Bloqueados $locked_count archivo(s) de oráculo en '$LOCK_FILE'."
    ;;

  list)
    if [[ ! -f "$LOCK_FILE" ]]; then
      echo "Error: no existe el manifiesto '$LOCK_FILE'." >&2
      exit 2
    fi
    cat "$LOCK_FILE"
    ;;

  verify)
    if [[ ! -f "$LOCK_FILE" ]]; then
      echo "Error: no existe el manifiesto '$LOCK_FILE'." >&2
      exit 2
    fi
    declare -A EXPECTED=()
    LOCKED_DIRS=()
    EXPECTED_ORDER=()
    lineno=0

    while IFS= read -r line || [[ -n "$line" ]]; do
      lineno=$((lineno + 1))
      [[ -z "$line" ]] && continue
      if (( lineno == 1 )) && [[ "$line" != "# oracle-lock v1" ]]; then
        echo "Error: manifiesto inválido: falta la cabecera '# oracle-lock v1' en '$LOCK_FILE'." >&2
        exit 2
      fi
      if [[ "$line" == "# dir: "* ]]; then
        LOCKED_DIRS+=("${line#\# dir: }")
        continue
      fi
      [[ "$line" == \#* ]] && continue
      if [[ "$line" != *"  "* ]]; then
        echo "Error: línea inválida ($lineno) en '$LOCK_FILE'." >&2
        exit 2
      fi
      h="${line%%  *}"
      p="${line#*  }"
      if [[ ! "$h" =~ ^[0-9a-fA-F]{64}$ || -z "$p" ]]; then
        echo "Error: hash o ruta inválida en línea $lineno de '$LOCK_FILE'." >&2
        exit 2
      fi
      EXPECTED["$p"]="$h"
      EXPECTED_ORDER+=("$p")
    done < "$LOCK_FILE"

    if (( ${#EXPECTED_ORDER[@]} == 0 )); then
      echo "Error: manifiesto vacío: '$LOCK_FILE' no tiene archivos bloqueados." >&2
      exit 2
    fi

    issues=0
    for p in "${EXPECTED_ORDER[@]}"; do
      if [[ -L "$p" ]]; then
        echo "MODIFICADO (symlink no permitido): $p"
        issues=$((issues + 1))
      elif [[ ! -f "$p" ]]; then
        echo "FALTA: $p"
        issues=$((issues + 1))
      else
        actual="$(sha256_file "$p")"
        if [[ "$actual" != "${EXPECTED[$p]}" ]]; then
          echo "MODIFICADO: $p"
          issues=$((issues + 1))
        fi
      fi
    done

    TMP_FOUND="$(mktemp)"
    trap 'rm -f "$TMP_FOUND"' EXIT
    for d in "${LOCKED_DIRS[@]}"; do
      [[ -d "$d" ]] || continue
      : > "$TMP_FOUND"
      while IFS= read -r -d '' f; do
        fnorm="$(normalize_rel "$f")"
        [[ "$fnorm" == "$LOCK_FILE_NORM" ]] && continue
        if [[ -L "$f" ]]; then
          fnorm="SYMLINK:$fnorm"
        fi
        printf '%s\n' "$fnorm" >> "$TMP_FOUND"
      done < <(find "$d" \( -type f -o -type l \) -print0)
      while IFS= read -r fnorm; do
        [[ -n "$fnorm" ]] || continue
        if [[ "$fnorm" == SYMLINK:* ]]; then
          echo "SYMLINK no permitido: ${fnorm#SYMLINK:}"
          issues=$((issues + 1))
          continue
        fi
        if [[ -z "${EXPECTED[$fnorm]+x}" ]]; then
          echo "NUEVO: $fnorm"
          issues=$((issues + 1))
        fi
      done < <(LC_ALL=C sort -u "$TMP_FOUND")
    done

    if (( issues > 0 )); then
      echo "FALLA: se detectaron $issues alteración(es) en el oráculo bloqueado ('$LOCK_FILE')."
      exit 1
    fi
    echo "OK: ${#EXPECTED_ORDER[@]} archivo(s) de oráculo intactos ('$LOCK_FILE')."
    ;;
esac
