#!/usr/bin/env python3
"""Añade a un proyecto open source las formas de colaborar que elija su mantenedor.

  contribution_kit.py [--root DIR] --ask star,test,report [--repo DUEÑO/REPO] [--lang es|en] [--security] [--apply]

Peticiones (--ask):
  star     badge de estrellas          test   badge y formulario para probar
  report   formulario de errores       idea   formulario de mejoras
  code     reglas para enviar un PR (exige una licencia en la raíz)
--security crea SECURITY.md; exige activar los reportes privados en GitHub.

Sin --apply solo muestra los cambios. Nunca sobrescribe archivos: en el README toca únicamente
sus bloques marcados, y repetirlo con otras peticiones los actualiza. Edita el README que muestra
GitHub (.github, raíz o docs, en ese orden). No escribe a través de enlaces simbólicos. No usa la red.
Códigos de salida: 0 bien · 1 no se pudo leer o escribir · 2 uso inválido o falta un requisito.
"""
import argparse
import difflib
import os
import pathlib
import re
import subprocess
import sys
import urllib.parse

ASKS = ("star", "test", "report", "idea", "code")
FORMS = {"test": "prueba.yml", "report": "error.yml", "idea": "mejora.yml"}
FORMS_EN = {"test": "test-report.yml", "report": "bug.yml", "idea": "idea.yml"}
MARKDOWN = (".md", ".markdown", ".mdown", ".mkdn")
# Formatos que GitHub muestra como documento: https://github.com/github/markup
DOC = r"(\.(md|markdown|mdown|mkdn|txt|rst|rest|adoc|asciidoc|asc|org|textile|rdoc|creole|mediawiki|wiki|pod))?"
# Solo nombres que identifican una licencia: LICENSE-THIRD-PARTY.md o LICENSE-template.md no valen.
# Tras un punto se admiten menos: license.cc, license.bsl o license.1 son código o manuales.
LICENSE = re.compile(r"(unlicense|licen[cs]e|licencia|copying(\.lesser)?)"
                     r"(([-_.](mit|0?bsd|apache|[al]?gpl|cc0|cc[-_]by)|[-_](isc|mpl|zlib|bsl|epl|eupl|ofl|artistic|wtfpl|unlicense"
                     r"|v?\d+(\.\d+)*))([-_]?(v?\d+(\.\d+)*|clause|sa|nc|nd|only|or|later))*)?"
                     r"(\.(md|markdown|txt|rst|adoc|asciidoc|org))?", re.I)
REMOTE = re.compile(r"(?:(?:https?|git)://(?:[^@/]+@)?github\.com/|(?:ssh://)?git@github\.com[:/]"
                    r"|ssh://git@(?:github\.com:22|ssh\.github\.com:443)/)([\w.-]+/[\w.-]+?)(?:\.git)?/?", re.I)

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
    match = REMOTE.fullmatch(result.stdout.strip())
    return match.group(1) if match else ""


def find(root, name):
    """Documento comunitario que muestra GitHub: busca en .github, la raíz y docs, en ese orden."""
    for folder in (root / ".github", root, root / "docs"):
        if folder.is_dir():
            found = [p for p in folder.iterdir() if p.is_file() and re.fullmatch(name + DOC, p.name, re.I)]
            if found:
                return min(found, key=lambda p: (not is_markdown(p), p.name))
    return None


def is_markdown(path):
    return path.suffix.lower() in MARKDOWN


def has_license(root):
    return any(p.is_file() and LICENSE.fullmatch(p.name) and p.read_bytes().strip() for p in root.iterdir())


def template_name(path):
    """Nombre de una plantilla de issue, "" si no tiene. Falla si está escrito de una forma que no se sabe leer."""
    text = path.read_text(encoding="utf-8-sig", errors="replace")
    if path.suffix.lower() == ".md":
        header = re.match(r"---[ \t]*\n(.*?)^---[ \t]*$", text, re.M | re.S)
        if not header or not re.search(r"\bname\b", header.group(1)):
            return ""
        text = header.group(1)
    # Una sola clave, con el valor entero en su línea: texto simple o entre comillas sin escapes.
    keys = re.findall(r"""^(?:name|"name"|'name')[ \t]*:(?=\s)(.*)\n?((?:(?:[ \t]*\n)*[ \t]+[^\s#].*)?)""", text, re.M)
    if len(keys) == 1 and not keys[0][1]:
        match = re.fullmatch(r"""\s*(?:"([^"\\]*)"|'([^']*)'|([^\s"'>|&*!{}\[\]%@`#,?:-].*?))\s*(?:\s#.*)?""", keys[0][0])
        if match:
            return next((g for g in match.groups() if g), "").strip()
    raise Failure(f"no se pudo leer el nombre de la plantilla {path.name}, y GitHub no admite nombres repetidos. "
                  "Escríbelo en una línea (name: Texto) o quita esa petición.")


