#!/usr/bin/env python3
"""Añade a un proyecto open source las formas de colaborar que elija su mantenedor.

  contribution_kit.py [--root DIR] --ask star,test,report [--repo DUEÑO/REPO] [--lang es|en] [--security] [--apply]

Peticiones (--ask):
  star     badge de estrellas          test   badge y formulario para probar
  report   formulario de errores       idea   formulario de mejoras
  code     reglas para enviar un PR (exige una licencia en la raíz)
--security crea SECURITY.md; exige activar los reportes privados en GitHub.

Sin --apply solo muestra los cambios. Nunca sobrescribe archivos: en README.md toca únicamente
sus bloques marcados, y repetirlo con otras peticiones los actualiza. No usa la red.
Códigos de salida: 0 bien · 1 no se pudo leer o escribir · 2 uso inválido o falta un requisito.
"""
import argparse
import difflib
import pathlib
import re
import subprocess
import sys
import urllib.parse

ASKS = ("star", "test", "report", "idea", "code")
FORMS = {"test": "prueba.yml", "report": "error.yml", "idea": "mejora.yml"}
FORMS_EN = {"test": "test-report.yml", "report": "bug.yml", "idea": "idea.yml"}

T = {
    "es": {
        "heading": "Colaborar", "star_alt": "Estrellas en GitHub", "test_alt": "Ayuda a probar",
        "test_badge": ("ayuda", "a probar"),
        "star": "**Dale una estrella** si te sirve: ayuda a que otras personas lo encuentren.",
        "test": "**[Pruébalo y cuenta cómo te fue]({url})**, aunque todo haya funcionado.",
        "report": "**[Reporta un error]({url})** con los pasos para repetirlo.",
        "idea": "**[Propón una mejora]({url})** a partir de un problema real.",
        "code": "**Envía código** después de acordarlo en un issue.",
        "agent": "¿Usas un agente de IA? Dile: «quiero colaborar con {repo}, sigue su CONTRIBUTING.md».",
        "rules": "Reglas en [CONTRIBUTING.md](CONTRIBUTING.md).",
        "title": "# Colaborar con {name}", "ways": "## Formas de ayudar", "rules_h": "## Reglas",
        "rule_list": ["Un tema por issue. Busca antes si ya existe y aporta tu caso ahí.",
                      "Solo hechos: qué hiciste, qué pasó y qué esperabas.",
                      "Los issues son públicos: quita contraseñas, correos, rutas personales y datos de clientes."],
        "code_rule": "Abre primero un issue y espera el visto bueno. El PR cambia solo lo acordado, explica cómo se "
                     "probó y se publica bajo la licencia del repositorio.",
        "agents_h": "## Si te ayuda un agente de IA",
        "agents": ["Pregunta a la persona qué quiere aportar; no busques fallos que nadie pidió.",
                   "Usa los campos de los formularios de `.github/ISSUE_TEMPLATE/` cuando existan. No inventes pasos, "
                   "resultados ni versiones: pregúntalos.",
                   "Quita los datos privados y muestra el título y el texto exactos. No publiques nada sin un sí claro.",
                   "No des estrellas, sigas cuentas ni comentes por iniciativa propia. Nada de envíos en lote."],
        "security_line": "Vulnerabilidades: en privado, según [SECURITY.md](SECURITY.md).",
        "security": "# Seguridad\n\nNo abras un issue público para una vulnerabilidad. Repórtala en el "
                    "[formulario privado]({url}), con el impacto y los pasos mínimos, sin credenciales reales.\n",
        "notice": "Este issue es público: quita contraseñas, correos, rutas personales y datos de clientes.",
        "forms": {
            "test": ("Contar una prueba", "Lo probaste y quieres contar cómo te fue, bien o mal.", "[prueba] ", None, [
                ("tested", "Qué probaste", "Función o pasos que seguiste.", True),
                ("result", "Resultado", "Funcionó, funcionó a medias o falló, y qué viste.", True),
                ("environment", "Entorno", "Versión o commit, sistema y dispositivo.", True),
                ("notes", "Qué te confundió o te gustó", "Opcional.", False)]),
            "report": ("Reportar un error", "Algo falla o no hace lo que dice.", "[error] ", "bug", [
                ("happened", "Qué ocurrió", "Mensaje o resultado exacto, sin registros completos.", True),
                ("expected", "Qué esperabas", "Según la documentación o el uso normal.", True),
                ("steps", "Pasos para reproducir", "Los mínimos para repetirlo.", True),
                ("environment", "Entorno", "Versión o commit, sistema y dispositivo.", False)]),
            "idea": ("Proponer una mejora", "Un cambio que resolvería un problema real.", "[mejora] ", "enhancement", [
                ("problem", "Problema que resuelve", "Qué te cuesta hacer hoy.", True),
                ("proposal", "Propuesta", "El cambio más pequeño que lo resolvería.", True),
                ("alternatives", "Alternativas", "Opcional.", False)])},
    },
    "en": {
        "heading": "Contributing", "star_alt": "GitHub stars", "test_alt": "Help test",
        "test_badge": ("help", "test it"),
        "star": "**Star it** if it is useful to you: it helps other people find it.",
        "test": "**[Try it and tell us how it went]({url})**, even if everything worked.",
        "report": "**[Report a bug]({url})** with the steps to repeat it.",
        "idea": "**[Suggest an improvement]({url})** based on a real problem.",
        "code": "**Send code** after agreeing on it in an issue.",
        "agent": "Using an AI agent? Tell it: \"I want to contribute to {repo}, follow its CONTRIBUTING.md\".",
        "rules": "Rules in [CONTRIBUTING.md](CONTRIBUTING.md).",
        "title": "# Contributing to {name}", "ways": "## Ways to help", "rules_h": "## Rules",
        "rule_list": ["One topic per issue. Search first; if it exists, add your case there.",
                      "Facts only: what you did, what happened and what you expected.",
                      "Issues are public: remove passwords, emails, personal paths and client data."],
        "code_rule": "Open an issue first and wait for a go-ahead. The PR changes only what was agreed, explains how it "
                     "was tested and is published under the repository's license.",
        "agents_h": "## If an AI agent is helping you",
        "agents": ["Ask the person what they want to contribute; do not hunt for problems nobody asked about.",
                   "Use the fields of the forms in `.github/ISSUE_TEMPLATE/` when they exist. Do not invent steps, "
                   "results or versions: ask.",
                   "Remove private data and show the exact title and text. Publish nothing without a clear yes.",
                   "Do not star, follow or comment on your own initiative. No bulk submissions."],
        "security_line": "Vulnerabilities: privately, see [SECURITY.md](SECURITY.md).",
        "security": "# Security\n\nDo not open a public issue for a vulnerability. Report it in the "
                    "[private form]({url}) with the impact and minimal steps, without real credentials.\n",
        "notice": "This issue is public: remove passwords, emails, personal paths and client data.",
        "forms": {
            "test": ("Share a test", "You tried it and want to say how it went, good or bad.", "[test] ", None, [
                ("tested", "What you tested", "Feature or steps you followed.", True),
                ("result", "Result", "Worked, partly worked or failed, and what you saw.", True),
                ("environment", "Environment", "Version or commit, system and device.", True),
                ("notes", "What confused you or what you liked", "Optional.", False)]),
            "report": ("Report a bug", "Something fails or does not do what it says.", "[bug] ", "bug", [
                ("happened", "What happened", "Exact message or result, no full logs.", True),
                ("expected", "What you expected", "From the documentation or normal use.", True),
                ("steps", "Steps to reproduce", "The minimum needed to repeat it.", True),
                ("environment", "Environment", "Version or commit, system and device.", False)]),
            "idea": ("Suggest an improvement", "A change that would solve a real problem.", "[idea] ", "enhancement", [
                ("problem", "Problem it solves", "What is hard to do today.", True),
                ("proposal", "Proposal", "The smallest change that would solve it.", True),
                ("alternatives", "Alternatives", "Optional.", False)])},
    },
}


