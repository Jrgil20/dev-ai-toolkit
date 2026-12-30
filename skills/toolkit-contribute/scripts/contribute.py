#!/usr/bin/env python3
"""Prepara, sanea y envía colaboraciones a dev-ai-toolkit (solo biblioteca estándar).

El reporte no se publica hasta `send`. Usa --offline para no consultar duplicados.

  contribute.py new --kind error|mejora --title T --component C [campos]
  contribute.py show ID [--comment-on N] muestra la operación y su código de aprobación
  contribute.py discard ID              elimina un borrador local
  contribute.py prune --days N          elimina borradores sin enviar con al menos N días
  contribute.py send ID --approve CODIGO [--web | --comment-on N]
  contribute.py list                     registro local de borradores y envíos
  contribute.py sanitize < texto         sanea texto libre (p. ej. la descripción de un PR)

Códigos de salida: 0 bien · 1 no se pudo completar (o `sanitize` encontró algo) ·
2 uso inválido · 3 ya hay un issue abierto con el mismo título.
"""
import argparse
import datetime
import difflib
import getpass
import hashlib
import ipaddress
import json
import os
import pathlib
import platform
import re
import shutil
import socket
import subprocess
import sys
import unicodedata
import tempfile

REPO = "Jrgil20/dev-ai-toolkit"
MAX_FIELD = 4000
EMPTY = {"", "_no response_", "(no informado)"}

# (id, encabezado, obligatorio). Los formularios de .github/ISSUE_TEMPLATE usan los mismos
# ids y encabezados, y CI los lee desde aquí: tests/contribution_intake_test.sh lo comprueba.
FIELDS = {
    "error": [
        ("component", "Skill o componente", True),
        ("happened", "Qué ocurrió", True),
        ("expected", "Qué esperabas", True),
        ("steps", "Pasos para reproducir", True),
        ("workaround", "Workaround", False),
        ("fix", "Arreglo propuesto", False),
        ("environment", "Entorno", False),
    ],
    "mejora": [
        ("component", "Skill o componente", True),
        ("problem", "Problema que resuelve", True),
        ("proposal", "Propuesta", True),
        ("alternatives", "Alternativas consideradas", False),
        ("environment", "Entorno", False),
    ],
}
FORMS = {"error": "1-error.yml", "mejora": "2-mejora.yml"}
EXTRA_COMPONENTS = {"install-sh", "scripts", "docs", "evals", "adapters", "ci", "nuevo-skill", "otro"}


class Failure(Exception):
    def __init__(self, message, code=1):
        super().__init__(message)
        self.code = code


# --- Saneado -----------------------------------------------------------------

SECRET_PATTERNS = [
    r"-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(?:-----END [A-Z ]*PRIVATE KEY-----|\Z)",
    r"\bgithub_pat_\w{20,}", r"\bgh[pousr]_[A-Za-z0-9]{20,}", r"\bglpat-[\w-]{16,}",
    r"\bsk-[\w-]{16,}", r"\b[sr]k_(?:live|test)_\w{10,}", r"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b",
    r"\bAIza[\w-]{30,}", r"\bxox[a-z]-[\w-]{10,}", r"\bnpm_[A-Za-z0-9]{30,}",
    r"\bhf_[A-Za-z0-9]{20,}", r"\bpplx-[A-Za-z0-9]{20,}",
    r"https://hooks\.slack\.com/services/[^\s\"']+",
    r"\beyJ[\w-]{8,}\.[\w-]{8,}\.[\w-]*",
]
SECRET_RE = re.compile("|".join(SECRET_PATTERNS), re.S)
AUTH_RE = re.compile(r"\b(Bearer|Basic)\s+(?!\[REDACTADO)(?=\S*[\d=])[\w.~+/=-]{12,}", re.I)
COOKIE_RE = re.compile(r"\b((?:Set-)?Cookie:)(?![ \t]*\[REDACTADO)[^\n]+", re.I)
KEYVAL_RE = re.compile(
    r"((?:api[_-]?key|access[_-]?key|secret(?:[_-]?key)?|passwd|password|contraseña|token)"
    r"[\"']?\s*[:=]\s*)(?!\[REDACTADO)"
    r"(?:\"(?![$<{*\[])[^\"\n]{4,}\"|'(?![$<{*\[])[^'\n]{4,}'|(?![$<{*\"'\[])[^\s&\"',;]{8,})", re.I)