def template_names(folder):
    """{nombre en minúsculas: archivo} de las plantillas existentes; GitHub exige que no se repitan."""
    names = {}
    for path in sorted(folder.iterdir()) if folder.is_dir() else ():
        if path.is_file() and path.suffix.lower() in (".yml", ".yaml", ".md") and path.stem.lower() != "config":
            names.setdefault(template_name(path).casefold(), path)
    return names


def check_target(root, path):
    """Rechaza destinos que pasan por un enlace simbólico: podrían quedar fuera del proyecto."""
    current = root
    for part in path.relative_to(root).parts:
        current = current / part
        if current.is_symlink():
            raise Failure(f"{current.relative_to(root).as_posix()} es un enlace simbólico; edita el archivo real a mano.")


def read(path):
    """Texto con sus saltos de línea originales."""
    return path.read_bytes().decode("utf-8")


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


def split(text):
    """Líneas con su terminador; "".join(split(text)) == text."""
    return re.findall(r"[^\n]*\n|[^\n]+", text)


def visible_lines(lines):
    """Índices de líneas fuera de bloques de código. Falla si alguno queda sin cerrar."""
    fence, visible = None, []
    for index, line in enumerate(lines):
        match = re.match(r" {0,3}(?:(`{3,})([^`]*)|(~{3,})(.*))$", line.rstrip("\r\n"))
        mark, info = (match.group(1) or match.group(3), match.group(2) or match.group(4)) if match else ("", "")
        if fence is None:
            if mark:
                fence = mark
            else:
                visible.append(index)
        elif mark.startswith(fence) and not (info or "").strip():
            fence = None
    if fence:
        raise Failure("README: hay un bloque de código sin cerrar; ciérralo antes para no escribir dentro de él.")
    return visible


def find_block(lines, name):
    """(inicio, fin) del bloque marcado, sin contar marcas dentro de código; None si no existe."""
    marks = {"start": [], "end": []}
    for i in visible_lines(lines):
        match = re.fullmatch(rf" {{0,3}}<!-- {name}:(start|end) -->\s*", lines[i])
        if match:
            marks[match.group(1)].append(i)
    start, end = marks["start"], marks["end"]
    if not start and not end:
        return None
    if len(start) != 1 or len(end) != 1 or end[0] < start[0]:
        raise Failure(f"README: las marcas de {name} están incompletas o repetidas; corrígelas a mano.")
    return start[0], end[0] + 1


def place(text, name, content, position):
    """Actualiza el bloque marcado o lo inserta; content vacío lo elimina. El resto queda byte a byte igual.

    Las líneas en blanco que separan el contenido van dentro de las marcas: así quitar el bloque lo deja todo como estaba.
    """
    lines, newline = split(text), "\r\n" if text.count("\r\n") * 2 > text.count("\n") else "\n"
    found = find_block(lines, name)
    if not content and not found:
        return text
    at, until = found or (position(lines),) * 2
    before, after = lines[:at], lines[until:]
    new = [line + newline for line in f"<!-- {name}:start -->\n\n{content}\n\n<!-- {name}:end -->".split("\n")] if content else []
    if new and before and not before[-1].endswith("\n"):
        before[-1] += newline
    return "".join(before + new + after)


def title_line(lines):
    return next((i for i in visible_lines(lines) if re.match(r"# \S", lines[i])), -1)


def after_title(lines):
    return title_line(lines) + 1


def before_license(lines):
    """La última sección de licencia; el título del proyecto no cuenta aunque la nombre."""
    title = title_line(lines)
    return max((i for i in visible_lines(lines)
                if i != title and re.match(r"##? .*\b(licen[cs]e|licencia)\b", lines[i], re.I)), default=len(lines))