class Failure(Exception):
    pass


def detect_repo(root):
    result = subprocess.run(["git", "-C", str(root), "remote", "get-url", "origin"], text=True, capture_output=True)
    match = re.search(r"github\.com[:/]([\w.-]+/[\w.-]+?)(?:\.git)?/?$", result.stdout.strip())
    return match.group(1) if match else ""


def find(root, name):
    """Archivo comunitario existente en las tres carpetas que reconoce GitHub."""
    for folder in (root, root / ".github", root / "docs"):
        if folder.is_dir():
            for path in sorted(folder.iterdir()):
                if path.is_file() and path.stem.upper() == name:
                    return path
    return None


def form(t, key):
    name, description, title, label, fields = t["forms"][key]
    lines = [f'name: "{name}"', f'description: "{description}"', f'title: "{title}"']
    if label:
        lines.append(f'labels: ["{label}"]')
    lines += ["body:", "  - type: markdown", "    attributes:", f'      value: "{t["notice"]}"']
    for ident, text, help_text, required in fields:
        lines += ["  - type: textarea", f"    id: {ident}", "    attributes:", f'      label: "{text}"',
                  f'      description: "{help_text}"', "    validations:", f"      required: {str(required).lower()}"]
    return "\n".join(lines) + "\n"


def block(name, content):
    return f"<!-- {name}:start -->\n{content}\n<!-- {name}:end -->"


