#!/usr/bin/env bash
# Calcula la tasa de captura automática vs. humana y la deuda de trinquete
# a partir de un ledger CSV de escapes (ver references/escape-ledger.md).
#
# Uso:
#   catch-rate.sh <ledger.csv> [--since YYYY-MM-DD] [--min-rate N] [-h]
#
# Opciones:
#   --since YYYY-MM-DD   Incluye únicamente filas con fecha >= YYYY-MM-DD.
#   --min-rate N         Tasa mínima de captura automática (0-100). Sale con 1 si es menor.
#   -h, --help           Muestra esta ayuda.
#
# Códigos de salida:
#   0  Cálculo completado y tasa >= --min-rate (si se indicó).
#   1  La tasa de captura automática quedó por debajo de --min-rate.
#   2  Error de uso, archivo inexistente o CSV/encabezado inválido.
set -euo pipefail

usage() {
  awk 'NR>1 { if ($0 ~ /^#/) { sub(/^# ?/, ""); print } else exit }' "$0"
}

LEDGER=""
SINCE=""
MIN_RATE=""

while (( $# )); do
  case "$1" in
    --since)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --since requiere YYYY-MM-DD." >&2; exit 2; }
      SINCE="$1"
      ;;
    --since=*) SINCE="${1#--since=}" ;;
    --min-rate)
      shift
      [[ $# -gt 0 ]] || { echo "Error: --min-rate requiere un número 0-100." >&2; exit 2; }
      MIN_RATE="$1"
      ;;
    --min-rate=*) MIN_RATE="${1#--min-rate=}" ;;
    -h|--help) usage; exit 0 ;;
    -*)
      echo "Error: opción desconocida: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      if [[ -z "$LEDGER" ]]; then
        LEDGER="$1"
      else
        echo "Error: argumento inesperado: $1" >&2
        exit 2
      fi
      ;;
  esac
  shift
done

if [[ -z "$LEDGER" ]]; then
  echo "Error: debes indicar la ruta al archivo CSV del ledger." >&2
  usage >&2
  exit 2
fi

python3 - "$LEDGER" "$SINCE" "$MIN_RATE" <<'PY'
import csv
import datetime as dt
import sys
from collections import Counter
from pathlib import Path

ledger_path = Path(sys.argv[1])
since_raw = sys.argv[2]
min_rate_raw = sys.argv[3]

EXPECTED_HEADER = ["fecha", "id", "detectado_por", "capa", "descripcion", "regla_agregada"]
VALID_DETECTORS = {"pipeline", "humano"}
VALID_RULES = {"si", "no", "n/a"}

since_date = None
if since_raw:
    try:
        since_date = dt.date.fromisoformat(since_raw)
    except ValueError:
        print(f"Error: --since inválido ('{since_raw}'); usa YYYY-MM-DD.", file=sys.stderr)
        sys.exit(2)

min_rate = None
if min_rate_raw:
    try:
        min_rate = float(min_rate_raw)
        if not (0.0 <= min_rate <= 100.0):
            raise ValueError
    except ValueError:
        print(f"Error: --min-rate inválido ('{min_rate_raw}'); usa un número entre 0 y 100.", file=sys.stderr)
        sys.exit(2)

if not ledger_path.is_file():
    print(f"Error: no existe el archivo '{ledger_path}'.", file=sys.stderr)
    sys.exit(2)

with ledger_path.open("r", encoding="utf-8", newline="") as fh:
    reader = csv.reader(fh)
    try:
        header = [c.strip() for c in next(reader)]
    except StopIteration:
        print(f"Error: el archivo '{ledger_path}' está vacío.", file=sys.stderr)
        sys.exit(2)

    if header != EXPECTED_HEADER:
        print(
            f"Error: encabezado inválido en '{ledger_path}'. Esperado: {','.join(EXPECTED_HEADER)}",
            file=sys.stderr,
        )
        sys.exit(2)

    total = 0
    by_detector: Counter[str] = Counter()
    by_layer: Counter[str] = Counter()
    debt: list[tuple[str, str, str]] = []

    for lineno, row in enumerate(reader, start=2):
        if not row or all(not c.strip() for c in row):
            continue
        if len(row) != len(EXPECTED_HEADER):
            print(f"Error: fila {lineno} malformada (esperadas 6 columnas).", file=sys.stderr)
            sys.exit(2)
        fecha_s, eid, detector, capa, desc, regla = [c.strip() for c in row]
        try:
            row_date = dt.date.fromisoformat(fecha_s)
        except ValueError:
            print(f"Error: fecha inválida en fila {lineno}: '{fecha_s}'.", file=sys.stderr)
            sys.exit(2)
        if detector not in VALID_DETECTORS:
            print(f"Error: detectado_por inválido en fila {lineno}: '{detector}'.", file=sys.stderr)
            sys.exit(2)
        if regla not in VALID_RULES:
            print(f"Error: regla_agregada inválida en fila {lineno}: '{regla}'.", file=sys.stderr)
            sys.exit(2)
        if since_date and row_date < since_date:
            continue

        total += 1
        by_detector[detector] += 1
        by_layer[capa or "sin-capa"] += 1
        if detector == "humano" and regla == "no":
            debt.append((fecha_s, eid, desc))

auto = by_detector["pipeline"]
human = by_detector["humano"]
rate = (auto / total * 100.0) if total > 0 else 0.0

print("# Tasa de captura automática vs. humana")
print()
if since_date:
    print(f"- **Desde**: {since_date.isoformat()}")
print(f"- **Eventos evaluados**: {total} (pipeline: {auto} | humano: {human})")
if total > 0:
    print(f"- **Tasa de captura automática**: {rate:.1f}%")
else:
    print("- **Tasa de captura automática**: N/A (0 eventos en el rango)")

if by_layer:
    print()
    print("## Capturas por capa")
    for capa in sorted(by_layer.keys()):
        print(f"- {capa}: {by_layer[capa]}")

print()
print(f"## Deuda de trinquete ({len(debt)} pendiente(s))")
if debt:
    for fecha_s, eid, desc in debt:
        print(f"- [{eid}] ({fecha_s}) {desc}")
else:
    print("- Sin deuda pendiente: todas las capturas humanas tienen regla agregada.")

if min_rate is not None and (total == 0 or rate < min_rate):
    print(
        f"UMBRAL NO CUMPLIDO: tasa automática {rate:.1f}% < mínimo {min_rate:.1f}%.",
        file=sys.stderr,
    )
    sys.exit(1)
PY
