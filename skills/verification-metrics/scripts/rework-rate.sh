#!/usr/bin/env bash
# Calcula la tasa de reverts y un proxy de retrabajo a nivel de archivo en una ventana
# de N días (por defecto 7) sobre el historial git (commits no-merge).
#
# Uso:
#   rework-rate.sh [--since FECHA] [--window DÍAS] [--ref REF] [--exclude REGEX] [-h]
#
# Opciones:
#   --since FECHA      Filtra commits desde FECHA (p. ej. 2026-11-01 o "30 days ago").
#   --window DÍAS      Ventana en días para contar retrabajo sobre el mismo archivo (defecto: 7).
#   --ref REF          Referencia git a inspeccionar (defecto: HEAD).
#   --exclude REGEX    Regex ERE/Python de rutas a excluir del proxy de retrabajo
#                      (defecto: lockfiles, CHANGELOG.md y CATALOG.md).
#   -h, --help         Muestra esta ayuda.
#
# Códigos de salida:
#   0  Cálculo completado.
#   2  Error de uso, directorio no git o parámetros inválidos.
set -euo pipefail

usage() {
  awk 'NR>1 { if ($0 ~ /^#/) { sub(/^# ?/, ""); print } else exit }' "$0"
}

SINCE=""
WINDOW="7"
REF="HEAD"
EXCLUDE='(^|/)(package-lock\.json|pnpm-lock\.yaml|yarn\.lock|Cargo\.lock|poetry\.lock|go\.sum|CHANGELOG\.md|CATALOG\.md)$'

while (( $# )); do
  case "$1" in
    --since)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --since requiere una fecha." >&2; exit 2; }
      SINCE="$1"
      ;;
    --since=*) SINCE="${1#--since=}" ;;
    --window)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --window requiere un entero >= 1." >&2; exit 2; }
      WINDOW="$1"
      ;;
    --window=*) WINDOW="${1#--window=}" ;;
    --ref)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --ref requiere una referencia git." >&2; exit 2; }
      REF="$1"
      ;;
    --ref=*) REF="${1#--ref=}" ;;
    --exclude)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --exclude requiere una expresión regular." >&2; exit 2; }
      EXCLUDE="$1"
      ;;
    --exclude=*) EXCLUDE="${1#--exclude=}" ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "Error: opción desconocida: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if [[ ! "$WINDOW" =~ ^[0-9]+$ || "$WINDOW" -lt 1 ]]; then
  echo "Error: --window debe ser un entero >= 1 (recibido: '$WINDOW')." >&2
  exit 2
fi

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Error: el directorio actual no es un repositorio git." >&2
  exit 2
fi

if ! git rev-parse --verify --quiet "${REF}^{commit}" >/dev/null; then
  echo "Error: la referencia '$REF' no existe en este repositorio." >&2
  exit 2
fi

python3 - "$SINCE" "$WINDOW" "$REF" "$EXCLUDE" <<'PY'
import re
import subprocess
import sys
from collections import Counter

since, window_s, ref, exclude_pat = sys.argv[1:5]
window_secs = int(window_s) * 86400

try:
    exclude_re = re.compile(exclude_pat) if exclude_pat else None
except re.error as exc:
    print(f"Error: regex inválida en --exclude: {exc}", file=sys.stderr)
    sys.exit(2)

cmd = [
    "git", "-c", "core.quotePath=false", "log", "--no-merges", "--reverse",
    "--format=__COMMIT__%x1f%H%x1f%ct%x1f%s%x1f%b__ENDMETA__",
    "--name-only",
]
if since:
    cmd.append(f"--since={since}")
cmd.append(ref)

proc = subprocess.run(cmd, capture_output=True, text=True)
if proc.returncode != 0:
    print(f"Error ejecutando git log: {proc.stderr.strip()}", file=sys.stderr)
    sys.exit(2)

commits = []
raw = proc.stdout
for chunk in raw.split("__COMMIT__\x1f"):
    if not chunk.strip():
        continue
    if "__ENDMETA__" not in chunk:
        continue
    meta, files_block = chunk.split("__ENDMETA__", 1)
    parts = meta.split("\x1f", 3)
    if len(parts) < 4:
        continue
    sha, ts_s, subject, body = parts
    ts = int(ts_s)
    files = []
    for line in files_block.splitlines():
        f = line.strip()
        if not f:
            continue
        if exclude_re and exclude_re.search(f):
            continue
        files.append(f)
    is_revert = subject.startswith("Revert ") or ("This reverts commit" in body)
    commits.append({"sha": sha, "ts": ts, "subject": subject, "is_revert": is_revert, "files": sorted(set(files))})

total_commits = len(commits)
revert_commits = sum(1 for c in commits if c["is_revert"])
revert_rate = (revert_commits / total_commits * 100.0) if total_commits > 0 else 0.0

# Proxy de retrabajo: proporción de pares (commit, archivo) cuyo archivo vuelve a tocarse
# en un commit posterior dentro de window_secs.
file_history: dict[str, list[int]] = {}
for idx, c in enumerate(commits):
    for f in c["files"]:
        file_history.setdefault(f, []).append(idx)

total_pairs = 0
reworked_pairs = 0
reworked_by_file: Counter[str] = Counter()

for f, idxs in file_history.items():
    for pos, cur_idx in enumerate(idxs):
        total_pairs += 1
        cur_ts = commits[cur_idx]["ts"]
        if pos + 1 < len(idxs):
            next_ts = commits[idxs[pos + 1]]["ts"]
            if 0 <= (next_ts - cur_ts) <= window_secs:
                reworked_pairs += 1
                reworked_by_file[f] += 1

rework_rate = (reworked_pairs / total_pairs * 100.0) if total_pairs > 0 else 0.0

print("# Métrica de reverts y retrabajo")
print()
print(f"- **Referencia**: `{ref}`" + (f" (desde `{since}`)" if since else ""))
print(f"- **Ventana de retrabajo**: {window_s} día(s)")
print(f"- **Commits no-merge analizados**: {total_commits}")
print(f"- **Reverts**: {revert_commits}/{total_commits} ({revert_rate:.1f}%)")
print(f"- **Proxy de retrabajo por archivo**: {reworked_pairs}/{total_pairs} pares ({rework_rate:.1f}%)")
print()
print("Nota: el retrabajo por archivo es un proxy a nivel de archivo (no mide líneas exactas reescritas).")

if reworked_by_file:
    print()
    print("## Archivos con mayor retrabajo en la ventana")
    for f, cnt in reworked_by_file.most_common(10):
        print(f"- `{f}`: {cnt} re-toque(s)")
PY
