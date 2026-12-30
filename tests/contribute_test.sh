#!/usr/bin/env bash
# Tests para skills/toolkit-contribute/scripts/contribute.py: saneado, aprobación y envío.
# Ejecución: bash tests/contribute_test.sh (sin red; `gh` es un doble local).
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
import urllib.parse

root, work = map(pathlib.Path, sys.argv[1:])
script = root / "skills/toolkit-contribute/scripts/contribute.py"
spec = importlib.util.spec_from_file_location("contribute", script)
c = importlib.util.module_from_spec(spec)
spec.loader.exec_module(c)
passed = failed = 0


def check(desc, ok, detail=""):
    global passed, failed
    if ok:
        passed += 1
    else:
        failed += 1
        print(f"FAIL: {desc} {detail}")


# --- Saneado. Los secretos se arman por partes para no disparar escáneres.
secrets = {
    "GitHub": "ghp_" + "a1B2" * 9, "GitHub fino": "github_pat_" + "a1B2_" * 8,
    "OpenAI": "sk-" + "proj-a1B2c3D4e5F6g7", "AWS": "AKIA" + "ABCDEFGH12345678",
    "Google": "AIza" + "a1B2c" * 7, "Slack": "xoxb-" + "123456789012-abc",
    "JWT": "eyJ" + "hbGciOiJI.eyJzdWIiOiIx.c2lnbmF0dXJh",
    "clave privada": "-----BEGIN RSA " + "PRIVATE KEY-----\nMIIabc\n-----END RSA PRIVATE KEY-----",
    "clave cortada": "-----BEGIN " + "PRIVATE KEY-----\nMIIabc",
}
for name, value in secrets.items():
    out, found = c.sanitize(f"antes {value} después")
    check(f"oculta {name}", value not in out and "MIIabc" not in out and found.get("secreto") == 1, out)
for text, hidden, category in (
        ("DB_PASSWORD=hunter2hunter2", "hunter2", "secreto"),
        ('{"api_key": "con espacio 1"}', "con espacio", "secreto"),
        ("https://x.dev/?token=abcdefgh123&a=1", "abcdefgh123", "secreto"),
        ("postgres://ana:clave@db/x", "ana:clave", "secreto"),
        ("Authorization: Bearer abc123def456ghi", "abc123def456ghi", "secreto"),
        ("Cookie: sid=abc; otro=def", "sid=abc", "secreto"),
        ("escribe a ana.perez@empresa.com.ve", "ana.perez", "correo"),
        ("en /home/maria/app", "maria", "ruta personal"),
        ("en /Users/maria.p/app", "maria", "ruta personal"),
        (r"en C:\Users\Maria\app", "Maria", "ruta personal"),
        (r"en C:\\Users\\Maria\\app", "Maria", "ruta personal"),
        ("host 192.168.1.20 caído", "192.168.1.20", "IP"),
        ("host 10.0.0.7:8080", "10.0.0.7", "IP"),
        ("mac aa:bb:cc:dd:ee:0f", "aa:bb", "MAC"),
        ("llama al +58 412-555 1234", "555", "teléfono")):
    out, found = c.sanitize(text)
    check(f"oculta: {text}", hidden not in out and category in found, f"{out} {found}")
    check(f"idempotente: {text}", c.sanitize(out) == (out, {}), out)
out, _ = c.sanitize("AcmeBank y acmebank, no AcmeBanker", ["AcmeBank"])
check("--redact: ignora mayúsculas y respeta otras palabras",
      out == "[REDACTADO:nombre] y [REDACTADO:nombre], no AcmeBanker", out)
check("oculta un HOME no estándar", c.sanitize("/srv/gente/ana/x", (), "/srv/gente/ana")[0] == "~/x")
for text in ("max_tokens=4096", "input_tokens: 12345678", "token: $GITHUB_TOKEN", "password=<tu-clave>",
             "127.0.0.1:8080", "versión 7.1.0", "git@github.com:Jrgil20/x.git", "ssh://git@github.com/x",
             "/home/<usuario>/x", "$HOME/.claude", "sale 65 con --mode plan", "a@users.noreply.github.com",
             "Basic authentication"):
    check(f"no toca: {text}", c.sanitize(text) == (text, {}), str(c.sanitize(text)))

# --- Formato: lo que se escribe se lee igual
sample = {"component": "agy", "happened": "a\n\n### Otro título\nb", "expected": "x", "steps": "1"}
kind, fields = c.parse(c.render("error", sample).replace("\n", "\r\n"))
check("ida y vuelta del formato", kind == "error" and all(fields[k] == v for k, v in sample.items()), str(fields))
check("campos vacíos cuentan como faltantes",
      c.missing("error", c.parse(c.render("error", {"component": "agy"}))[1])
      == ["Qué ocurrió", "Qué esperabas", "Pasos para reproducir"])