def plan(root, repo, asks, lang, security):
    """Devuelve ({ruta: texto nuevo}, avisos)."""
    t, files, notes = T[lang], {}, []
    names = FORMS if lang == "es" else FORMS_EN
    base = f"https://github.com/{repo}"
    urls = {}
    folder = root / ".github/ISSUE_TEMPLATE"
    existing = template_names(folder) if any(k in asks and not (folder / names[k]).exists() for k in names) else {}
    for key in names:
        if key not in asks:
            continue
        path = folder / names[key]
        urls[key] = f"{base}/issues/new?template={names[key]}"
        if path.exists():
            notes.append(f"Se conserva {path.relative_to(root)}.")
        elif t["forms"][key][0].casefold() in existing:
            own = existing[t["forms"][key][0].casefold()]
            urls[key] = f"{base}/issues/new?template={urllib.parse.quote(own.name)}"
            notes.append(f"Ya hay una plantilla llamada «{t['forms'][key][0]}» en {own.relative_to(root)}: se enlaza esa y "
                         "no se crea otra. Revisa que pida los datos que necesitas.")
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
            text.append(t["security_line"].replace("[SECURITY.md](SECURITY.md)",
                                                          f"[{policy.name}]({policy.relative_to(root).as_posix()})"))
        text += [t["agents_h"], "\n".join(f"- {rule}" for rule in t["agents"])]
        files[guide] = "\n\n".join(text) + "\n"

    readme = find(root, "README") or root / "README.md"
    where = readme.relative_to(root).as_posix()
    if readme.exists() and not is_markdown(readme):
        raise Failure(f"GitHub muestra {where}, que no es Markdown; añade ahí las invitaciones a mano.")
    if where != "README.md" and readme.exists():
        notes.append(f"Se edita {where}, el README que muestra GitHub.")
    old = read(readme) if readme.exists() else f"# {repo.split('/')[1]}\n"
    lines = split(old)
    blocks = sorted(b for b in (find_block(lines, "contribute-badges"), find_block(lines, "contribute")) if b)
    if len(blocks) == 2 and blocks[0][1] > blocks[1][0]:
        raise Failure("README: los bloques contribute-badges y contribute están cruzados; corrígelos a mano.")
    outside = [line for i, line in enumerate(lines) if not any(a <= i < b for a, b in blocks)]
    badges = []
    if "star" in asks:
        if f"img.shields.io/github/stars/{repo}".lower() in "".join(outside).lower():
            notes.append("El README ya tiene un badge de estrellas; no se añade otro.")
        else:
            badges.append(f"[![{t['star_alt']}](https://img.shields.io/github/stars/{repo}?style=social)]({base})")
    if "test" in asks:
        left, right = (urllib.parse.quote(part) for part in t["test_badge"])
        badges.append(f"[![{t['test_alt']}](https://img.shields.io/badge/{left}-{right}-blue)]({urls['test']})")
    link = pathlib.Path(os.path.relpath(guide, readme.parent)).as_posix()
    section = "\n\n".join([f"## {t['heading']}", ways,
                           t["agent"].format(repo=repo).replace("CONTRIBUTING.md", guide.relative_to(root).as_posix()),
                           t["rules"].replace("(CONTRIBUTING.md)", f"({link})")])
    if any(re.match(r"##+ .*\b(colabora\w*|contribu\w*)\b", outside[i], re.I) for i in visible_lines(outside)):
        notes.append("El README ya tiene una sección propia para colaborar; revisa si conviene fusionarla con la nueva.")
    new = place(old, "contribute-badges", "\n".join(badges), after_title)
    new = place(new, "contribute", section, before_license)
    if new != old or not readme.exists():
        files[readme] = new
    for path in files:
        check_target(root, path)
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
        if "code" in asks and not has_license(root):
            raise Failure("para pedir código falta en la raíz una licencia con contenido y nombre claro (LICENSE, LICENSE-MIT). "
                          "Que la elija el mantenedor, o quita `code`.")
        files, notes = plan(root, repo, asks, args.lang, args.security)
    except Failure as error:
        print(f"Error: {error}", file=sys.stderr)
        return 2
    except (OSError, UnicodeDecodeError) as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1
    present = {path for path in files if path.exists()}
    for path, text in files.items():
        name = path.relative_to(root).as_posix()
        old = split(read(path)) if path in present else []
        for line in difflib.unified_diff(old, split(text), f"a/{name}" if old else "/dev/null", f"b/{name}"):
            print(line, end="" if line.endswith("\n") else "\n\\ No newline at end of file\n")
    for note in notes:
        print(f"Aviso: {note}")
    if not args.apply:
        print(f"Vista previa: {len(files)} archivos. Nada se ha escrito; usa --apply.")
        return 0
    try:
        for path, text in files.items():
            path.parent.mkdir(parents=True, exist_ok=True)
            with open(path, "r+b" if path in present else "xb") as target:
                target.write(text.encode("utf-8"))
                target.truncate()
    except OSError as error:
        print(f"Error: {error}. Revisa `git status`: puede haber quedado a medias.", file=sys.stderr)
        return 1
    print(f"Escritos: {len(files)} archivos.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
