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

# --- Empty, null and punctuation-only replies count over the total; formats; --help
python3 - "$WORK" <<'PY'
import json, sys
from pathlib import Path
w = Path(sys.argv[1])
varied = [f"{a}{i} respuesta distinta con detalle util" for i, a in enumerate("abcdefghijklmnopqrst" * 5)]
def alpaca(name, extra): (w / name).write_text(json.dumps([{"instruction": "i", "output": o} for o in varied + extra]))
alpaca("empty.json", [""] * 900); alpaca("null.json", [None] * 900); alpaca("dots.json", ["..."] * 900)
alpaca("blank.json", [" \n\t"] * 900); alpaca("underscores.json", ["___"] * 20); alpaca("emoji.json", ["\U0001f44d"] * 900)
alpaca("few_empty.json", [""] * 5); alpaca("six_empty.json", [""] * 7)
alpaca("all_ok.json", [])
(w / "all_empty.json").write_text(json.dumps([{"output": ""}] * 200))
(w / "accents.json").write_text(json.dumps([{"output": o} for o in varied + ["Está listo compa ya", "esta listo compa si"] * 10]))
(w / "accented_short.json").write_text(json.dumps([{"output": o} for o in varied + [f"x{i} día" for i in range(120)]]))
def turns(key, role, text, who):
    return [{key: [{role: "user", text: "hola"}] + ([{role: who, text: o}] if o != "MISSING" else [])} for o in varied]
(w / "sharegpt.json").write_text(json.dumps(turns("conversations", "from", "value", "gpt")))
(w / "openai.json").write_text(json.dumps(turns("messages", "role", "content", "assistant")))
(w / "sharegpt_null.json").write_text(json.dumps(turns("conversations", "from", "value", "gpt") + [{"conversations": [{"from": "gpt", "value": None}]}] * 900))
(w / "no_reply.json").write_text(json.dumps(turns("messages", "role", "content", "assistant") + [{"messages": [{"role": "user", "content": "x"}]}] * 900))
(w / "unknown.json").write_text(json.dumps([{"texto": o} for o in varied]))
PY
audit() { AOUT="$(python3 "$AUDIT" --dataset "$WORK/$1.json" "${@:2}" 2>&1)"; ARC=$?; [[ "$AOUT" != *Traceback* ]] || ARC=traceback; }
for d in empty null dots blank emoji sharegpt_null no_reply; do
  audit "$d"; check "90% useless replies fail: $d" test "$ARC" = 2
done
for d in all_ok few_empty sharegpt openai; do audit "$d"; check "valid dataset passes: $d" test "$ARC" = 0; done
audit all_empty; check "a dataset with no text at all cannot be audited" test "$ARC" = 1
audit underscores; check "underscores are punctuation (exit 2 for empties)" grep -q "are empty" <<<"$AOUT"
audit six_empty; check "just over the 5% empty limit fails" test "$ARC" = 2
audit six_empty --max-empty-pct 10; check "--max-empty-pct is honoured" test "$ARC" = 0
audit empty --max-empty-pct 100; check "useful share is measured over the total" test "$ARC" = 2
audit accents; check "accents do not hide a repeated prefix" test "$ARC" = 2
audit accented_short; check "an accent does not split a word in two" test "$ARC" = 2
audit unknown; check "unknown format is named, not a traceback" test "$ARC" = 1
check "unknown format explains what it expects" grep -q 'unsupported format' <<<"$AOUT"
audit empty --min-useful-pct nan --max-empty-pct nan; check "NaN thresholds are rejected" test "$ARC" = 2
check "NaN is an argument error" grep -q 'between 0 and 100' <<<"$AOUT"
HOUT="$(python3 "$AUDIT" --help 2>&1)"; check "--help works" test "$?" -eq 0
check "--help shows the thresholds" grep -q 'default: 50.0%' <<<"$HOUT"

python3 "$AUDIT" --dataset "$WORK/varied.json" >/dev/null 2>&1; check "varied dataset passes" test "$?" -eq 0
python3 "$AUDIT" --dataset "$WORK/collapse.json" >/dev/null 2>&1; rc=$?
check "collapsed dataset fails (exit 2)" test "$rc" -eq 2
python3 "$AUDIT" --dataset "$WORK/short.json" >/dev/null 2>&1; rc=$?
check "degenerate short outputs fail (exit 2)" test "$rc" -eq 2

cat > "$WORK/stub_server.py" <<'PY'
import json, os, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
port_file, mode = sys.argv[1:]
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
        reply = {"choices": [{"message": {"content": None if mode == "null" else txt}}]}
        if mode == "nochoices": reply = {"error": "x"}
        if mode == "emptychoices": reply = {"choices": []}
        body = json.dumps(reply).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
server = HTTPServer(("127.0.0.1", 0), H)
with open(port_file + ".n", "w") as f: f.write(str(server.server_address[1]))
os.rename(port_file + ".n", port_file)
server.serve_forever()
PY

# health MODE ARGS...: starts the stub on a free port, waits until it publishes it and runs the healthcheck.
health() {
  local mode="$1" i; shift
  rm -f "$WORK/port"
  python3 "$WORK/stub_server.py" "$WORK/port" "$mode" & SERVER_PID=$!
  for i in $(seq 1 200); do [[ -s "$WORK/port" ]] && break; sleep 0.05; done
  [[ -s "$WORK/port" ]] || { echo "FAIL: stub server did not start"; exit 1; }
  HOUT="$(python3 "$HEALTH" --url "http://127.0.0.1:$(cat "$WORK/port")/v1/chat/completions" --model test-model "$@" 2>&1)"; HRC=$?
  [[ "$HOUT" != *Traceback* ]] || HRC=traceback
  kill "$SERVER_PID" 2>/dev/null; wait "$SERVER_PID" 2>/dev/null; SERVER_PID=""
}
health varied; check "healthcheck passes on varied answers" test "$HRC" = 0
health identical; check "healthcheck fails on identical answers" test "$HRC" = 3
# Low speed threshold must be enforced (server answers quickly, threshold absurdly high).
health varied --min-speed 1000000; check "healthcheck fails below --min-speed" test "$HRC" = 3
health null; check "null content is an empty answer, not a traceback" test "$HRC" = 2
health nochoices; check "a reply without choices is a clear failure" test "$HRC" = 1
health emptychoices; check "a reply with empty choices is a clear failure" test "$HRC" = 1

echo "$passed passed, $failed failed"
(( failed == 0 ))