def visible_lines(lines):
    """Índices de líneas fuera de bloques de código."""
    fence = None
    for index, line in enumerate(lines):
        match = re.match(r" {0,3}(`{3,}|~{3,})", line)
        if match and fence is None:
            fence = match.group(1)
        elif match and match.group(1).startswith(fence):
            fence = None
        elif fence is None and not match:
            yield index


def place(text, name, content, position):
    """Actualiza el bloque marcado o lo inserta; content vacío lo elimina."""
    start, end = f"<!-- {name}:start -->", f"<!-- {name}:end -->"
    if text.count(start) != text.count(end) or text.count(start) > 1 or text.find(end) < text.find(start):
        raise Failure(f"README: las marcas de {name} están incompletas o repetidas; corrígelas a mano.")
    if start in text:
        before, rest = text.split(start)
        after = rest.split(end)[1]
        if content:
            return before + block(name, content) + after
        return (before.rstrip("\n") + "\n\n" + after.lstrip("\n")).strip("\n") + "\n"
    if not content:
        return text
    lines = text.splitlines()
    at = position(lines)
    parts = ["\n".join(lines[:at]).rstrip(), block(name, content), "\n".join(lines[at:]).strip("\n")]
    return "\n\n".join(p for p in parts if p) + "\n"


def after_title(lines):
    return next((i + 1 for i in visible_lines(lines) if re.match(r"# \S", lines[i])), 0)


def before_license(lines):
    return next((i for i in visible_lines(lines) if re.match(r"##? .*\b(licen[cs]e|licencia)\b", lines[i], re.I)),
                len(lines))


