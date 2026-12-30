#!/usr/bin/env python3
"""Recepción de colaboraciones en CI (.github/workflows/contribution-intake.yml).

  contribution_intake.py issue   etiqueta el issue del evento y deja un único comentario
  contribution_intake.py pr      falla si un PR externo no enlaza un issue con `accepted`

Lee GITHUB_EVENT_PATH y GITHUB_REPOSITORY. El texto del issue es dato: no se ejecuta, no
llega a una shell ni se repite en el comentario. Nunca cierra ni edita issues.
"""
import hashlib
import importlib.util
import json
import os
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
_spec = importlib.util.spec_from_file_location(
    "contribute", ROOT / "skills/toolkit-contribute/scripts/contribute.py")
contribute = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(contribute)

MARKER = "<!-- contribution-intake -->"
BOT = "github-actions[bot]"
TRUSTED = {"OWNER", "MEMBER", "COLLABORATOR"}
KIND_LABEL = {"error": "bug", "mejora": "enhancement"}
LABELS = {
    "needs-triage": ("FBCA04", "Completo y pendiente de revisión"),
    "needs-info": ("D4C5F9", "Falta información para poder revisarlo"),
    "sensitive-data": ("B60205", "Puede contener secretos o datos personales"),
    "accepted": ("0E8A16", "Aprobado: se puede enviar un PR"),
}


def gh(*args, stdin=None):
    return subprocess.run(["gh", *args], input=stdin, text=True, check=True,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60).stdout


def label_names(issue):
    return {label["name"].casefold() for label in issue.get("labels", [])}


def snapshot(issue):
    values = [(issue.get(k) or "").replace("\r\n", "\n").strip() for k in ("title", "body")]
    digest = hashlib.sha256(json.dumps(values).encode()).hexdigest()
    return f"<!-- accepted-v1:{digest} -->"


def bot_comment(repo, number):
    output = gh("api", "--paginate", f"repos/{repo}/issues/{number}/comments?per_page=100")
    return next((c for page in contribute.pages(output) for c in page
                 if (c.get("user") or {}).get("login") == BOT
                 and (c.get("body") or "").startswith(MARKER)), None)


def matches(issue, comment):
    return bool(comment and snapshot(issue) in comment["body"].splitlines())


def evaluate(issue, action, known, *, approved=False):
    """Decide (añadir, quitar, comentario). Función pura: no llama a GitHub."""
    title, body = issue.get("title") or "", issue.get("body") or ""
    current = label_names(issue)
    trusted = issue.get("author_association") in TRUSTED
    kind, fields = contribute.parse(body)
    _, found = contribute.sanitize(title + "\n" + body)
    if kind is None and trusted and not found and action != "unlabeled" and not current.intersection(
            {"sensitive-data", "accepted", "needs-info", "needs-triage"}):
        return set(), set(), None   # notas del mantenedor: formato libre

    problems = []
    if kind is None and not trusted:
        problems.append("No sigue ningún formulario. Dile a tu agente «quiero colaborar con dev-ai-toolkit» "
                        "o usa los encabezados de un formulario de issue.")
    elif kind:
        problems += [f"Falta completar «{label}»." for label in contribute.missing(kind, fields)]
        component = fields.get("component", "")
        if contribute.filled(component) and component not in known:
            problems.append("«Skill o componente» no coincide con ninguna carpeta del toolkit; si no lo sabes, pon `otro`.")

    add, remove = set(), set()
    if kind:
        add.add(KIND_LABEL[kind])
        remove.update(set(KIND_LABEL.values()) - add)
    accepted = "accepted" in current and approved and not (found or problems)
    if not accepted:
        remove.add("accepted")
    if problems:
        add.add("needs-info")
        remove.add("needs-triage")
    else:
        remove.add("needs-info")
        if found or accepted:
            remove.add("needs-triage")
        elif (kind or "accepted" in current or action == "unlabeled") and (action != "edited" or
                current.intersection({"accepted", "needs-info", "sensitive-data"})):
            add.add("needs-triage")
    (add if found else remove).add("sensitive-data")

    lines = [MARKER]
    if found:
        lines += ["**Posibles datos sensibles:** " + ", ".join(sorted(found)) + ".", "",
                  "Edita el issue para quitarlos. Si hay una credencial real, **revócala ya**: "
                  "el historial de ediciones es público y borrar el texto no basta.", ""]
    if problems:
        lines += ["Para poder revisarlo:", "", *[f"- {p}" for p in problems], "",
                  "Edita el issue y esta revisión se repite sola."]
    elif accepted:
        lines.append(snapshot(issue))
        lines.append("El mantenedor aceptó el reporte. Puedes preparar un PR con `Closes #N` usando el número de este issue.")
    elif not found and ("needs-triage" in add or "needs-triage" in current):
        lines.append("Gracias. El reporte está completo y queda en la cola de revisión. "
                     "Antes de preparar un PR, espera la etiqueta `accepted`.")
    elif not found:
        lines.append("Revisión automática completada. Consulta las etiquetas para conocer el estado.")
    return add - current, remove & current, "\n".join(lines).strip() + "\n"


