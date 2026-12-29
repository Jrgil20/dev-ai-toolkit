#!/usr/bin/env bash
# Comprueba los comandos que los skills propios piden ejecutar:
#   - cada bloque bash que usa SKILL_DIR lo define en su primera línea, cierra la comilla tras la ruta,
#     tiene sintaxis válida (bash -n) y cita archivos que existen;
#   - ningún comando usa rutas `skills/...`, que solo existen en este repo;
#   - los pasos numerados de "## Proceso" son consecutivos.
# No ejecuta ningún comando de los documentos. Falla si revisa 0 bloques.
# Uso: bash tests/skill_commands_test.sh [RAÍZ]
set -uo pipefail

ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
python3 - "$ROOT" <<'PY'
import re, subprocess, sys
from pathlib import Path

root = Path(sys.argv[1]).resolve()
errors, blocks, scripts = [], 0, 0
FENCE = re.compile(r"^( *)(`{3,}|~{3,})\s*([A-Za-z]*)[^`]*$")
USE = re.compile(r'"\$SKILL_DIR/([A-Za-z0-9_./-]+)"')
SIBLING = re.compile(r'"\$SKILLS_DIR/([A-Za-z0-9_./-]+)"')
REPO_PATH = re.compile(r"\b(?:bash|sh|python3?|node|source|semgrep\b[^`|;]*)\s+(?:\./)?(?:skills|standalone)/")


def syntax(code, where):
    r = subprocess.run(["bash", "-n"], input=code, capture_output=True, text=True, encoding="utf-8")
    if r.returncode:
        errors.append(f"{where}: bash -n: {r.stderr.strip()}")


def split(text):
    """Devuelve (bloques, prosa): bloques = [(línea, lenguaje, líneas sin sangría)], prosa = [(línea, texto)]."""
    found, prose, cur = [], [], None
    for n, line in enumerate(text.splitlines(), 1):
        m = FENCE.match(line)
        if cur is None and m:
            cur = (n, len(m[1]), m[2], m[3].lower(), [])
        elif cur and re.match(rf"^ *{re.escape(cur[2][0])}{{{len(cur[2])},}}\s*$", line):
            found.append((cur[0], cur[3], cur[4])); cur = None
        elif cur:
            cur[4].append(line[min(cur[1], len(line) - len(line.lstrip(" "))):])
        else:
            prose.append((n, line))
    if cur:
        errors.append(f"bloque sin cerrar en la línea {cur[0]}")
    return found, prose


def skill_of(path):
    return next((p for p in path.parents if (p / "SKILL.md").is_file()), None)


docs = sorted(p for d in ("skills", "standalone") for p in (root / d).rglob("*.md"))
for doc in docs:
    skill, rel = skill_of(doc), doc.relative_to(root)
    if skill is None:
        continue
    text = doc.read_text(encoding="utf-8")
    found, prose = split(text)
    for start, lang, lines in found:
        code, where = "\n".join(lines) + "\n", f"{rel}:{start}"
        if lang in ("bash", "sh", "shell") and any(REPO_PATH.search(l) for l in lines):
            errors.append(f"{where}: usa una ruta skills/ que no existe en otros proyectos")
        if not re.search(r"\bSKILL_DIR\b", code):
            continue
        blocks += 1
        if lang != "bash":
            errors.append(f"{where}: usa SKILL_DIR en un bloque que no es bash")
        want = re.compile(rf'SKILL_DIR="/(?:ruta/a|path/to)/{re.escape(skill.name)}"(\s+#.*)?')
        if not lines or not want.fullmatch(lines[0]):
            errors.append(f'{where}: la primera línea debe ser SKILL_DIR="/ruta/a/{skill.name}" (o "/path/to/{skill.name}")')
        for l in lines:
            if len(re.findall(r"\$\{?SKILL_DIR\b", l)) != len(USE.findall(l)):
                errors.append(f'{where}: la comilla debe cerrarse tras la ruta: "$SKILL_DIR/ruta": {l.strip()}')
            for path in USE.findall(l):
                scripts += 1
                if not (skill / path).exists():
                    errors.append(f"{where}: no existe {path}")
        for prefix in ("/ruta/a/", "/path/to/"):
            code = code.replace(f'"{prefix}{skill.name}"', f'"{skill}"')
        syntax(code, where)
    for n, line in prose:
        if re.search(r"\$\{?SKILL_DIR\b", line):
            errors.append(f"{rel}:{n}: comando con SKILL_DIR fuera de un bloque que la defina")
        if any(REPO_PATH.search(c) for c in re.findall(r"`([^`]+)`", line)):
            errors.append(f"{rel}:{n}: usa una ruta skills/ que no existe en otros proyectos")
    section = re.search(r"^## Proceso.*?$(.*?)(?=^## |\Z)", text, re.M | re.S)
    if doc.name == "SKILL.md" and section:
        steps = [int(x) for x in re.findall(r"^(\d+)\. ", section[1], re.M)]
        if steps != list(range(1, len(steps) + 1)):
            errors.append(f"{rel}: pasos de Proceso no consecutivos: {steps}")
        rest = re.findall(r"^(\d+)\. \*\*", text[section.end():], re.M)
        if rest and int(rest[0]) == len(steps) + 1:
            errors.append(f"{rel}: los pasos {', '.join(rest)} están fuera de Proceso")

for f in [*docs, *sorted((root / "skills").rglob("*.example"))]:
    rel = f.relative_to(root)
    for n, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
        paths = SIBLING.findall(line)
        if len(re.findall(r"\$\{?SKILLS_DIR\b/?", line)) != len(paths):
            errors.append(f'{rel}:{n}: la comilla debe cerrarse tras la ruta: "$SKILLS_DIR/ruta"')
        for path in paths:
            scripts += 1
            if not (root / "skills" / path).exists():
                errors.append(f"{rel}:{n}: no existe {path}")
        if f.suffix == ".example":
            m = re.match(r"^(?:# )?[1-4] \| [^|]+ \| (.+)$", line)  # también las alternativas comentadas
            if m:
                syntax(m[1] + "\n", f"{rel}:{n}")
                if REPO_PATH.search(m[1]):
                    errors.append(f"{rel}:{n}: usa una ruta skills/ que no existe en otros proyectos")

for e in errors:
    print("FAIL:", e)
if blocks == 0 or scripts == 0:
    print(f"FAIL: no se revisó nada ({blocks} bloques, {scripts} rutas)")
    sys.exit(1)
print(f"{blocks} bloques con SKILL_DIR y {scripts} rutas revisadas, {len(errors)} errores")
sys.exit(bool(errors))
PY
