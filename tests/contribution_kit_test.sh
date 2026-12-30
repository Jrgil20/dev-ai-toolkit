#!/usr/bin/env bash
# Tests para skills/oss-contribution-kit/scripts/contribution_kit.py.
# Ejecución: bash tests/contribution_kit_test.sh (sin red; requiere git y PyYAML).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

python3 -B - "$ROOT" "$WORK" <<'PY'
import pathlib
import re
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

# Regresiones de la revisión del PR #35 (R1 a R7).
def raw(path):
    return {p.relative_to(path).as_posix(): p.read_bytes() for p in path.rglob("*") if p.is_file()}


def block_free(data):
    """Bytes del README sin las líneas de los bloques del kit."""
    return re.sub(rb"<!-- (contribute(?:-badges)?):start -->.*?<!-- \1:end -->\r?\n", b"", data, flags=re.S)


shared = work / "compartida"
shared.mkdir()
p = project()
(p / ".github").symlink_to(shared)
before = (p / "README.md").read_bytes()
r = run(p, "report", "--apply")
check("R1: carpeta enlazada, 2 y sin escribir", r.returncode == 2 and not list(shared.iterdir())
      and (p / "README.md").read_bytes() == before and not (p / "CONTRIBUTING.md").exists(), r.stdout[-80:])
check("R1: la vista previa también lo rechaza", run(p, "report").returncode == 2)
p = project()
(p / "CONTRIBUTING.md").symlink_to(work / "fuera.md")
check("R1: enlace roto, 2 y sin escribir fuera", run(p, "star", "--apply").returncode == 2 and not (work / "fuera.md").exists())

for url, expected in (("https://gitlab.com/github.com/ana/demo.git", ""), ("https://notgithub.com/ana/demo.git", ""),
                      ("https://github.com.evil.org/ana/demo", ""), ("https://github.com/ana/demo/extra", ""),
                      ("git@github-trabajo:ana/demo.git", ""), ("git@github.com:ana/demo.git", "ana/demo"),
                      ("https://github.com/ana/demo.js", "ana/demo.js"), ("https://token@github.com/ana/demo.git/", "ana/demo"),
                      ("ssh://git@github.com/ana/demo.git", "ana/demo"),
                      ("ssh://git@ssh.github.com:443/ana/demo.git", "ana/demo")):
    p = project()
    subprocess.run(["git", "init", "-q", str(p)], check=True)
    subprocess.run(["git", "-C", str(p), "remote", "add", "origin", url], check=True)
    r = run(p, "report", "--security", repo=None)
    ok = f"https://github.com/{expected}/security/advisories/new" in r.stdout if expected else r.returncode == 2 and not r.stdout
    check(f"R2: remoto {url}", ok, r.stdout[-80:])

original = b"# Demo\r\n\r\n\r\nTexto  \r\n\r\n## License\r\n\r\nMIT\r\n\r\n"
p = project()
(p / "README.md").write_bytes(original)
run(p, "star", "--apply")
data = (p / "README.md").read_bytes()
check("R3: conserva CRLF y espacios", b"contribute:start" in data and b"\n" not in data.replace(b"\r\n", b"")
      and block_free(data) == original)
for original in (b"# Demo\n   \nTexto\n", b"# Demo\nTexto\n", b"# Demo\n\n\n\nTexto\n## License\nMIT\n\n\n", b"<p>\nx\n</p>\n", b""):
    p = project()
    (p / "README.md").write_bytes(original)
    run(p, "star", "--apply")
    run(p, "report", "--apply")
    data = (p / "README.md").read_bytes()
    check(f"R3: poner y quitar badges conserva {original!r}", b"badges" not in data and block_free(data) == original, repr(data[:60]))
check("R3: la sección no queda pegada a un HTML previo", ":start -->\n\n## " in (p / "README.md").read_text())
p = project("# Demo\n\n```npm install```\n\n## License\n\nMIT\n")
check("R3: código en línea con tres comillas no abre un bloque", run(p, "star", "--apply").returncode == 0)
p = project("# Demo\n\n## License\n\nMIT\n\n~~~js\nsin cerrar\n")
before = raw(p)
check("R3: bloque sin cerrar después de la licencia, 2 y sin escribir", run(p, "report", "--apply").returncode == 2 and raw(p) == before)
example = "~~~md\n~~~js\n<!-- contribute:start -->\nContenido del ejemplo\n<!-- contribute:end -->\n~~~\n"
p = project("# Demo\n\n" + example)
r = run(p, "report", "--apply")
text = (p / "README.md").read_text()
check("R3: no toca marcas dentro de código", r.returncode == 0 and example in text
      and text.index("## Colaborar") > text.index(example) + len(example) - 1, r.stderr)