def plan(root, repo, asks, lang, security):
    """Devuelve ({ruta: texto nuevo}, avisos)."""
    t, files, notes = T[lang], {}, []
    names = FORMS if lang == "es" else FORMS_EN
    base = f"https://github.com/{repo}"
    urls = {}
    for key in names:
        if key not in asks:
            continue
        path = root / ".github/ISSUE_TEMPLATE" / names[key]
        urls[key] = f"{base}/issues/new?template={names[key]}"
        if path.exists():
            notes.append(f"Se conserva {path.relative_to(root)}.")
        else:
            files[path] = form(t, key)
    ways = "\n".join("- " + t[key].format(url=urls.get(key)) for key in ASKS if key in asks)

    contributing, guide = find(root, "CONTRIBUTING"), root / "CONTRIBUTING.md"
    policy = find(root, "SECURITY")
    if security and not policy:
        policy = root / "SECURITY.md"
        files[policy] = t["security"].format(url=f"{base}/security/advisories/new")
        notes.append("SECURITY.md enlaza al formulario privado: actívalo en GitHub (Settings > Security) antes de publicar.")
    if contributing:
        guide = contributing
        notes.append(f"Se conserva {contributing.relative_to(root)}; revisa a mano que cubra las peticiones elegidas "
                     "y qué debe hacer un agente.")
    else:
        rules = t["rule_list"] + ([t["code_rule"]] if "code" in asks else [])
        text = [t["title"].format(name=repo.split("/")[1]), t["ways"], ways, t["rules_h"],
                "\n".join(f"{i}. {rule}" for i, rule in enumerate(rules, 1))]
        if policy:
            text.append(t["security_line"].replace("(SECURITY.md)", f"({policy.relative_to(root).as_posix()})"))
        text += [t["agents_h"], "\n".join(f"- {rule}" for rule in t["agents"])]
        files[guide] = "\n\n".join(text) + "\n"

    readme = root / "README.md"
    if readme.is_symlink():
        raise Failure("README.md es un enlace simbólico; edita el archivo real.")
    old = readme.read_text(encoding="utf-8") if readme.exists() else f"# {repo.split('/')[1]}\n"
    badges = []
    if "star" in asks:
        if f"img.shields.io/github/stars/{repo}".lower() in re.sub(
                r"<!-- contribute-badges:start -->.*?<!-- contribute-badges:end -->", "", old, flags=re.S).lower():
            notes.append("El README ya tiene un badge de estrellas; no se añade otro.")
        else:
            badges.append(f"[![{t['star_alt']}](https://img.shields.io/github/stars/{repo}?style=social)]({base})")
    if "test" in asks:
        left, right = (urllib.parse.quote(part) for part in t["test_badge"])
        badges.append(f"[![{t['test_alt']}](https://img.shields.io/badge/{left}-{right}-blue)]({urls['test']})")
    link = guide.relative_to(root).as_posix()
    section = "\n\n".join([f"## {t['heading']}", ways, t["agent"].format(repo=repo).replace("CONTRIBUTING.md", link),
                           t["rules"].replace("(CONTRIBUTING.md)", f"({link})")])
    outside = re.sub(r"<!-- contribute:start -->.*?<!-- contribute:end -->", "", old, flags=re.S).splitlines()
    if any(re.match(r"##+ .*\b(colabora\w*|contribu\w*)\b", outside[i], re.I) for i in visible_lines(outside)):
        notes.append("El README ya tiene una sección propia para colaborar; revisa si conviene fusionarla con la nueva.")
    new = place(old, "contribute-badges", "\n".join(badges), after_title)
    new = place(new, "contribute", section, before_license)
    if new != old or not readme.exists():
        files[readme] = new
    return files, notes


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", default=".")
    parser.add_argument("--repo", metavar="DUEÑO/REPO", help="por defecto, el remoto origin")
    parser.add_argument("--ask", required=True, metavar="LISTA", help="separada por comas: " + ",".join(ASKS))
    parser.add_argument("--lang", choices=sorted(T), default="es")
    parser.add_argument("--security", action="store_true")
    parser.add_argument("--apply", action="store_true", help="escribe los cambios")
    args = parser.parse_args()
    root = pathlib.Path(args.root).resolve()
    asks = {ask.strip() for ask in args.ask.split(",") if ask.strip()}
    try:
        if not root.is_dir():
            raise Failure(f"no existe la carpeta {args.root}.")
        if not asks or asks - set(ASKS):
            raise Failure(f"--ask admite: {', '.join(ASKS)}.")
        repo = args.repo or detect_repo(root)
        if not re.fullmatch(r"[A-Za-z0-9-]+/[\w.-]+", repo):
            raise Failure("no se pudo deducir el repositorio de GitHub; usa --repo DUEÑO/REPO.")
        if "code" in asks and not any(p.is_file() and re.match(r"(licen[cs]e|copying)\b", p.name, re.I)
                                      for p in root.iterdir()):
            raise Failure("para pedir código falta una licencia en la raíz. Que la elija el mantenedor, o quita `code`.")
        files, notes = plan(root, repo, asks, args.lang, args.security)
    except Failure as error:
        print(f"Error: {error}", file=sys.stderr)
        return 2
    except (OSError, UnicodeDecodeError) as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1
    for path, text in files.items():
        name = path.relative_to(root).as_posix()
        old = path.read_text(encoding="utf-8").splitlines() if path.exists() else []
        print("\n".join(difflib.unified_diff(old, text.splitlines(), f"a/{name}" if old else "/dev/null",
                                             f"b/{name}", lineterm="")))
    for note in notes:
        print(f"Aviso: {note}")
    if not args.apply:
        print(f"Vista previa: {len(files)} archivos. Nada se ha escrito; usa --apply.")
        return 0
    try:
        for path, text in files.items():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
    except OSError as error:
        print(f"Error: {error}. Revisa `git status`: puede haber quedado a medias.", file=sys.stderr)
        return 1
    print(f"Escritos: {len(files)} archivos.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
