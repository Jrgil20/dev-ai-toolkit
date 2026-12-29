#!/usr/bin/env python3
"""Falla si el mutation score de la última corrida de mutmut no llega al mínimo.

Uso: mutmut-gate.py [--stats mutants/mutmut-cicd-stats.json] [--min-score 80]

Lee el JSON que escribe `mutmut export-cicd-stats` (disponible en mutmut 3.6 y posteriores).
Score = (killed + timeout) / (total - skipped). Todo lo demás cuenta como no detectado,
incluidos los mutantes sin tests, sospechosos, con error o sin revisar.

Las categorías no pueden sumar más que total. Sí pueden sumar menos: total incluye los
mutantes sin revisar y los rechazados por tipos, que mutmut no exporta. suspicious,
segfault y pytest_error son opcionales (hay versiones que no los exportan): ausente = 0.

Códigos de salida: 0 score suficiente; 1 score bajo; 2 no se puede evaluar
(falta el archivo, es inválido o incoherente, la corrida se interrumpió o hay 0 mutantes).
"""
import argparse
import json
import sys


def unusable(why):
    print(f"mutmut-gate: no se puede evaluar: {why}", file=sys.stderr)
    sys.exit(2)


def percentage(text):
    value = float(text)
    if not 0 < value <= 100:
        raise argparse.ArgumentTypeError(f"debe ser mayor que 0 y como máximo 100: {text}")
    return value


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--stats", default="mutants/mutmut-cicd-stats.json")
    ap.add_argument("--min-score", type=percentage, default=80.0)
    a = ap.parse_args()
    try:
        with open(a.stats, encoding="utf-8") as f:
            data = json.load(f)
    except OSError as e:
        unusable(f"{e}. Ejecuta antes `mutmut run` y `mutmut export-cicd-stats`.")
    except ValueError as e:
        unusable(f"{a.stats} no es JSON válido ({e}).")

    keys = ("killed", "timeout", "survived", "no_tests", "skipped", "total", "check_was_interrupted_by_user")
    optional = ("suspicious", "segfault", "pytest_error")
    if isinstance(data, dict):
        data = {**dict.fromkeys(optional, 0), **data}
    if not isinstance(data, dict) or any(type(data.get(k)) is not int or data[k] < 0 for k in keys + optional):
        unusable(f"{a.stats} no tiene el formato de `mutmut export-cicd-stats`.")
    if data["check_was_interrupted_by_user"]:
        unusable("la corrida se interrumpió.")
    counted = sum(data[k] for k in ("killed", "timeout", "survived", "no_tests", "skipped") + optional)
    if counted > data["total"]:
        unusable(f"{a.stats} es incoherente: las categorías suman {counted} y el total es {data['total']}.")
    detected = data["killed"] + data["timeout"]
    evaluated = data["total"] - data["skipped"]
    if evaluated <= 0:
        unusable("0 mutantes evaluados.")

    score = 100 * detected / evaluated
    print(f"Mutation score: {score:.2f}% ({detected}/{evaluated}); mínimo {a.min_score:g}%. "
          f"Sobrevivientes: {data['survived']}; sin tests: {data['no_tests']}.")
    if score < a.min_score:
        print("mutmut-gate: score insuficiente; revisa `mutmut results`.", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