URL_CRED_RE = re.compile(r"(\b[a-z][a-z0-9+.-]*://)(?!\[REDACTADO)[^\s/@]+@", re.I)
EMAIL_RE = re.compile(r"(?<![\w.+-])[\w.+-]+@[\w-]+(?:\.[\w-]+)+")
SAFE_EMAIL_RE = re.compile(r"^git@|@(?:users\.noreply\.github\.com|example\.(?:com|org|net))$", re.I)
HOME_RE = re.compile(
    r"(?<![\w.~])/(?:home|Users)/(?!(?:user|usuario|username|runner|Shared)(?![\w.-]))[\w.-]+"
    r"|\b[A-Za-z]:[\\/]+Users[\\/]+(?!Public\b)[^\\/\s\"'<>]+")
IPV4_RE = re.compile(r"(?<![\w.])(?:\d{1,3}\.){3}\d{1,3}(?![\w.]*\w)")
MAC_RE = re.compile(r"(?<![\w:])(?:[0-9a-f]{2}:){5}[0-9a-f]{2}(?![\w:])", re.I)
PHONE_RE = re.compile(r"(?<!\w)\+\d[\d ()-]{8,}\d")
GENERIC_NAMES = {"root", "user", "usuario", "ubuntu", "debian", "runner", "admin", "localhost", "claude"}


def private_ip(text):
    try:
        ip = ipaddress.ip_address(text)
    except ValueError:
        return False
    docs = ("192.0.2.", "198.51.100.", "203.0.113.")
    return not (ip.is_loopback or ip.is_unspecified or text.startswith(docs))


def local_terms():
    """Nombres de este equipo; en CI no aplican."""
    names = set()
    for get in (getpass.getuser, socket.gethostname):
        try:
            names.add(get().split(".")[0])
        except Exception:
            pass
    return [n for n in names if len(n) >= 4 and n.lower() not in GENERIC_NAMES]


def sanitize(text, terms=(), home=None):
    """Devuelve (texto saneado, {categoría: cantidad}). Aplicarlo dos veces no cambia nada."""
    found = {}

    def sub(regex, category, replacement, value, accept=None):
        def one(match):
            if accept and not accept(match.group(0)):
                return match.group(0)
            found[category] = found.get(category, 0) + 1
            return replacement(match) if callable(replacement) else replacement
        return regex.sub(one, value)

    text = sub(SECRET_RE, "secreto", "[REDACTADO:secreto]", text)
    text = sub(COOKIE_RE, "secreto", lambda m: m.group(1) + " [REDACTADO:secreto]", text)
    text = sub(AUTH_RE, "secreto", lambda m: m.group(1) + " [REDACTADO:secreto]", text)
    text = sub(URL_CRED_RE, "secreto", lambda m: m.group(1) + "[REDACTADO:secreto]@", text,
               lambda m: not m.lower().endswith("://git@"))
    text = sub(KEYVAL_RE, "secreto", lambda m: m.group(1) + "[REDACTADO:secreto]", text)
    text = sub(EMAIL_RE, "correo", "[REDACTADO:correo]", text, lambda m: not SAFE_EMAIL_RE.search(m))
    if home and len(home) > 5:
        text = sub(re.compile(re.escape(home.rstrip("/")) + r"(?![\w.-])"), "ruta personal", "~", text)
    text = sub(HOME_RE, "ruta personal", "~", text)
    text = sub(IPV4_RE, "IP", "[REDACTADO:ip]", text, private_ip)
    text = sub(MAC_RE, "MAC", "[REDACTADO:mac]", text)
    text = sub(PHONE_RE, "teléfono", "[REDACTADO:telefono]", text)
    for term in terms:
        if term.strip():
            text = sub(re.compile(r"(?<!\w)" + re.escape(term.strip()) + r"(?!\w)", re.I),
                       "nombre", "[REDACTADO:nombre]", text)
    return text, found


# --- Formato compartido con los formularios y CI -----------------------------

def filled(value):
    return (value or "").strip().lower() not in EMPTY


