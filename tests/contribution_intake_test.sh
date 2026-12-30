#!/usr/bin/env bash
# Tests para scripts/contribution_intake.py, su workflow y los formularios de issue.
# Ejecución: bash tests/contribution_intake_test.sh (sin red; requiere PyYAML; `gh` es un doble).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

python3 -B - "$ROOT" "$WORK" <<'PY'
import importlib.util
import json
import os
import pathlib
import re
import subprocess
import sys

import yaml

root, work = map(pathlib.Path, sys.argv[1:])
script = root / "scripts/contribution_intake.py"
spec = importlib.util.spec_from_file_location("intake", script)
intake = importlib.util.module_from_spec(spec)
spec.loader.exec_module(intake)
c = intake.contribute
passed = failed = 0


def check(desc, ok, detail=""):
    global passed, failed
    if ok:
        passed += 1
    else:
        failed += 1
        print(f"FAIL: {desc} {detail}")


# --- Formularios, script y CI comparten campos
for kind, name in c.FORMS.items():
    form = yaml.safe_load((root / ".github/ISSUE_TEMPLATE" / name).read_text())
    items = [i for i in form["body"] if i["type"] != "markdown"]
    got = [(i["id"], i["attributes"]["label"], i["validations"]["required"]) for i in items]
    check(f"{name}: mismos campos que contribute.py", got == c.FIELDS[kind], str(got))
    check(f"{name}: solo texto, para poder prellenarlo", {i["type"] for i in items} <= {"input", "textarea"})
    check(f"{name}: título con el tipo", form["title"] == f"[{kind}] ")
config = yaml.safe_load((root / ".github/ISSUE_TEMPLATE/config.yml").read_text())
check("sin issues en blanco y con canal privado", config["blank_issues_enabled"] is False
      and "security/advisories/new" in config["contact_links"][0]["url"])

# --- Workflow: permisos mínimos y ningún dato del evento en la shell
flow = yaml.safe_load((root / ".github/workflows/contribution-intake.yml").read_text())
events = flow[True]   # YAML 1.1 lee `on` como True
check("eventos: sin pull_request_target", set(events) == {"issues", "pull_request"})
check("permisos por defecto de lectura", flow["permissions"] == {"contents": "read"})
check("job issue: solo escribe issues", flow["jobs"]["issue"]["permissions"] == {"contents": "read", "issues": "write"})
check("job pr: solo lectura", "write" not in flow["jobs"]["pr"]["permissions"].values())
steps = [s for job in flow["jobs"].values() for s in job["steps"]]
check("ningún `run` interpola expresiones", not any("${{" in s.get("run", "") for s in steps))
check("acciones fijadas por SHA", all(re.search(r"@[0-9a-f]{40}$", s["uses"]) for s in steps if "uses" in s))
check("checkout sin credenciales", all(s["with"]["persist-credentials"] is False for s in steps if "uses" in s))

# --- Decisiones
known = {"agy", "otro"}
good = c.render("error", {"component": "agy", "happened": "a", "expected": "b", "steps": "c"})
idea = c.render("mejora", {"component": "otro", "problem": "a", "proposal": "b"})


def judge(body, action="opened", labels=(), who="NONE", title="t"):
    return intake.evaluate({"title": title, "body": body, "author_association": who,
                            "labels": [{"name": n} for n in labels]}, action, known,
                           approved=action == "reopened")