def run_issue(event, repo):
    original = event["issue"]
    number = str(original["number"])
    issue = json.loads(gh("api", f"repos/{repo}/issues/{number}"))
    mine = bot_comment(repo, number)
    action = event.get("action")
    # Un evento intermedio puede no ejecutarse. Solo un alta explícita y vigente
    # puede fijar otra versión; los demás eventos deben coincidir con el bot.
    granting = (action == "labeled" and (event.get("label") or {}).get("name", "").casefold() == "accepted"
                and "accepted" in label_names(original) and snapshot(original) == snapshot(issue))
    known = contribute.components(ROOT)
    add, remove, comment = evaluate(issue, action, known, approved=granting or matches(issue, mine))
    if comment is None:
        print("Issue de formato libre del mantenedor; nada que hacer.")
        return 0
    existing = json.loads(gh("label", "list", "-R", repo, "--limit", "1000", "--json", "name"))
    names = {label["name"].casefold() for label in existing}
    for name, (color, description) in LABELS.items():
        if name not in names:
            try:
                gh("label", "create", name, "-R", repo, "--color", color, "--description", description)
            except subprocess.CalledProcessError:
                # Otro evento pudo crearla mientras tanto. Si no existe, propagar el fallo.
                gh("api", f"repos/{repo}/labels/{name}")
    labels = f"repos/{repo}/issues/{number}/labels"
    if add:
        gh("api", "-X", "POST", labels, "--input", "-", stdin=json.dumps({"labels": sorted(add)}))
    for name in sorted(remove):
        try:
            gh("api", "-X", "DELETE", f"{labels}/{name}")
        except subprocess.CalledProcessError as exc:
            if not re.search(r"\bHTTP 404\b", exc.stderr or ""):
                raise
    payload = json.dumps({"body": comment})
    if not mine:
        gh("api", "-X", "POST", f"repos/{repo}/issues/{number}/comments", "--input", "-", stdin=payload)
    elif mine["body"].strip() != comment.strip():
        gh("api", "-X", "PATCH", f"repos/{repo}/issues/comments/{mine['id']}", "--input", "-", stdin=payload)
    print(f"#{number}: +{sorted(add)} -{sorted(remove)}")
    return 0


def run_pr(event, repo):
    pull = event["pull_request"]
    if pull.get("author_association") in TRUSTED or pull["user"]["login"] == "dependabot[bot]":
        print("PR del mantenedor o de Dependabot: no necesita issue.")
        return 0
    body = re.sub(r"<!--.*?-->", "", pull.get("body") or "", flags=re.S)
    numbers = re.findall(r"\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?|cierra|issue)\s*:?\s+#(\d+)\b", body, re.I)
    for number in dict.fromkeys(numbers[:5]):
        try:
            issue = json.loads(gh("api", f"repos/{repo}/issues/{number}"))
        except subprocess.CalledProcessError:
            continue
        labels = label_names(issue)
        if ("pull_request" not in issue and issue["state"] == "open" and "accepted" in labels
                and not labels.intersection({"needs-info", "needs-triage", "sensitive-data"})
                and matches(issue, bot_comment(repo, number))):
            print(f"Enlaza el issue aceptado #{number}.")
            return 0
    print("::error::Usa Closes #N con un issue abierto y aceptado en su versión actual. "
          "Espera al bot o pide una nueva aceptación (CONTRIBUTING.md).")
    return 1


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in ("issue", "pr"):
        print(__doc__, file=sys.stderr)
        return 2
    event = json.loads(pathlib.Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
    return (run_issue if sys.argv[1] == "issue" else run_pr)(event, os.environ["GITHUB_REPOSITORY"])


if __name__ == "__main__":
    sys.exit(main())
