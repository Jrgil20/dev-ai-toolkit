#!/usr/bin/env python3
"""Linter determinista de diseño de skills propios de dev-ai-toolkit.

Revisa solo `skills/` y `standalone/` (nunca `vendor/` ni `external/`) con
cuatro reglas de diseño tomadas del artículo de Uber sobre skills a escala:

  R1  disparadores   la `description` trae frases explícitas de activación
  R2  recuperación   el cuerpo tiene un heading de errores/recuperación
  R3  límites        el cuerpo declara cuándo NO usar el skill
  R4  MCP embebido   hay un `.mcp.json` dentro del skill (ERROR)

Uso:
  python3 scripts/skill_lint.py [--root DIR] [--skill NAME] [--strict] [--json]

Códigos de salida:
  0  sin ERROR (con --strict: sin ERROR y sin WARN)
  1  hay ERROR (con --strict: también si hay WARN)
  2  uso inválido, root inexistente o --skill sin coincidencias

Requiere solo Python 3.9+ y su biblioteca estándar; no importa `toolkit.py`.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import unicodedata
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCAN_DIRS = ("skills", "standalone")

# R1: frases que delatan un disparador explícito en la description.
TRIGGER_RE = re.compile(
    r"trigger:|usar cuando|use when|\bactiv|cuando el usuario|\bpide|\bdelega"
)
TRIGGER_HINT = "Trigger:, Usar cuando, Use when, Activar, cuando el usuario, pide, delegar"

# R2: un heading (no una mención suelta) de recuperación de errores.
RECOVERY_RE = re.compile(r"error|fallo|falla|recuperaci|troubleshoot|recovery|failure")
RECOVERY_HINT = "error, fallo, recuperación, troubleshooting, «si algo falla»"

# R3: declaración explícita de límites o exclusión.
LIMIT_RE = re.compile(r"no usar|no activar|excluir|fuera de alcance|when not|incompatible|no aplica")
LIMIT_HINT = "No usar, No activar, Excluir, Fuera de alcance, When not, Incompatible, No aplica"

HEADING_RE = re.compile(r"^(#{1,6})\s+(.*\S)\s*$")
FENCE_PREFIXES = ("```", "~~~")

RULES = (
    ("R1", "disparadores"),
    ("R2", "recuperación de errores"),
    ("R3", "límites"),
    ("R4", "MCP embebido"),
)


@dataclass
class Finding:
    rule: str
    title: str
    status: str  # pass | warn | error
    message: str = ""


@dataclass
class SkillResult:
    name: str
    path: str
    findings: list[Finding] = field(default_factory=list)

    @property
    def status(self) -> str:
        statuses = {f.status for f in self.findings}
        if "error" in statuses:
            return "error"
        if "warn" in statuses:
            return "warn"
        return "pass"


# --------------------------------------------------------------------------- utilidades
def normalize(text: str) -> str:
    """Minúsculas sin acentos, para comparar frases en español e inglés."""
    decomposed = unicodedata.normalize("NFD", text.lower())
    return "".join(ch for ch in decomposed if not unicodedata.combining(ch))


def unquote(value: str) -> str:
    value = value.strip()
    if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
        return value[1:-1]
    return value


def split_frontmatter(text: str) -> tuple[dict, str]:
    """Parsea el bloque `---` sin PyYAML: claves simples y bloques `|`/`>`.

    Devuelve ({}, texto completo) si no hay frontmatter reconocible, para que
    las reglas de cuerpo sigan evaluándose sobre lo que haya.
    """
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        return {}, text
    end = None
    for index in range(1, len(lines)):
        if lines[index].strip() == "---":
            end = index
            break
    if end is None:
        return {}, text

    data: dict[str, str] = {}
    index = 1
    while index < end:
        line = lines[index]
        match = re.match(r"^([A-Za-z0-9_-]+):\s*(.*)$", line)
        if not match:
            index += 1
            continue
        key, raw = match.group(1), match.group(2).strip()
        block: list[str] = []
        cursor = index + 1
        while cursor < end and (lines[cursor].startswith((" ", "\t")) or not lines[cursor].strip()):
            block.append(lines[cursor].strip())
            cursor += 1
        # `description: >-` y variantes: unir las líneas indentadas.
        if raw in ("|", ">", "|-", ">-", "|+", ">+", "|2", ">2"):
            raw = " ".join(part for part in block if part)
        data[key] = unquote(raw)
        index = cursor

    return data, "\n".join(lines[end + 1:])


def iter_body(body: str):
    """Itera (en_bloque_de_código, línea) ignorando las cercas de código."""
    in_fence = False
    for line in body.splitlines():
        stripped = line.lstrip()
        if stripped.startswith(FENCE_PREFIXES):
            in_fence = not in_fence
            continue
        yield in_fence, line


def read_skill(skill_md: Path) -> tuple[dict, str, str]:
    """Devuelve (frontmatter, cuerpo, error_de_lectura)."""
    try:
        text = skill_md.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        return {}, "", str(exc)
    frontmatter, body = split_frontmatter(text)
    return frontmatter, body, ""


# --------------------------------------------------------------------------- reglas
def lint_skill(skill_md: Path, root: Path) -> SkillResult:
    frontmatter, body, read_error = read_skill(skill_md)
    result = SkillResult(name=skill_md.parent.name,
                         path=skill_md.relative_to(root).as_posix())

    # R1 · disparadores en la description.
    description = normalize(str(frontmatter.get("description") or ""))
    if read_error:
        result.findings.append(Finding(
            "R1", "disparadores", "warn", f"no se pudo leer el archivo: {read_error}"))
    elif not description:
        result.findings.append(Finding(
            "R1", "disparadores", "warn",
            "la description está ausente o vacía; agrega frases de activación "
            f"({TRIGGER_HINT})"))
    elif not TRIGGER_RE.search(description):
        result.findings.append(Finding(
            "R1", "disparadores", "warn",
            f"la description no tiene frases de activación ({TRIGGER_HINT})"))
    else:
        result.findings.append(Finding("R1", "disparadores", "pass"))

    lines = list(iter_body(body))

    # R2 · heading de recuperación de errores.
    headings = [
        normalize(match.group(2))
        for in_fence, line in lines
        if not in_fence and (match := HEADING_RE.match(line))
    ]
    if any(RECOVERY_RE.search(heading) for heading in headings):
        result.findings.append(Finding("R2", "recuperación de errores", "pass"))
    else:
        result.findings.append(Finding(
            "R2", "recuperación de errores", "warn",
            f"falta un heading de recuperación de errores ({RECOVERY_HINT}); "
            "indica qué hacer cuando algo falla"))

    # R3 · límites: cuándo no usar el skill.
    if any(LIMIT_RE.search(normalize(line)) for in_fence, line in lines if not in_fence):
        result.findings.append(Finding("R3", "límites", "pass"))
    else:
        result.findings.append(Finding(
            "R3", "límites", "warn",
            f"el cuerpo no declara cuándo no usar el skill ({LIMIT_HINT}); "
            "agrega una sección de límites"))

    # R4 · .mcp.json embebido en el skill.
    try:
        mcp_files = sorted(
            path.relative_to(skill_md.parent).as_posix()
            for path in skill_md.parent.rglob(".mcp.json")
        )
    except OSError:
        mcp_files = []
    if mcp_files:
        result.findings.append(Finding(
            "R4", "MCP embebido", "error",
            "configuración MCP dentro del skill: " + ", ".join(mcp_files)
            + " (mueve el servidor MCP fuera del skill: suma contexto y rompe la portabilidad)"))
    else:
        result.findings.append(Finding("R4", "MCP embebido", "pass"))

    return result


def discover(root: Path) -> list[Path]:
    found: list[Path] = []
    for base in SCAN_DIRS:
        found.extend(sorted((root / base).glob("*/SKILL.md")))
    return found


def filter_by_name(skill_md: Path, wanted: str) -> bool:
    if skill_md.parent.name == wanted:
        return True
    frontmatter, _, _ = read_skill(skill_md)
    return frontmatter.get("name") == wanted


# --------------------------------------------------------------------------- salida
def counts(results: list[SkillResult]) -> tuple[int, int, int]:
    errors = sum(1 for r in results for f in r.findings if f.status == "error")
    warnings = sum(1 for r in results for f in r.findings if f.status == "warn")
    passed = sum(1 for r in results if r.status == "pass")
    return errors, warnings, passed


def print_report(results: list[SkillResult], errors: int, warnings: int, passed: int):
    for result in results:
        print(result.path)
        for finding in result.findings:
            line = f"  [{finding.status.upper()}] {finding.rule} {finding.title}"
            if finding.message:
                line += f" — {finding.message}"
            print(line)
        print()
    print(f"Resumen: skills={len(results)} · ERROR={errors} · WARN={warnings} · "
          f"PASS={passed}")


def json_report(root: Path, results: list[SkillResult], strict: bool,
                errors: int, warnings: int, passed: int, code: int) -> dict:
    return {
        "root": str(root),
        "strict": strict,
        "skills": [
            {
                "name": result.name,
                "path": result.path,
                "status": result.status,
                "results": [
                    {"rule": f.rule, "title": f.title, "status": f.status,
                     "message": f.message}
                    for f in result.findings
                ],
            }
            for result in results
        ],
        "summary": {
            "skills": len(results),
            "errors": errors,
            "warnings": warnings,
            "passed": passed,
        },
        "ok": code == 0,
    }


# --------------------------------------------------------------------------- CLI
def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        prog="skill_lint.py",
        description="Linter determinista de diseño de skills propios (R1-R4).",
        formatter_class=argparse.RawTextHelpFormatter,
    )
    parser.add_argument("--root", default=str(ROOT), metavar="DIR",
                        help="árbol a escanear (por defecto, la raíz del repo)")
    parser.add_argument("--skill", metavar="NAME",
                        help="revisa solo el skill NAME (carpeta o name del frontmatter)")
    parser.add_argument("--strict", action="store_true",
                        help="exit 1 también cuando hay WARN, no solo con ERROR")
    parser.add_argument("--json", action="store_true",
                        help="emite un objeto JSON estable (sin salida legible)")
    args = parser.parse_args(argv)

    root = Path(args.root).expanduser()
    if not root.is_dir():
        print(f"skill_lint: no existe el root o no es un directorio: {root}",
              file=sys.stderr)
        return 2

    skill_files = discover(root)
    if args.skill:
        skill_files = [path for path in skill_files if filter_by_name(path, args.skill)]
        if not skill_files:
            print(f"skill_lint: no existe el skill '{args.skill}' en {root}",
                  file=sys.stderr)
            return 2

    results = [lint_skill(path, root) for path in skill_files]
    errors, warnings, passed = counts(results)

    if errors or (args.strict and warnings):
        code = 1
    else:
        code = 0

    if args.json:
        document = json_report(root, results, args.strict, errors, warnings, passed, code)
        print(json.dumps(document, ensure_ascii=False, indent=2, sort_keys=True))
    else:
        print_report(results, errors, warnings, passed)

    return code


if __name__ == "__main__":
    sys.exit(main())