def render(kind, fields):
    return "\n\n".join(f"### {label}\n\n{fields[key].strip() if filled(fields.get(key)) else '_No response_'}"
                       for key, label, _ in FIELDS[kind]) + "\n"


def parse(body):
    """(tipo, campos) de un issue; tipo None si no sigue ningún formulario."""
    body = (body or "").replace("\r\n", "\n")
    ids = {label: key for spec in FIELDS.values() for key, label, _ in spec}
    parts = re.split(r"^### (" + "|".join(map(re.escape, ids)) + r")[ \t]*$", body, flags=re.M)
    fields = {}
    for label, value in zip(parts[1::2], parts[2::2]):
        fields.setdefault(ids[label], value.strip())
    if "happened" in fields or "expected" in fields:
        return "error", fields
    if "problem" in fields or "proposal" in fields:
        return "mejora", fields
    return None, fields


def missing(kind, fields):
    return [label for key, label, required in FIELDS[kind] if required and not filled(fields.get(key))]


def toolkit_root():
    root = pathlib.Path(__file__).resolve().parents[3]
    return root if (root / "scripts/toolkit.py").is_file() else None


def components(root):
    names = set(EXTRA_COMPONENTS)
    for skill in [*root.glob("*/*/SKILL.md"), *root.glob("external/*/skills/*/SKILL.md")]:
        names.add(skill.parent.name)
    names.update(p.name for p in root.glob("external/*"))
    names.update(p.stem for p in root.glob("adapters/*/agents/*.md"))
    return names


def slug(text):
    text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower()
    return " ".join(re.findall(r"[a-z0-9]+|[+#]+", text))


# --- Borradores --------------------------------------------------------------

def state_dir():
    base = os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local/state"
    return pathlib.Path(base) / "dev-ai-toolkit/contributions"


def save(draft):
    folder = state_dir()
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=folder, mode="w", encoding="utf-8", delete=False) as out:
        tmp = pathlib.Path(out.name)
        try:
            json.dump(draft, out, ensure_ascii=False, indent=2)
            out.close()
            tmp.replace(folder / f"{draft['id']}.json")
        finally:
            tmp.unlink(missing_ok=True)


def read_record(draft_id):
    if not re.fullmatch(r"[0-9]{8}-[0-9]{6}-[0-9a-f]{4}", draft_id):
        raise Failure(f"ID inválido: {draft_id}. Míralo con `list`.", 2)
    path = state_dir() / f"{draft_id}.json"
    if not path.is_file():
        raise Failure(f"no existe el borrador {draft_id}. Míralo con `list`.", 2)
    draft = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(draft, dict) or draft.get("id") != draft_id:
        raise Failure("El registro no corresponde al ID solicitado.")
    return draft


def load(draft_id):
    draft = read_record(draft_id)
    kind = draft.get("kind")
    fields = draft.get("fields")
    if (not isinstance(kind, str) or kind not in FIELDS or not isinstance(fields, dict)
            or not all(isinstance(v, str) for v in fields.values()) or missing(kind, fields)
            or draft.get("status") not in ("borrador", "enlace", "enviado")
            or not all(isinstance(draft.get(k), str) for k in ("title", "url"))):
        raise Failure(f"el borrador {draft_id} está incompleto; créalo de nuevo con `new`.")
    return draft


def content(draft):
    return draft["title"], render(draft["kind"], draft["fields"])


def pending(draft_id):
    draft = load(draft_id)
    if draft["status"] not in ("borrador", "enlace"):
        raise Failure("El registro no es un borrador pendiente.")
    return draft


def discard(args):
    if read_record(args.id).get("status") not in ("borrador", "enlace"):
        raise Failure("No se pudo confirmar que sea un borrador pendiente.")
    (state_dir() / f"{args.id}.json").unlink()


def records(paths):
    for path in paths:
        try:
            draft = load(path.stem)
        except (Failure, ValueError, OSError, RecursionError):
            print(f"Aviso: se omite el registro ilegible o incompleto {path.stem}.", file=sys.stderr)
            continue
        yield path, draft


def prune(args):
    limit = datetime.datetime.now().timestamp() - args.days * 86400
    count = 0
    for path, draft in records(state_dir().glob("*.json")):
        if path.stat().st_mtime <= limit and draft["status"] in ("borrador", "enlace"):
            path.unlink()
            count += 1
    print(f"Borradores eliminados: {count}")