check("texto libre: sin tipo", c.parse("hola\n### Pasos")[0] is None and c.parse(None)[0] is None)

# --- Línea de comandos con un gh falso
fake = work / "bin"
fake.mkdir()
(fake / "gh").write_text("""#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
if a[:2] == ["auth", "status"]:
    sys.exit(int(os.environ.get("GH_AUTH", "0")))
stdin = sys.stdin.read() if "-" in a else ""
with open(os.environ["GH_LOG"], "a") as log:
    log.write(json.dumps([a, stdin]) + "\\n")
if "--slurp" in a and os.environ.get("GH_OLD"):
    sys.exit("unknown flag: --slurp")
if a[0] == "api" and "--paginate" in a:
    rows = json.loads(os.environ.get("GH_ISSUES", "[]"))
    pages = [[dict(x, state=x["state"].lower(), html_url=x["url"]) for x in rows[i:i+100]]
             for i in range(0,len(rows),100)]
    if "--slurp" in a:
        print(json.dumps(pages))
    else:
        for page in pages:
            print(json.dumps(page, indent=2))
elif a[:2] == ["issue", "list"]:
    print(os.environ.get("GH_ISSUES", "[]"))
elif os.environ.get("GH_FAIL"):
    sys.exit("HTTP 403")
else:
    print("https://github.com/Jrgil20/dev-ai-toolkit/issues/99")
""")
(fake / "gh").chmod(0o755)
log = work / "gh.log"


def run(*args, stdin="", **env):
    log.write_text("")
    result = subprocess.run([sys.executable, "-B", str(script), *args], input=stdin, text=True, capture_output=True,
                            env={**os.environ, "PATH": f"{fake}:{os.environ['PATH']}", "HOME": str(work),
                                 "XDG_STATE_HOME": str(work / "state"), "GH_LOG": str(log), **env})
    calls = [json.loads(line) for line in log.read_text().splitlines()]
    return result, calls


def writes(calls):
    return [call for call in calls if call[0][:2] != ["issue", "list"] and call[0][0] != "api"]


def ids(result):
    return (re.search(r"^ID: (\S+)$", result.stdout, re.M).group(1),
            re.search(r"^Código de aprobación: (\S+)$", result.stdout, re.M).group(1))


base = ["new", "--kind", "error", "--component", "agy", "--title", "agy-run.sh sale 65",
        "--happened", "falla en /home/maria/AcmeBank", "--expected", "sale 0", "--steps", "1. correr"]
r, calls = run(*base, "--redact", "AcmeBank")
check("new: sale 0", r.returncode == 0, r.stderr)
check("new: no escribe en GitHub", not writes(calls), str(calls))
check("new: muestra el texto saneado", "maria" not in r.stdout and "AcmeBank" not in r.stdout
      and "~/[REDACTADO:nombre]" in r.stdout, r.stdout)
check("new: avisa de que es público", "(público)" in r.stdout)
draft, code = ids(r)
stored = work / f"state/dev-ai-toolkit/contributions/{draft}.json"
check("borrador: privado y sin el original", stored.stat().st_mode & 0o777 == 0o600
      and "maria" not in stored.read_text())

r, calls = run("send", draft)
check("send sin código: 2 y sin llamadas", r.returncode == 2 and not calls)
r, calls = run("send", draft, "--approve", "0000000000")
check("send con otro código: 2 y sin llamadas", r.returncode == 2 and not calls)
original = stored.read_text()
stored.write_text(original.replace("sale 0", "sale 1"))
r, calls = run("send", draft, "--approve", code)
check("borrador cambiado tras aprobar: se rechaza", r.returncode == 2 and not calls)
stored.write_text(original)

issue = {"number": 7, "title": "[error] agy: AGY-run.sh sale 65", "state": "OPEN", "url": "https://x/7"}
r, _ = run(*base, GH_ISSUES=json.dumps([issue]))
check("new: lista issues parecidos", "#7" in r.stdout, r.stdout)
r, calls = run("send", draft, "--approve", code, GH_ISSUES=json.dumps([issue]))
check("duplicado abierto: 3 y no crea", r.returncode == 3 and not writes(calls) and "--comment-on 7" in r.stderr)
r, calls = run("send", draft, "--approve", code, GH_FAIL="1")
check("GitHub rechaza: 1 y sigue en borrador", r.returncode == 1 and "borrador" in run("list")[0].stdout)
r, calls = run("send", draft, "--approve", code, "--web")
url = urllib.parse.urlparse(re.search(r"https://\S+", r.stdout).group(0))
query = urllib.parse.parse_qs(url.query)
check("M-03: URL solo con plantilla y texto separado", r.returncode == 0 and not calls
      and query == {"template":["1-error.yml"]} and "1. correr" in r.stdout, r.stdout)
