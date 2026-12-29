#!/usr/bin/env bash
# Tests for skills/qlora-fine-tuning-guardrails/assets/{audit_dataset,e2e_healthcheck}.py.
# Run: bash tests/qlora_guardrails_test.sh   (no network beyond loopback; stub HTTP server)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AUDIT="$ROOT/skills/qlora-fine-tuning-guardrails/assets/audit_dataset.py"
HEALTH="$ROOT/skills/qlora-fine-tuning-guardrails/assets/e2e_healthcheck.py"
WORK="$(mktemp -d)"
SERVER_PID=""
cleanup() { [[ -n "$SERVER_PID" ]] && kill "$SERVER_PID" 2>/dev/null; rm -rf "$WORK"; }
trap cleanup EXIT

passed=0
failed=0
check() { local desc="$1"; shift; if "$@"; then passed=$((passed+1)); else failed=$((failed+1)); echo "FAIL: $desc"; fi; }

python3 - "$WORK" <<'PY'
import json, sys
from pathlib import Path
w = Path(sys.argv[1])
varied = [{"instruction": "i", "output": f"respuesta numero {i} sobre tema {i*7} con palabras distintas y variadas para mostrar variedad real"} for i in range(120)]
(w / "varied.json").write_text(json.dumps(varied))
collapse = [{"instruction": "i", "output": "Listo compa."} for _ in range(990)]
for i in range(10):
    collapse.append({"instruction": f"i{i}", "output": f"respuesta variada numero {i} con contenido distinto y suficiente longitud"})
(w / "collapse.json").write_text(json.dumps(collapse))
short = [{"instruction": "i", "output": f"ok{i} si"} for i in range(120)]
(w / "short.json").write_text(json.dumps(short))
PY

python3 "$AUDIT" --dataset "$WORK/varied.json" >/dev/null 2>&1; check "varied dataset passes" test "$?" -eq 0
python3 "$AUDIT" --dataset "$WORK/collapse.json" >/dev/null 2>&1; rc=$?
check "collapsed dataset fails (exit 2)" test "$rc" -eq 2
python3 "$AUDIT" --dataset "$WORK/short.json" >/dev/null 2>&1; rc=$?
check "degenerate short outputs fail (exit 2)" test "$rc" -eq 2

cat > "$WORK/stub_server.py" <<'PY'
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
port = int(sys.argv[1]); mode = sys.argv[2]
varied = [
    "Hola, estoy bien y listo para ayudarte con tu consulta sobre mecanica automotriz.",
    "Ese recalentamiento suele venir del radiador, el termostato o la bomba de agua; conviene revisar niveles y mangueras.",
    "Para ese sintoma compra un termostato nuevo y refrigerante adecuado; verifica primero la fuga con el motor frio.",
    "El costo ronda entre treinta y ochenta dolares segun repuesto, taller y mano de obra local.",
    "Con gusto, cualquier duda adicional me escribes y revisamos el mantenimiento preventivo.",
]
state = {"n": 0}
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_POST(self):
        n = int(self.headers.get("Content-Length", "0")); self.rfile.read(n)
        if mode == "identical":
            txt = "Listo compa, todo bien."
        else:
            txt = varied[state["n"] % len(varied)]
            state["n"] += 1
        body = json.dumps({"choices": [{"message": {"content": txt}}]}).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
HTTPServer(("127.0.0.1", port), H).serve_forever()
PY

PORT=$((18000 + (RANDOM % 1000) * 2))
python3 "$WORK/stub_server.py" "$PORT" varied & SERVER_PID=$!
sleep 0.4
python3 "$HEALTH" --url "http://127.0.0.1:$PORT/v1/chat/completions" --model test-model >/dev/null 2>&1
check "healthcheck passes on varied answers" test "$?" -eq 0
kill "$SERVER_PID" 2>/dev/null; wait "$SERVER_PID" 2>/dev/null

PORT=$((PORT + 1))
python3 "$WORK/stub_server.py" "$PORT" identical & SERVER_PID=$!
sleep 0.4
python3 "$HEALTH" --url "http://127.0.0.1:$PORT/v1/chat/completions" --model test-model >/dev/null 2>&1
check "healthcheck fails on identical answers" test "$?" -eq 3
kill "$SERVER_PID" 2>/dev/null; wait "$SERVER_PID" 2>/dev/null; SERVER_PID=""

# Low speed threshold must be enforced (server answers quickly, threshold absurdly high).
PORT=$((PORT + 1))
python3 "$WORK/stub_server.py" "$PORT" varied & SERVER_PID=$!
sleep 0.4
python3 "$HEALTH" --url "http://127.0.0.1:$PORT/v1/chat/completions" --model test-model --min-speed 1000000 >/dev/null 2>&1
check "healthcheck fails below --min-speed" test "$?" -eq 3
kill "$SERVER_PID" 2>/dev/null; wait "$SERVER_PID" 2>/dev/null; SERVER_PID=""

echo "$passed passed, $failed failed"
(( failed == 0 ))