def approval(draft, comment_on=None):
    operation = "comment" if comment_on else "create"
    data = [REPO, draft["id"], draft.get("revision"), operation, comment_on, *content(draft)]
    return hashlib.sha256(json.dumps(data).encode()).hexdigest()[:10]


def show(draft, comment_on=None, preview=False):
    title, body = content(draft)
    if comment_on:
        print(f"Comentar en https://github.com/{REPO}/issues/{comment_on} (público)\n\n{body}")
    else:
        print(f"Crear en https://github.com/{REPO}/issues (público)\nTítulo:  {title}\n\n{body}")
    if not preview and draft["status"] != "enviado":
        print(f"ID: {draft['id']}\nCódigo de aprobación: {approval(draft, comment_on)}")


# --- GitHub ------------------------------------------------------------------

def gh(*args, stdin=None):
    try:
        return subprocess.run(["gh", *args], input=stdin, text=True, capture_output=True, timeout=60,
                              env={**os.environ, "GH_PROMPT_DISABLED": "1"})
    except subprocess.TimeoutExpired:
        raise Failure("GitHub no respondió a tiempo. Comprueba si el issue ya se creó antes de reintentar.")


def gh_ready():
    return bool(shutil.which("gh")) and gh("auth", "status", "--hostname", "github.com").returncode == 0


def pages(text):
    """Acepta una matriz JSON consolidada o varias consecutivas, incluso multilínea."""
    decoder = json.JSONDecoder()
    pos = 0
    while pos < len(text):
        if text[pos].isspace():
            pos += 1
            continue
        page, pos = decoder.raw_decode(text, pos)
        if not isinstance(page, list):
            raise Failure("Respuesta paginada no válida. Usa --web.")
        yield page


def existing_issues():
    result = gh("api", "--paginate",
                f"repos/{REPO}/issues?state=all&per_page=100")
    if result.returncode:
        raise Failure(f"no se pudieron consultar los issues: {result.stderr.strip()}. Alternativa: --web.")
    return [dict(number=i["number"], title=i["title"], state=i["state"].upper(), url=i["html_url"])
            for page in pages(result.stdout) for i in page if "pull_request" not in i]


def bare(title):
    return slug(re.sub(r"^\[\w+\]\s*", "", title))


def issue_key(title):
    match = re.fullmatch(r"\[(error|mejora)\]\s*([^:]+):\s*(.+)", title, re.I)
    if match:
        kind, component, summary = match.groups()
        return kind.lower(), component.strip().casefold(), slug(summary) or summary.strip()
    return None


# --- Comandos ----------------------------------------------------------------

def from_papercut(path):
    text = pathlib.Path(path).read_text(encoding="utf-8")
    data = {}
    for key, pattern in (("title", r"^# Papercut: (.+)$"), ("component", r"^- \*\*Skill\*\*: (.+)$"),
                         ("agent", r"^- \*\*Agente\*\*: (.+)$")):
        match = re.search(pattern, text, re.M)
        data[key] = match.group(1).strip() if match else ""
    for key, heading in (("expected", "Esperado"), ("happened", "Ocurrido"),
                         ("workaround", "Workaround"), ("fix", "Fix propuesto")):
        match = re.search(rf"^## {heading}\n(.*?)(?=^## |\Z)", text, re.M | re.S)
        data[key] = match.group(1).strip() if match else ""
    if not data["title"]:
        raise Failure(f"{path} no parece un papercut.", 2)
    return data


def environment(agent, root):
    commit = "desconocida"
    if root:
        result = subprocess.run(["git", "-C", str(root), "rev-parse", "--short", "HEAD"],
                                text=True, capture_output=True)
        commit = result.stdout.strip() or commit
    return f"- Agente: {agent or 'no informado'}\n- Sistema: {platform.system()}\n- Versión del toolkit: {commit}"