check("error completo", judge(good)[:2] == ({"bug", "needs-triage"}, set()))
check("mejora completa", judge(idea)[:2] == ({"enhancement", "needs-triage"}, set()))
add, _, note = judge(c.render("error", {"component": "agy", "happened": "a"}))
check("incompleto: needs-info y dice qué falta", add == {"bug", "needs-info"} and "«Qué esperabas»" in note)
add, remove, _ = judge(good, "edited", ["bug", "needs-info"])
check("al completarlo vuelve a la cola", add == {"needs-triage"} and remove == {"needs-info"})
check("editar algo ya revisado no lo devuelve a la cola", judge(good, "edited", ["bug"])[0] == set())
check("editar un aceptado no lo degrada", judge(good, "reopened", ["bug", "accepted"])[0] == set())
check("B-01: aceptado sin espera", "espera" not in judge(good,"reopened",["accepted"])[2])
check("B-01: actualizar al aceptar", "labeled" in events["issues"]["types"])
for body,obsolete,new in [(idea,"bug","enhancement"),(good,"enhancement","bug")]:
    add,remove,note = judge(body,"edited",[obsolete,"accepted","manual"])
    check("M-01 y M-02: nueva revisión y tipo único", add == {new,"needs-triage"} and remove == {obsolete,"accepted"})
add,remove,_ = judge("","edited",["accepted","bug"])
check("M-01: incompleto pierde aceptación", "accepted" in remove and "needs-info" in add)
check("formato libre externo: needs-info", judge("hola")[0] == {"needs-info"})
check("cuerpo vacío: sin error", judge(None)[0] == {"needs-info"})
check("formato libre del mantenedor: se respeta", judge("nota", who="OWNER") == (set(), set(), None))
add, _, note = judge(good.replace("agy", "@alguien"))
check("componente desconocido: needs-info y sin repetirlo", "needs-info" in add and "@alguien" not in note)
leak = "ghp_" + "a1B2" * 9
add, _, note = judge(good.replace("### Qué esperabas\n\nb", f"### Qué esperabas\n\n{leak}"))
check("secreto: se etiqueta y el comentario no lo repite", "sensitive-data" in add and leak not in note and "revócala" in note)
check("secreto en el título", "sensitive-data" in judge(good, title=leak)[0])
check("secreto del mantenedor: también avisa", judge(leak, who="OWNER")[0] == {"sensitive-data"})
check("al quitarlo se retira la etiqueta", "sensitive-data" in judge(good, "edited", ["bug", "sensitive-data"])[1])
check("al quitarlo, también en formato libre del mantenedor",
      judge("nota", "edited", ["sensitive-data"], "OWNER")[1] == {"sensitive-data"})
clean = c.sanitize(good.replace("\n\nb\n", "\n\n/home/maria ana@x.com 10.0.0.1 DB_PASSWORD=abcdefgh1\n"))[0]
check("lo que sanea el cliente no se marca en CI", "sensitive-data" not in judge(clean)[0], clean)

# --- Ejecución completa con un gh falso
(work / "bin").mkdir()
(work / "bin/gh").write_text("""#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
stdin = sys.stdin.read() if "--input" in a else ""
with open(os.environ["GH_LOG"], "a") as log:
    log.write(json.dumps([a, stdin]) + "\\n")
if "DELETE" in a and os.environ.get("DELETE_ERROR"):
    sys.exit("gh: error (HTTP "+os.environ["DELETE_ERROR"]+")")
if a[:2] == ["label","list"]:
    print(os.environ.get("GH_LABELS","[]"))
elif "--paginate" in a:
    pages = json.loads(os.environ.get("GH_COMMENTS", "[[]]"))
    if "--slurp" in a:
        print(json.dumps(pages))
    else:
        for page in pages:
            print(json.dumps(page))
elif a[0] == "api" and "-X" not in a:
    issues = json.loads(os.environ.get("GH_ISSUES", "{}"))
    number = a[1].rsplit("/", 1)[1]
    if number not in issues:
        sys.exit("HTTP 404")
    print(json.dumps(issues[number]))
""")
(work / "bin/gh").chmod(0o755)