check("--web: no se registra como enviado", "enlace" in run("list")[0].stdout)
r, calls = run("send", draft, "--approve", code, GH_AUTH="1")
check("sin sesión de gh: enlace limpio", r.returncode == 0 and "issues/new?" in r.stdout and not calls
      and "&" not in re.search(r"https://\S+", r.stdout).group(0))
r, calls = run("send", draft, "--approve", code, GH_ISSUES=json.dumps([{**issue, "state": "CLOSED"}]))
sent = writes(calls)
check("send: crea un issue con el texto mostrado", r.returncode == 0 and len(sent) == 1
      and sent[0][0][:2] == ["issue", "create"] and "### Qué ocurrió" in sent[0][1], r.stderr)
check("send: siempre al repo del toolkit", "Jrgil20/dev-ai-toolkit" in sent[0][0])
r, calls = run("send", draft, "--approve", code)
check("send: no envía dos veces", r.returncode == 1 and not calls)
check("list: guarda la URL", "issues/99" in run("list")[0].stdout)

draft, code = ids(run(*base, "--offline")[0])
r, calls = run("send", draft, "--approve", code, "--comment-on", "7")
check("A-01: crear no aprueba comentar", r.returncode == 2 and not calls)
r, _ = run("show", draft, "--comment-on", "7")
check("A-01: muestra el destino", r.returncode == 0 and "/issues/7" in r.stdout)
if r.returncode == 0:
    _, code = ids(r)
    for opts in [[], ["--comment-on","12"]]:
        r, calls = run("send", draft, "--approve", code, *opts)
        check("A-01: no cambia operación ni número", r.returncode == 2 and not calls)
r, calls = run("send", draft, "--approve", code, "--comment-on", "7")
check("--comment-on: comenta y no crea", r.returncode == 0 and [w[0][:3] for w in writes(calls)] == [["issue", "comment", "7"]])

folder = stored.parent
before = set(folder.iterdir())
r, calls = run(*base, "--preview")
check("A-02: vista efímera", r.returncode == 0 and "AcmeBank" in r.stdout and "Código de aprobación" not in r.stdout
      and before == set(folder.iterdir()) and not calls)
d, old = ids(run(*base, "--offline")[0])
path = folder / (d + ".json")
r, _ = run(*base, "--replace", d, "--redact", "AcmeBank", "--offline")
check("A-02: reemplaza sin otra copia", r.returncode == 0 and "AcmeBank" not in path.read_text()
      and set(folder.iterdir()) == before | {path})
if r.returncode == 0:
    check("A-02: aprobación anterior inválida", run("send", d, "--approve", old)[0].returncode == 2)
check("A-02: descartar", run("discard", d)[0].returncode == 0 and not path.exists())
check("A-02: conservar recibos", run("discard", draft)[0].returncode != 0 and (folder/(draft+".json")).exists())
aged, _ = ids(run(*base, "--offline")[0])
fresh, _ = ids(run(*base, "--offline")[0])
for item in (aged, draft):
    os.utime(folder/(item+".json"), (1,1))
check("A-02: rechazar retención cero", run("prune","--days","0")[0].returncode == 2)
check("A-02: solo caducan pendientes antiguos", run("prune","--days","30")[0].returncode == 0
      and not (folder/(aged+".json")).exists() and (folder/(fresh+".json")).exists()
      and (folder/(draft+".json")).exists())
check("A-02: reemplazo inválido conserva el borrador", run(*base[:-2],"--replace",fresh)[0].returncode == 2
      and run("show",fresh)[0].returncode == 0)
check("A-02: recibo inmutable", run(*base,"--replace",draft,"--offline")[0].returncode != 0)
d, code = ids(run(*base, "--offline")[0])
rows = [dict(issue,title="otro",number=i+100) for i in range(300)] + [issue]
r, calls = run("send", d, "--approve", code, GH_OLD="1", GH_ISSUES=json.dumps(rows))
check("H3: gh anterior sin slurp detecta cuarta página", r.returncode == 3 and not writes(calls))
check("H3: misma lectura consolidada y por páginas",
      [i for page in c.pages('[1,2,3]') for i in page] ==
      [i for page in c.pages('[1,2]\n[3]') for i in page] == [1,2,3])