def cmd_new(args):
    values = {k: v for k, v in vars(args).items() if v is not None}
    if args.from_papercut:
        if args.kind != "error":
            raise Failure("--from-papercut solo sirve con --kind error.", 2)
        values = {**{k: v for k, v in from_papercut(args.from_papercut).items() if filled(v)}, **values}
    allowed = {key for key, _, _ in FIELDS[args.kind]}
    foreign = [k for k in {key for spec in FIELDS.values() for key, _, _ in spec} - allowed if k in values]
    if foreign:
        raise Failure(f"--{sorted(foreign)[0]} no se usa con --kind {args.kind}.", 2)
    root = toolkit_root()
    fields = {key: values.get(key, "") for key in allowed}
    fields["environment"] = environment(values.get("agent"), root)
    title = " ".join(values.get("title", "").split())
    lacking = ([] if title else ["título"]) + missing(args.kind, fields)
    if lacking:
        raise Failure("faltan datos: " + ", ".join(lacking) + ". Pregúntalos; no los inventes.", 2)
    if root and fields["component"] not in components(root):
        raise Failure(f"componente desconocido: {fields['component']}. Usa el nombre de la carpeta del skill o: "
                      + ", ".join(sorted(EXTRA_COMPONENTS)) + ".", 2)
    long = [k for k, v in fields.items() if len(v) > MAX_FIELD]
    if long or len(title) > 160:
        raise Failure(f"demasiado largo: {', '.join(long) or 'título'}. Resume la evidencia; no pegues logs completos.", 2)

    terms, home, found = local_terms() + args.redact, str(pathlib.Path.home()), {}
    title = f"[{args.kind}] {fields['component']}: {title}"
    clean = {}
    for key, value in [("title", title), *fields.items()]:
        # El componente ya está validado; un término local no debe romper su nombre.
        clean[key], hits = sanitize(value, () if key == "component" else terms, home)
        for category, count in hits.items():
            found[category] = found.get(category, 0) + count
    title = clean.pop("title")
    now = datetime.datetime.now()
    draft = {"id": f"{now:%Y%m%d-%H%M%S}-{os.urandom(2).hex()}", "kind": args.kind, "title": title,
             "fields": clean, "status": "borrador", "url": "", "created": f"{now:%Y-%m-%d %H:%M}"}
    if args.preview:
        show(draft, preview=True)
        print("Vista previa local. No se guardó ni se envió nada.")
        return
    if args.replace:
        draft["id"] = pending(args.replace)["id"]
    draft["revision"] = os.urandom(16).hex()
    save(draft)
    show(draft)
    print("Saneado: " + (", ".join(f"{k} ×{v}" for k, v in sorted(found.items())) or "sin coincidencias")
          + ". No detecta todo: revisa nombres de clientes, proyectos y código privado.")
    if not args.offline and gh_ready():
        try:
            mine = bare(title)
            similar = [i for i in existing_issues()
                       if difflib.SequenceMatcher(None, mine, bare(i["title"])).ratio() >= 0.6]
        except Failure as error:
            print(f"Duplicados: sin comprobar ({error})")
        else:
            print("Issues parecidos:" if similar else "Issues parecidos: ninguno")
            for issue in similar[:5]:
                print(f"  #{issue['number']} [{issue['state']}] {issue['title']}")
    else:
        print("Duplicados: sin comprobar (gh no disponible).")
    print("Nada se ha enviado.")


def cmd_send(args):
    draft = load(args.id)
    if draft["status"] == "enviado":
        raise Failure(f"ese borrador ya se envió: {draft['url']}")
    if args.approve != approval(draft, args.comment_on):
        raise Failure("el código no corresponde a este borrador. Muéstralo con `show` y pide aprobación de nuevo.", 2)
    title, body = content(draft)
    if sanitize(title + "\n" + body, (), str(pathlib.Path.home()))[1]:
        raise Failure("el borrador contiene datos sensibles; créalo de nuevo con `new`.")
    if args.web or not gh_ready():
        if args.comment_on:
            raise Failure("comentar un issue requiere gh con sesión iniciada; pega el texto de `show` a mano.")
        url = f"https://github.com/{REPO}/issues/new?template={FORMS[draft['kind']]}"
        draft.update(status="enlace", url="")
        save(draft)
        print("Formulario vacío; aún no se ha enviado nada:\n" + url)
        print(f"Reemplaza el título por: {title}\nPega los campos y revisa antes de publicar:\n\n{body}")
        return
    if args.comment_on:
        result = gh("issue", "comment", str(args.comment_on), "-R", REPO, "--body-file", "-", stdin=body)
    else:
        key = issue_key(title)
        same = [i for i in existing_issues() if i["state"] == "OPEN" and key and issue_key(i["title"]) == key]
        if same:
            raise Failure(f"ya existe {same[0]['url']}. Para comentar, revisa show {args.id} --comment-on {same[0]['number']} y pide nueva aprobación.", 3)
        result = gh("issue", "create", "-R", REPO, "--title", title, "--body-file", "-", stdin=body)
    if result.returncode:
        raise Failure(f"GitHub rechazó el envío: {result.stderr.strip()}\nAlternativa: repite con --web.")
    draft.update(status="enviado", url=result.stdout.strip().splitlines()[-1] if result.stdout.strip() else "")
    save(draft)
    print(f"Enviado: {draft['url']}")