def run(mode, event, **env):
    if mode=="issue":
        env.setdefault("GH_ISSUES",json.dumps({"5":event["issue"]}))
    (work / "event.json").write_text(json.dumps(event))
    (work / "log").write_text("")
    result = subprocess.run([sys.executable, "-B", str(script), mode], text=True, capture_output=True,
                            env={**os.environ, "PATH": f"{work}/bin:{os.environ['PATH']}", "GH_LOG": str(work / "log"),
                                 "GITHUB_EVENT_PATH": str(work / "event.json"), "GITHUB_REPOSITORY": "o/r", **env})
    return result, [json.loads(line) for line in (work / "log").read_text().splitlines()]


event = {"action": "opened", "issue": {"number": 5, "title": "$(touch x)", "body": good, "labels": [],
                                       "author_association": "NONE"}}
r, calls = run("issue", event)
posts = [call for call in calls if "POST" in call[0]]
check("issue: etiqueta y comenta una vez", r.returncode == 0 and len(posts) == 2
      and json.loads(posts[0][1]) == {"labels": ["bug", "needs-triage"]}, r.stderr)
body = json.loads(posts[1][1])["body"]
check("B-02: sin forzar etiquetas", not any("--force" in a for a,_ in calls))
r, calls = run("issue",event,GH_LABELS=json.dumps([{"name":name} for name in intake.LABELS if name!="accepted"]))
check("B-02: solo crea la ausente", [a[2] for a,_ in calls if a[:2]==["label","create"]] == ["accepted"])
edited = dict(event,action="edited",changes={"body":{"from":good+"  "}},
              issue=dict(event["issue"],labels=[{"name":"accepted"},{"name":"bug"}]))
def approval_for(item):
    ev = dict(event,action="labeled",label={"name":"accepted"},issue=item)
    r,calls = run("issue",ev)
    return json.dumps([[{"id":9,"user":{"login":intake.BOT},"body":json.loads(data)["body"]}
                        for a,data in calls if "POST" in a and a[3].endswith("/comments")]])

approved = approval_for(edited["issue"])
check("H1: se registra la versión aceptada", "accepted-v1:" in approved)
r,calls = run("issue",edited,GH_COMMENTS=approved)
check("M-01: espacios conservan aceptación", r.returncode==0 and not any("DELETE" in a for a,_ in calls))
for key in ("title","body"):
    r,calls = run("issue",dict(edited, changes={key:{"from":"otro contenido"}}))
    check("M-01: retirar aceptación por cambio de "+key, r.returncode==0 and
          any("DELETE" in a and a[-1].endswith("/accepted") for a,_ in calls))
mine = {"id": 9, "user": {"login": intake.BOT}, "body": body}
accepted_event = dict(edited,action="labeled",label={"name":"accepted"})
r,calls = run("issue",accepted_event,GH_COMMENTS=json.dumps([[mine]]))
check("B-01: actualizar el comentario al aceptar", r.returncode == 0 and
      any("PATCH" in a and "aceptó" in json.loads(data)["body"] for a,data in calls))
r, calls = run("issue", event, GH_COMMENTS=json.dumps([[], [mine]]))
check("issue: no repite un comentario igual", not [x for x in calls if any("comments" in p for p in x[0]) and "-X" in x[0]])
r, calls = run("issue", event, GH_COMMENTS=json.dumps([[{**mine, "body": intake.MARKER + " viejo"}]]))
check("issue: actualiza su comentario", any("PATCH" in x[0] and "repos/o/r/issues/comments/9" in x[0] for x in calls))
r, calls = run("issue", event, GH_COMMENTS=json.dumps([[{**mine, "user": {"login": "otro"}}]]))
check("issue: no confía en el marcador de otra persona", not any("PATCH" in x[0] for x in calls)
      and len([x for x in calls if "POST" in x[0]]) == 2)

ok = dict(edited["issue"],state="open")
new_body = good.replace("\n\na\n","\n\notro fallo\n")
latest = dict(ok,body=new_body)
def removed(calls):
    return any("DELETE" in a and a[-1].casefold().endswith("/accepted") for a,_ in calls)

