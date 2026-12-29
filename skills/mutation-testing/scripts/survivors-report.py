#!/usr/bin/env python3
"""Genera un reporte Markdown accionable de mutantes sobrevivientes desde JSON.

Lee el formato estándar `mutation-testing-elements` (usado por StrykerJS, Stryker.NET,
Stryker4s y adaptadores compatibles) y muestra el mutation score, el conteo por estado,
la tabla de mutantes Survived / NoCoverage y un bloque listo para pasar a un agente.

Uso:
  survivors-report.py <ruta-reporte.json> [--min-score N] [--only REGEX] [--max N]

Códigos de salida:
  0  Reporte generado y score >= --min-score (si se especificó).
  1  El mutation score está por debajo de --min-score, no hay mutantes evaluables
     o quedan mutantes Pending (corrida sin terminar) y se pidió --min-score.
  2  Error de argumentos, archivo inexistente, ilegible, sin codificación UTF-8 o JSON inválido.

Los mutantes Pending cuentan en el score como no detectados: un reporte a medias no llega a 100 %.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter
from pathlib import Path

REPORTABLE_STATUSES = {"Survived", "NoCoverage"}
DETECTED_STATUSES = {"Killed", "Timeout"}


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    ap = argparse.ArgumentParser(
        description="Resume mutantes sobrevivientes desde un reporte mutation-testing-elements JSON."
    )
    ap.add_argument("report", help="Ruta al archivo JSON de mutación (p. ej. reports/mutation/mutation.json).")
    ap.add_argument(
        "--min-score",
        type=float,
        default=None,
        help="Umbral mínimo de mutation score (0-100). Sale con 1 si el score es menor.",
    )
    ap.add_argument(
        "--only",
        default=None,
        help="Expresión regular para filtrar rutas de archivos incluidas en el análisis.",
    )
    ap.add_argument(
        "--max",
        type=int,
        default=50,
        dest="max_rows",
        help="Máximo de filas a mostrar en la tabla de sobrevivientes (por defecto: 50).",
    )
    return ap.parse_args(argv)


def sanitize_cell(value: str) -> str:
    compact = " ".join(value.splitlines()).strip()
    if len(compact) > 60:
        compact = compact[:57] + "..."
    return compact.replace("|", "\\|").replace("`", "'")


def load_report(path: Path) -> dict:
    if not path.is_file():
        print(f"Error: no existe el archivo de reporte: {path}", file=sys.stderr)
        sys.exit(2)
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError, RecursionError) as exc:
        print(f"Error: JSON inválido en {path}: {exc}", file=sys.stderr)
        sys.exit(2)
    if not isinstance(data, dict) or not isinstance(data.get("files"), dict):
        print(
            f"Error: {path} no cumple el esquema mutation-testing-elements (falta objeto 'files').",
            file=sys.stderr,
        )
        sys.exit(2)
    return data


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    if args.min_score is not None and not (0.0 <= args.min_score <= 100.0):
        print("Error: --min-score debe estar entre 0 y 100.", file=sys.stderr)
        return 2
    if args.max_rows < 1:
        print("Error: --max debe ser >= 1.", file=sys.stderr)
        return 2

    only_re = None
    if args.only is not None:
        try:
            only_re = re.compile(args.only)
        except re.error as exc:
            print(f"Error: regex inválida en --only: {exc}", file=sys.stderr)
            return 2

    data = load_report(Path(args.report))
    counts: Counter[str] = Counter()
    survivors: list[tuple[str, int, str, str, str]] = []

    for filepath in sorted(data["files"].keys()):
        if only_re and not only_re.search(filepath):
            continue
        file_entry = data["files"][filepath]
        if not isinstance(file_entry, dict) or not isinstance(file_entry.get("mutants"), list):
            print(f"Error: entrada inválida para archivo '{filepath}' (falta lista 'mutants').", file=sys.stderr)
            return 2
        for m in file_entry["mutants"]:
            if not isinstance(m, dict) or "status" not in m:
                print(f"Error: mutante malformado en '{filepath}'.", file=sys.stderr)
                return 2
            status = str(m["status"])
            counts[status] += 1
            if status in REPORTABLE_STATUSES:
                loc = m.get("location")
                start = loc.get("start") if isinstance(loc, dict) else {}
                raw_line = start.get("line") if isinstance(start, dict) else None
                line = raw_line if isinstance(raw_line, int) and not isinstance(raw_line, bool) else 0
                mutator = str(m.get("mutatorName", "Desconocido"))
                replacement = str(m.get("replacement", ""))
                survivors.append((filepath, line, mutator, replacement, status))

    detected = sum(counts[s] for s in DETECTED_STATUSES)
    undetected = sum(counts[s] for s in REPORTABLE_STATUSES)
    pending = counts["Pending"]
    evaluable = detected + undetected + pending
    score = (detected / evaluable * 100.0) if evaluable > 0 else None

    print("# Reporte de mutantes sobrevivientes")
    print()
    if score is not None:
        # Sin este tope, 9999/10000 se redondearía a 100.0%.
        shown_score = score if detected == evaluable else min(score, 99.9)
        print(f"- **Mutation Score**: {shown_score:.1f}% ({detected}/{evaluable} detectados)")
    else:
        print("- **Mutation Score**: N/A (0/0 detectados)")
    status_parts = [f"{k}: {counts[k]}" for k in sorted(counts.keys())]
    print(f"- **Conteo por estado**: {', '.join(status_parts) if status_parts else 'sin mutantes'}")
    if pending:
        print(f"- **Reporte incompleto**: {pending} mutante(s) `Pending` sin evaluar; cuentan como no detectados.")
    if args.only:
        print(f"- **Filtro `--only`**: `{args.only}`")
    print()

    survivors.sort(key=lambda r: (r[0], r[1], r[2]))
    shown = survivors[: args.max_rows]

    if shown:
        print("## Mutantes sobrevivientes y sin cobertura")
        print()
        print("| Archivo:Línea | Mutador | Reemplazo | Estado |")
        print("|---|---|---|---|")
        for filepath, line, mutator, replacement, status in shown:
            rep_cell = f"`{sanitize_cell(replacement)}`" if replacement else "-"
            print(f"| `{filepath}:{line}` | {sanitize_cell(mutator)} | {rep_cell} | {status} |")
        if len(survivors) > len(shown):
            print()
            print(f"_Mostrando {len(shown)} de {len(survivors)} mutantes (ajusta con `--max`)._")
        print()
        print("## Instrucciones para el agente")
        print()
        print("1. Escribe o fortalece tests que maten cada mutante listado arriba validando el contrato esperado.")
        print("2. No modifiques código de producción salvo que descubras un defecto real de negocio.")
        print("3. Si algún mutante es estrictamente equivalente, documéntalo y márcalo como ignorado explícitamente.")
        print("4. Vuelve a ejecutar el mutation testing incremental y confirma que el score supere el umbral.")
    else:
        print("No hay mutantes `Survived` ni `NoCoverage` en el alcance evaluado.")

    if args.min_score is not None:
        if score is None:
            print(
                f"\nUMBRAL NO CUMPLIDO: 0 mutantes evaluables (mínimo requerido {args.min_score:.1f}%).",
                file=sys.stderr,
            )
            return 1
        if pending:
            print(
                f"\nUMBRAL NO CUMPLIDO: {pending} mutante(s) Pending; termina la corrida antes de evaluar el umbral.",
                file=sys.stderr,
            )
            return 1
        if score < args.min_score:
            print(
                f"\nUMBRAL NO CUMPLIDO: score {score:.1f}% < mínimo {args.min_score:.1f}%.",
                file=sys.stderr,
            )
            return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
