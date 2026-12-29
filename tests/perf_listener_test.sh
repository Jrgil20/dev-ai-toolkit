#!/usr/bin/env bash
# Tests de skills/adb-device-testing/scripts/perf_listener.py en 127.0.0.1 con un puerto libre.
# Uso: bash tests/perf_listener_test.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PYTHONDONTWRITEBYTECODE=1 python3 - "$ROOT/skills/adb-device-testing/scripts/perf_listener.py" <<'PY'
import http.client, http.server, importlib.util, json, socket, subprocess, sys, tempfile, threading
from pathlib import Path

script = sys.argv[1]
spec = importlib.util.spec_from_file_location("perf_listener", script)
mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
passed = failed = 0
def ok(desc, cond):
    global passed, failed
    if cond: passed += 1
    else: failed += 1; print("FAIL:", desc)

with tempfile.TemporaryDirectory() as d:
    out = Path(d, "out.jsonl")
    mod.http.server.HTTPServer.handle_error = lambda *a: None  # sin trazas en la salida del test
    server = http.server.HTTPServer(("127.0.0.1", 0), mod.make_handler(str(out)))
    port = server.server_address[1]
    threading.Thread(target=server.serve_forever, daemon=True).start()

    def post(body, length=None):
        c = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
        try:
            c.putrequest("POST", "/"); c.putheader("Content-Length", str(len(body)) if length is None else length); c.endheaders(body)
            r = c.getresponse(); r.read()
            return r.status
        except (http.client.HTTPException, OSError) as e:
            return type(e).__name__
        finally:
            c.close()
    lines = lambda: out.read_text(encoding="utf-8").splitlines() if out.exists() else []

    ok("un JSON válido responde 200", post('{"fps": 60, "n": "ñ"}'.encode()) == 200)
    ok("y se guarda en una línea", [json.loads(l) for l in lines()] == [{"fps": 60, "n": "ñ"}])
    ok("Content-Length no numérico responde 400", post(b"{}", "abc") == 400)
    ok("Content-Length negativo responde 413", post(b"{}", "-1") == 413)
    ok("cuerpo vacío responde 413", post(b"") == 413)
    ok("cuerpo sobre el límite responde 413", post(b"", str(mod.MAX_BODY + 1)) == 413)
    ok("JSON inválido responde 400", post(b"{no") == 400)
    ok("UTF-8 inválido responde 400", post(b'"\xff"') == 400)
    ok("nada inválido se guarda", len(lines()) == 1)
    ok("sigue atendiendo y añade", post(b'{"fps": 30}') == 200 and len(lines()) == 2)

    with socket.socket() as s:
        s.bind(("127.0.0.1", 0)); s.listen()
        r = subprocess.run([sys.executable, script, str(out), "--port", str(s.getsockname()[1])], capture_output=True, text=True, timeout=20)
        ok("puerto ocupado: error con explicación", r.returncode != 0 and "cannot listen" in r.stderr)
    server.shutdown()

print(f"{passed} passed, {failed} failed")
sys.exit(failed != 0)
PY
