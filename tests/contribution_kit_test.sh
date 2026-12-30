#!/usr/bin/env bash
# Tests para skills/oss-contribution-kit/scripts/contribution_kit.py.
# Ejecución: bash tests/contribution_kit_test.sh (sin red; requiere git y PyYAML).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

python3 -B - "$ROOT" "$WORK" <<'PY'
import pathlib
import subprocess
import sys

import yaml

root, work = map(pathlib.Path, sys.argv[1:])
script = root / "skills/oss-contribution-kit/scripts/contribution_kit.py"
passed = failed = count = 0


def check(desc, ok, detail=""):
    global passed, failed
    if ok:
        passed += 1
    else:
        failed += 1
        print(f"FAIL: {desc} {detail}")


def project(readme="# Demo\n\nTexto.\n\n## Licencia\n\nMIT\n", **files):
    global count
    count += 1
    path = work / f"p{count}"
    path.mkdir()
    if readme is not None:
        (path / "README.md").write_text(readme)
    for name, text in files.items():
        (path / name.replace("__", ".")).write_text(text)
    return path


def run(path, ask, *args, repo="ana/demo"):
    extra = ["--repo", repo] if repo else []
    return subprocess.run([sys.executable, "-B", str(script), "--root", str(path), "--ask", ask, *extra, *args],
                          text=True, capture_output=True)


def tree(path):
    return {p.relative_to(path).as_posix(): p.read_text() for p in path.rglob("*") if p.is_file() and ".git/" not in str(p)}


p = project()
before = tree(p)
r = run(p, "star,test")
check("vista previa: 0 y sin escribir", r.returncode == 0 and tree(p) == before and "Nada se ha escrito" in r.stdout, r.stderr)
r = run(p, "star,test", "--apply")
files = tree(p)
readme = files["README.md"]
check("aplica solo lo pedido", set(files) == {"README.md", "CONTRIBUTING.md", ".github/ISSUE_TEMPLATE/prueba.yml"}, str(set(files)))
check("badge de estrellas del repositorio", "img.shields.io/github/stars/ana/demo?style=social)](https://github.com/ana/demo)" in readme)
check("badge de prueba lleva al formulario", "badge/ayuda-a%20probar-blue)](https://github.com/ana/demo/issues/new?template=prueba.yml)" in readme)
check("badges tras el título y sección antes de la licencia",
      readme.index("# Demo") < readme.index("contribute-badges:start") < readme.index("Texto.")
      < readme.index("## Colaborar") < readme.index("## Licencia"))
check("no pide lo que no se eligió", "Reporta un error" not in readme and "Envía código" not in files["CONTRIBUTING.md"])
check("reglas para agentes", "sin un sí claro" in files["CONTRIBUTING.md"] and "No des estrellas" in files["CONTRIBUTING.md"])
r = run(p, "star,test", "--apply")
check("repetir no cambia nada", r.returncode == 0 and tree(p) == files and "Escritos: 0" in r.stdout, r.stdout)
run(p, "report", "--apply")
again = tree(p)
check("cambiar peticiones actualiza el README", "img.shields.io" not in again["README.md"]
      and "Reporta un error" in again["README.md"] and again["README.md"].count("## Colaborar") == 1)
check("cambiar peticiones conserva lo demás", "Texto." in again["README.md"] and "## Licencia\n\nMIT\n" in again["README.md"]
      and again["CONTRIBUTING.md"] == files["CONTRIBUTING.md"] and ".github/ISSUE_TEMPLATE/prueba.yml" in again)

for lang, names in (("es", {"prueba", "error", "mejora"}), ("en", {"test-report", "bug", "idea"})):
    p = project(LICENSE="MIT")
    r = run(p, "star,test,report,idea,code", "--lang", lang, "--security", "--apply")
    forms = {f.stem: yaml.safe_load(f.read_text()) for f in (p / ".github/ISSUE_TEMPLATE").iterdir()}
    check(f"{lang}: formularios esperados", r.returncode == 0 and set(forms) == names, r.stderr)
    for name, form in forms.items():
        items = form["body"][1:]
        check(f"{lang}/{name}: válido", form["name"] and form["description"] and form["body"][0]["type"] == "markdown"
              and len({i["id"] for i in items}) == len(items) and any(i["validations"]["required"] for i in items))
        check(f"{lang}/{name}: enlazado", f"template={name}.yml" in (p / "README.md").read_text())
    check(f"{lang}: seguridad enlazada y con aviso", "advisories/new" in (p / "SECURITY.md").read_text()
          and "SECURITY.md" in (p / "CONTRIBUTING.md").read_text() and "actívalo" in r.stdout)

p = project()
r = run(p, "star,code", "--apply")
check("código sin licencia: 2 y sin escribir", r.returncode == 2 and set(tree(p)) == {"README.md"} and "licencia" in r.stderr)
p = project(CONTRIBUTING__md="mío\n")
(p / ".github/ISSUE_TEMPLATE").mkdir(parents=True)
(p / ".github/ISSUE_TEMPLATE/error.yml").write_text("propio\n")
r = run(p, "report", "--apply")
check("no sobrescribe archivos existentes", (p / "CONTRIBUTING.md").read_text() == "mío\n"
      and (p / ".github/ISSUE_TEMPLATE/error.yml").read_text() == "propio\n" and r.stdout.count("Se conserva") == 2)
p = project()
(p / "docs").mkdir()
(p / "docs/CONTRIBUTING.md").write_text("mío\n")
run(p, "star", "--apply")
check("guía en docs/: la enlaza y no crea otra", "(docs/CONTRIBUTING.md)" in (p / "README.md").read_text()
      and not (p / "CONTRIBUTING.md").exists())
p = project("```\n# no es título\n## License\n```\n\n# Real\n\nfin\n")
run(p, "star", "--apply")
text = (p / "README.md").read_text()
check("ignora títulos dentro de código", text.startswith("```\n# no es título\n## License\n```")
      and text.index("# Real") < text.index("contribute-badges:start"))
p = project("# X\n\n[![s](https://img.shields.io/github/stars/ana/demo)](x)\n\n## Contribuir\n\nhola\n")
r = run(p, "star", "--apply")
check("no duplica el badge y avisa de la sección propia", (p / "README.md").read_text().count("img.shields.io") == 1
      and "ya tiene un badge" in r.stdout and "sección propia" in r.stdout)
p = project("# X\n<!-- contribute:start -->\n")
before = tree(p)
check("marcas rotas: 2 y sin escribir", run(p, "star", "--apply").returncode == 2 and tree(p) == before)
p = project(None)
check("sin README: lo crea", run(p, "star", "--apply").returncode == 0 and (p / "README.md").read_text().startswith("# demo\n"))
p = project()
subprocess.run(["git", "init", "-q", str(p)], check=True)
check("sin remoto ni --repo: 2", run(p, "star", repo=None).returncode == 2)
subprocess.run(["git", "-C", str(p), "remote", "add", "origin", "git@github.com:ana/otro.js.git"], check=True)
check("deduce el repositorio de origin", "github/stars/ana/otro.js?" in run(p, "star", repo=None).stdout)
for ask, repo in (("nada", "ana/demo"), (",", "ana/demo"), ("star", "ana/demo)](x"), ("star", "ana")):
    check(f"rechaza --ask {ask} --repo {repo}", run(p, ask, repo=repo).returncode == 2)

print(f"contribution_kit_test: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
PY