before = raw(p)
run(p, "report", "--apply")
check("R3: repetir tras un ejemplo no cambia nada", raw(p) == before)
p = project("# D\n\n<!-- contribute:start -->\n<!-- contribute-badges:start -->\n<!-- contribute:end -->\n<!-- contribute-badges:end -->\n")
before = raw(p)
check("R3: bloques cruzados, 2 y sin escribir", run(p, "star", "--apply").returncode == 2 and raw(p) == before)
p = project("# D\n\n```\nsin cerrar\n")
before = raw(p)
r = run(p, "report", "--apply")
check("R3: bloque de código sin cerrar, 2 y sin escribir", r.returncode == 2 and raw(p) == before and "sin cerrar" in r.stderr)
p = project()
before = (p / "README.md").read_bytes()
run(p, "star", "--apply")
run(p, "report", "--apply")
check("R3: quitar badges deja el título como estaba", (p / "README.md").read_bytes().startswith(b"# Demo\n\nTexto.\n\n<!-- contribute:start"))
check("R3: el diff marca el fin de archivo sin salto", "\\ No newline at end of file" in run(project("# X\n\nfin"), "star").stdout)

for name, text, ok in (("license.py", "x = 1\n", False), ("license-checker.js", "x\n", False), ("LICENSE", " \n", False),
                       ("LICENSE", "MIT\n", True), ("LICENSE-APACHE-2.0.txt", "x\n", True), ("LICENSE.MIT", "x\n", True),
                       ("COPYING", "GPL\n", True), ("LICENSE-THIRD-PARTY.md", "x\n", False), ("LICENSE-template.md", "x\n", False),
                       ("LICENSE_checker", "x\n", False), ("license.cc", "int main() {return 0;}\n", False), ("LICENSE.CC", "x\n", False),
                       ("license.bsl", "x\n", False), ("license.1", "x\n", False), ("license.pod", "x\n", False),
                       ("LICENSE-MIT.cc", "x\n", False), ("license.mpl", "x\n", False), ("LICENSE-MIT.1", "x\n", False),
                       ("LICENSE-MPL-2.0", "x\n", True), ("LICENSE-CC0", "x\n", True), ("LICENSE.CC-BY-SA-4.0", "x\n", True), ("LICENSE-MIT", "x\n", True), ("LICENSE-BSD-3-Clause.txt", "x\n", True),
                       ("LICENSE-GPL-3.0-or-later", "x\n", True), ("LICENSE-GPLv3.md", "x\n", True), ("LICENSE-2.0.txt", "x\n", True),
                       ("UNLICENSE", "x\n", True), ("COPYING.LESSER", "x\n", True), ("LICENCIA.md", "MIT\n", True)):
    p = project()
    (p / name).write_text(text)
    check(f"R4: {name} {text!r} como licencia: {ok}", (run(p, "code").returncode == 0) is ok)
    if not ok:
        before = raw(p)
        check(f"R4: {name} no escribe nada", run(p, "code", "--apply").returncode == 2 and raw(p) == before)
p = project()
(p / "security.py").write_text("x\n")
r = run(p, "report", "--security", "--apply")
check("R4: security.py no es la política", (p / "SECURITY.md").exists() and "security.py" not in (p / "CONTRIBUTING.md").read_text())

for name, text in (("1-error.yml", "name: Reportar un error  # propio\n"), ("viejo.md", '---\nname: "reportar un error"\n---\n')):
    p = project()
    folder = p / ".github/ISSUE_TEMPLATE"
    folder.mkdir(parents=True)
    (folder / name).write_text(text)
    r = run(p, "report", "--apply")
    check(f"R5: reutiliza {name} y avisa", [f.name for f in folder.iterdir()] == [name] and name in r.stdout.split("Aviso", 1)[-1]
          and f"template={name})" in (p / "README.md").read_text() and f"template={name})" in (p / "CONTRIBUTING.md").read_text())