r, calls = run("send", d, "--approve", code, GH_ISSUES=json.dumps(rows))
check("M-04: duplicado en cuarta página", r.returncode == 3 and not writes(calls) and "--paginate" in calls[0][0])
other = [dict(issue,title=issue["title"].replace("error","mejora")),
         dict(issue,title=issue["title"].replace("agy:","docs:")),dict(issue,pull_request={})]
r, calls = run("send", d, "--approve", code, GH_ISSUES=json.dumps(other))
check("M-04: otra categoría, componente o PR no bloquean", r.returncode == 0 and len(writes(calls)) == 1)
for title in ("C++ falla", "C# falla"):
    d, code = ids(run(*base, "--title", title, "--offline")[0])
    r, calls = run("send", d, "--approve", code, GH_OLD="1")
    check("H3: cliente antiguo admite lista vacía", r.returncode == 0 and len(writes(calls)) == 1)
keys = [c.issue_key("[error] agy: "+t) for t in ("C++ falla","C# falla","C falla","c++ FALLA")]
check("H7: C++, C# y C se distinguen sin perder equivalencia", len(set(keys))==3 and keys[0]==keys[-1])
bad = folder/"20200101-000000-badd.json"
bad.write_text(json.dumps(dict(id=bad.stem,status="borrador")))
broken = folder/"20200101-000000-dead.json"
broken.write_text("{")
aged, _ = ids(run(*base, "--offline")[0])
for file in (bad, broken, folder/(aged+".json")):
    os.utime(file,(1,1))
r,_ = run("prune","--days","1")
check("H5: omite y avisa, sigue limpiando",r.returncode==0 and bad.exists() and broken.exists()
      and bad.stem in r.stderr and broken.stem in r.stderr and not (folder/(aged+".json")).exists())
r,_ = run("list")
check("H5: lista los válidos sin fallar",r.returncode==0 and fresh in r.stdout and bad.stem in r.stderr)
check("H5: descarte explícito de pendiente incompleto, no de estado desconocido",
      run("discard",bad.stem)[0].returncode==0 and not bad.exists()
      and run("discard",broken.stem)[0].returncode!=0 and broken.exists())

for desc, args in (("falta un campo", base[:-2]), ("título en blanco", [*base, "--title", "  "]),
                   ("campo de otro tipo", [*base, "--proposal", "x"]),
                   ("componente desconocido", [*base, "--component", "no-existe"]),
                   ("log completo", [*base, "--happened", "x" * 4001])):
    r, calls = run(*args)
    check(f"{desc}: 2, sin traza ni llamadas", r.returncode == 2 and not calls and "Traceback" not in r.stderr, r.stderr)
r, _ = run("show", "../../etc/passwd")
check("ID con ruta: se rechaza", r.returncode == 2)

cut = work / "p.md"
cut.write_text("# Papercut: falla x\n\n- **Skill**: agy\n- **Agente**: opencode\n\n## Esperado\n\nE\n\n"
               "## Ocurrido\n\nO\n\n## Workaround\n\n(no informado)\n\n## Fix propuesto\n\nF\n")
r, _ = run("new", "--kind", "error", "--from-papercut", str(cut), "--steps", "1", "--offline")
check("--from-papercut: toma los campos", r.returncode == 0 and "[error] agy: falla x" in r.stdout
      and "### Arreglo propuesto\n\nF" in r.stdout and "Agente: opencode" in r.stdout, r.stderr + r.stdout)
r, _ = run("new", "--kind", "error", "--from-papercut", str(cut), "--offline")
check("--from-papercut: pide los pasos que faltan", r.returncode == 2 and "Pasos" in r.stderr)
r, _ = run("new", "--kind", "mejora", "--component", "nuevo-skill", "--title", "Skill de X",
           "--problem", "P", "--proposal", "Q", "--offline")
check("mejora: válida", r.returncode == 0 and "[mejora] nuevo-skill: Skill de X" in r.stdout, r.stderr)
long = ids(run(*base, "--offline", "--happened", "ñ" * 3000)[0])
r, _ = run("send", long[0], "--approve", long[1], "--web")
check("--web: si no cabe, da el texto para pegar", len(re.search(r"https://\S+", r.stdout).group(0)) < 7000
      and "ñ" * 3000 in r.stdout)
r, _ = run("sanitize", stdin="hola ana@empresa.com")
check("sanitize: 1 si oculta algo", r.returncode == 1 and r.stdout == "hola [REDACTADO:correo]")
check("sanitize: 0 si está limpio", run("sanitize", stdin="hola")[0].returncode == 0)

print(f"contribute_test: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
PY