def cmd_list(_args):
    files = sorted(state_dir().glob("*.json"))
    for path, draft in records(files):
        print(f"{draft['id']}  {draft['status']:<8}  {draft['title']}  {draft['url']}".rstrip())
    if not files:
        print("Sin colaboraciones registradas.")


def cmd_sanitize(args):
    text, found = sanitize(sys.stdin.read(), local_terms() + args.redact, str(pathlib.Path.home()))
    sys.stdout.write(text)
    if found:
        print("Saneado: " + ", ".join(f"{k} ×{v}" for k, v in sorted(found.items())), file=sys.stderr)
    return 1 if found else 0


def positive(value):
    number = int(value)
    if number < 1:
        raise ValueError
    return number


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    new = commands.add_parser("new", help="crea un borrador saneado; no envía nada")
    new.add_argument("--kind", required=True, choices=sorted(FIELDS))
    new.add_argument("--title")
    for key in dict.fromkeys(key for spec in FIELDS.values() for key, _, _ in spec if key != "environment"):
        new.add_argument(f"--{key}")
    new.add_argument("--agent", help="agente que ayuda a redactar")
    new.add_argument("--from-papercut", metavar="ARCHIVO", help="toma los campos de un papercut")
    new.add_argument("--redact", action="append", default=[], metavar="TERMINO",
                     help="nombre privado que hay que ocultar (repetible)")
    new.add_argument("--offline", action="store_true", help="no busca issues parecidos")
    mode = new.add_mutually_exclusive_group()
    mode.add_argument("--preview", action="store_true", help="sin guardar ni consultar GitHub")
    mode.add_argument("--replace", metavar="ID", help="sustituye un borrador pendiente")
    new.set_defaults(run=cmd_new)
    one = commands.add_parser("show", help="muestra un borrador")
    one.add_argument("id")
    one.add_argument("--comment-on", type=positive, metavar="N")
    one.set_defaults(run=lambda args: show(load(args.id), args.comment_on))
    delete = commands.add_parser("discard", help="elimina un borrador pendiente")
    delete.add_argument("id")
    delete.set_defaults(run=discard)
    purge = commands.add_parser("prune", help="elimina borradores antiguos, no recibos")
    purge.add_argument("--days", type=positive, required=True)
    purge.set_defaults(run=prune)
    send = commands.add_parser("send", help="envía un borrador aprobado")
    send.add_argument("id")
    send.add_argument("--approve", required=True, metavar="CODIGO")
    how = send.add_mutually_exclusive_group()
    how.add_argument("--web", action="store_true", help="muestra el formulario vacío y el texto por separado")
    how.add_argument("--comment-on", type=positive, metavar="N", help="aporta el caso a un issue existente")
    send.set_defaults(run=cmd_send)
    commands.add_parser("list", help="registro local").set_defaults(run=cmd_list)
    clean = commands.add_parser("sanitize", help="sanea la entrada estándar")
    clean.add_argument("--redact", action="append", default=[], metavar="TERMINO")
    clean.set_defaults(run=cmd_sanitize)
    args = parser.parse_args()
    try:
        return args.run(args) or 0
    except Failure as error:
        print(f"Error: {error}", file=sys.stderr)
        return error.code
    except (OSError, UnicodeDecodeError, json.JSONDecodeError, KeyError) as error:
        print(f"Error: {type(error).__name__}: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