for name, text in (("a.yml", '"name": "Reportar un error"\nbody: []\n'), ("a.yml", "name : 'Reportar un error'\r\nbody: []\r\n"),
                   ("a.md", "---\nabout: x\nname: Reportar un error\n---\ntexto\n")):
    p = project()
    folder = p / ".github/ISSUE_TEMPLATE"
    folder.mkdir(parents=True)
    (folder / name).write_bytes(text.encode())
    run(p, "report", "--apply")
    check(f"R5: reconoce {text[:24]!r}", [f.name for f in folder.iterdir()] == [name])
for name, text in (("a.yml", "name: >-\n  Reportar un error\nbody: []\n"), ("a.yml", "name: Reportar\n  un error\nbody: []\n"),
                   ("a.yml", "name:\n  Reportar un error\n"), ("a.yml", "name: Reportar\n\n  un error\n"), ("a.yml", '{"name": "Reportar un error"}\n'),
                   ("a.yml", 'name: "Reportar un err\\u006fr"\n'), ("a.yml", "name: &x Reportar un error\n"),
                   ("a.md", "---\nname: >-\n  Reportar un error\n---\n")):
    p = project()
    folder = p / ".github/ISSUE_TEMPLATE"
    folder.mkdir(parents=True)
    (folder / name).write_text(text)
    before = raw(p)
    r = run(p, "report", "--apply")
    check(f"R5: nombre dudoso {text[:24]!r}, 2 y sin escribir", r.returncode == 2 and raw(p) == before and name in r.stderr, r.stderr)
    check("R5: si no hay que crear formularios, no estorba", run(p, "star").returncode == 0)
p = project()
folder = p / ".github/ISSUE_TEMPLATE"
folder.mkdir(parents=True)
(folder / "viejo.md").write_text("Describe el fallo.\nname: Reportar un error\n")
(folder / "config.yml").write_text("blank_issues_enabled: false\n")
check("R5: ignora Markdown sin cabecera y config.yml", run(p, "report", "--apply").returncode == 0 and (folder / "error.yml").exists())

for name in ("docs/README.org", "docs/README.asciidoc", "README.textile", ".github/README.rdoc", "README"):
    p = project(None)
    (p / name).parent.mkdir(exist_ok=True)
    (p / name).write_text("* Manual\n")
    before = raw(p)
    r = run(p, "star", "--apply")
    check(f"R6: {name}, 2 y sin escribir", r.returncode == 2 and raw(p) == before and name in r.stderr)
for folder in (".github", "docs"):
    p = project(None)
    (p / folder).mkdir()
    (p / folder / "README.md").write_text("# Manual\n")
    r = run(p, "star", "--apply")
    text = (p / folder / "README.md").read_text()
    check(f"R6: usa {folder}/README.md con enlace relativo", not (p / "README.md").exists()
          and "(../CONTRIBUTING.md)" in text and "sigue su CONTRIBUTING.md" in text, r.stderr)
p = project("# Raíz\n")
(p / ".github").mkdir()
(p / ".github/README.md").write_text("# Visible\n")
run(p, "star", "--apply")
check("R6: .github gana a la raíz", (p / "README.md").read_text() == "# Raíz\n" and "contribute:start" in (p / ".github/README.md").read_text())
p = project(None)
(p / "readme.md").write_text("# Mio\n")
run(p, "star", "--apply")
check("R6: readme.md en minúsculas", sorted(f.name for f in p.iterdir()) == ["CONTRIBUTING.md", "readme.md"])
p = project(None)
(p / "README.rst").write_text("Mio\n")
r = run(p, "star", "--apply")
check("R6: README que no es Markdown, 2 y sin escribir", r.returncode == 2 and set(tree(p)) == {"README.rst"} and "README.rst" in r.stderr)
p = project()
for folder in (".github", "docs"):
    (p / folder).mkdir()
    (p / folder / "CONTRIBUTING.md").write_text("mío\n")
run(p, "star", "--apply")
check("R6: guía de .github antes que docs", "(.github/CONTRIBUTING.md)" in (p / "README.md").read_text())

p = project("# License Checker\n\nTexto\n\n## License detection\n\nx\n\n## License\n\nMIT\n")
run(p, "star", "--apply")
text = (p / "README.md").read_text()
check("R7: título con License", text.startswith("# License Checker\n")
      and text.index("## License detection") < text.index("## Colaborar") < text.index("## License\n"))
p = project("# License Checker\n\nTexto\n")
run(p, "star", "--apply")
text = (p / "README.md").read_text()
check("R7: sin sección de licencia, va al final", text.index("Texto") < text.index("## Colaborar"))

print(f"contribution_kit_test: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
PY