r,calls = run("issue",dict(edited,issue=latest,changes={"body":{"from":new_body+" "}}),GH_COMMENTS=approved)
check("H1: edición intermedia perdida",r.returncode==0 and removed(calls))
r,calls = run("issue",edited,GH_COMMENTS=approval_for(latest),GH_ISSUES=json.dumps({"5":latest}))
check("H1: no invalida una reaprobación más reciente",r.returncode==0 and not removed(calls))
r,calls = run("issue",accepted_event,GH_ISSUES=json.dumps({"5":latest}))
check("H1: evento de aceptación anterior al texto actual",r.returncode==0 and removed(calls))
for status in ("404","403"):
    item = dict(ok,labels=ok["labels"]+[{"name":"needs-triage"}])
    r,calls = run("issue",dict(accepted_event,issue=item),DELETE_ERROR=status,GH_COMMENTS=json.dumps([[mine]]))
    check("H2: DELETE "+status, (r.returncode==0 and any("PATCH" in a for a,_ in calls))
          if status=="404" else r.returncode!=0)
note = dict(ok,body="Nota",author_association="OWNER",labels=[{"name":"Accepted"},{"name":"Needs-Triage"}])
r,calls=run("issue",dict(accepted_event,issue=note))
check("H4/H6: reaceptar nota con mayúsculas", r.returncode==0 and not removed(calls)
      and any("aceptó" in json.loads(data).get("body","") for a,data in calls if data))
withdraw = dict(accepted_event,action="unlabeled",issue=dict(note,labels=[]))
r,calls=run("issue",withdraw,GH_COMMENTS=approval_for(note))
check("H4: retirar aceptación de nota actualiza el comentario",r.returncode==0 and
      any("PATCH" in a and "aceptó" not in json.loads(data)["body"] for a,data in calls))
issues = json.dumps({"1": ok, "2": {**ok, "labels": []}, "3": {**ok, "state": "closed"}, "4": {**ok, "pull_request": {}}})


def pr(body, who="NONE", login="ana"):
    return run("pr", {"pull_request": {"body": body, "author_association": who, "user": {"login": login}}},
               GH_ISSUES=issues,GH_COMMENTS=approved)[0].returncode

for item,code,case in [(latest,1,"H1: PR contra texto modificado"),
                       (dict(ok,labels=[{"name":"Accepted"}]),0,"H6: PR con Accepted"),
                       (dict(ok,labels=ok["labels"]+[{"name":"Needs-Info"}]),1,"H6: conflicto con mayúsculas")]:
    issues=json.dumps({**json.loads(issues),"5":item})
    check(case,pr("Closes #5")==code)

for label in ["needs-info","needs-triage","sensitive-data"]:
    issues = json.dumps({**json.loads(issues),"5":dict(ok,labels=ok["labels"]+[{"name":label}])})
    check("M-01: conflicto con "+label,pr("Closes #5")==1)


for desc, body, code in (("aceptado", "Closes #1", 0), ("en español", "Cierra #1", 0), ("segundo enlace", "Fixes #2, fixes #1", 0),
                         ("sin aceptar", "Closes #2", 1), ("cerrado", "Closes #3", 1), ("es un PR", "Closes #4", 1),
                         ("no existe", "Closes #8", 1), ("mención suelta", "ver #1", 1),
                         ("en un comentario HTML", "<!-- Closes #1 -->", 1), ("vacío", None, 1)):
    check(f"PR externo, issue {desc}: {code}", pr(body) == code)
check("PR del mantenedor: pasa", pr("", who="OWNER") == 0)
check("H1: etiqueta sin constancia del bot no basta", run("pr",{"pull_request":{
    "body":"Closes #1","user":{"login":"ana"}}},GH_ISSUES=issues)[0].returncode==1)
check("PR de Dependabot: pasa", pr("", login="dependabot[bot]") == 0)
check("modo desconocido: 2", run("x", {})[0].returncode == 2)

print(f"contribution_intake_test: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
PY
