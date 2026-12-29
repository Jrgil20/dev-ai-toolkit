#!/usr/bin/env bash
# Tests de skills/adb-device-testing/scripts/cdp.mjs contra un DevTools falso en 127.0.0.1 (puerto libre).
# Uso: bash tests/cdp_test.sh   (necesita Node 22 o superior; si falta, lo dice y no prueba nada)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/skills/adb-device-testing/scripts/cdp.mjs"
if ! node -e 'process.exit(typeof WebSocket === "function" ? 0 : 1)' 2>/dev/null; then
  echo "SKIP: cdp_test.sh necesita Node 22 o superior; no se probó cdp.mjs"
  exit 0
fi
WORK="$(mktemp -d)"; PID=""
stop() { [[ -n "$PID" ]] && kill "$PID" 2>/dev/null && wait "$PID" 2>/dev/null; PID=""; }
trap 'stop; rm -rf "$WORK"' EXIT

passed=0; failed=0
ok() { local desc="$1"; shift; if "$@"; then passed=$((passed+1)); else failed=$((failed+1)); echo "FAIL: $desc"; fi; }

cat > "$WORK/server.mjs" <<'JS'
import http from "node:http";
import { createHash } from "node:crypto";
import { appendFileSync, renameSync, writeFileSync } from "node:fs";
const [, , dir, mode] = process.argv;
const ids = mode === "empty" ? [] : ["uno", "dos", "tres"];
const s = http.createServer((q, r) => {
  if (mode === "mutehttp") return;
  if (q.url.startsWith("/json/close/")) {
    const id = q.url.split("/").pop();
    appendFileSync(`${dir}/closed`, `${id}\n`);
    r.statusCode = mode === "close500" && id === "uno" ? 500 : 200;
    return r.end("x");
  }
  const port = s.address().port;
  r.end(JSON.stringify(ids.map((id) => ({ id, type: "page", url: `http://${id}.test/`, title: id, webSocketDebuggerUrl: `ws://127.0.0.1:${port}/${id}` }))));
});
const frame = (o) => { const b = Buffer.from(JSON.stringify(o)); return Buffer.concat([Buffer.from([0x81, b.length]), b]); }; // < 126 bytes
s.on("upgrade", (q, k) => {
  k.on("error", () => {});
  if (mode === "noupgrade") return;
  if (mode === "refuse") return k.destroy();
  const a = createHash("sha1").update(q.headers["sec-websocket-key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64");
  k.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${a}\r\n\r\n`);
  let n = 0;
  k.on("data", (d) => {
    if ((d[0] & 15) !== 1) return;
    n++;
    if (mode === "cut") return k.destroy();
    if (mode === "mute") return;
    k.write(frame(mode === "deny" ? { id: n, error: { message: "denegado" } } : { id: n, result: { result: { value: 42 } } }));
    if (mode === "cutlater") setTimeout(() => k.destroy(), 50);
  });
});
s.listen(0, "127.0.0.1", () => { writeFileSync(`${dir}/p`, String(s.address().port)); renameSync(`${dir}/p`, `${dir}/port`); });
JS

# with MODO ARGS...: arranca el servidor, espera a que publique su puerto y ejecuta cdp.mjs con un límite externo.
with() {
  local mode="$1" i; shift
  stop; rm -f "$WORK/port" "$WORK/closed"; : > "$WORK/closed"
  node "$WORK/server.mjs" "$WORK" "$mode" & PID=$!
  for i in $(seq 1 200); do [[ -s "$WORK/port" ]] && break; sleep 0.05; done
  [[ -s "$WORK/port" ]] || { echo "FAIL: el servidor falso no arrancó"; exit 1; }
  OUT="$(node "$WORK/limit.mjs" "$S" --port "$(cat "$WORK/port")" "$@" 2>&1)"; RC=$?
  CLOSED="$(tr '\n' ' ' < "$WORK/closed")"
}
# macOS no trae `timeout`: 124 si cdp.mjs sigue vivo a los 20 s.
cat > "$WORK/limit.mjs" <<'JS'
import { spawn } from "node:child_process";
const p = spawn(process.execPath, process.argv.slice(2), { stdio: "inherit" });
const t = setTimeout(() => { p.kill("SIGKILL"); process.exit(124); }, 20000);
p.on("exit", (c) => { clearTimeout(t); process.exit(c ?? 1); });
JS

with ok close;                 ok "close sin --match ni --all da error" test "$RC:$CLOSED" = "1:"
with ok close --match dos;     ok "close --match cierra solo la que coincide" test "$RC:$CLOSED" = "0:dos "
with ok close --all;           ok "close --all cierra todas" test "$RC:$CLOSED" = "0:uno dos tres "
with ok close --match "";      ok "close --match vacío no cierra nada" test "$RC:$CLOSED" = "2:"
with ok close --match --all;   ok "close --match sin valor no cierra nada" test "$RC:$CLOSED" = "2:"
with ok close --match dos --all; ok "close con --match y --all no cierra nada" test "$((RC != 0)):$CLOSED" = "1:"
with ok close --match nada;    ok "close sin coincidencias da error" test "$RC:$CLOSED" = "1:"
with close500 close --all;     ok "close con HTTP 500 da error y sigue con las demás" test "$RC:$CLOSED" = "1:uno dos tres "
ok "close con HTTP 500 no anuncia esa pestaña como cerrada" test -z "$(grep 'closed uno' <<<"$OUT")"
with ok eval '6*7';            ok "eval devuelve el valor" test "$RC:$OUT" = "0:42"
with cut eval 1;               ok "conexión cortada: error" test "$RC" -eq 1
ok "conexión cortada: lo explica" grep -q 'se cortó la conexión' <<<"$OUT"
with mute eval 1 --timeout 0.3; ok "pestaña muda: error a tiempo" test "$RC" -eq 1
ok "pestaña muda: lo explica" grep -q 'sin respuesta en 0.3 s' <<<"$OUT"
with noupgrade eval 1 --timeout 0.3; ok "WebSocket que no abre: error a tiempo" test "$RC" -eq 1
with refuse eval 1;            ok "WebSocket rechazado: error" test "$RC" -eq 1
with mutehttp targets --timeout 0.3; ok "HTTP mudo: error a tiempo" test "$RC" -eq 1
with cutlater console 15;      ok "corte durante console: error" test "$RC" -eq 1
with deny eval 1;              ok "orden rechazada: error" test "$RC" -eq 1
with empty eval 1;             ok "sin pestañas: error" test "$RC" -eq 1
with ok eval 1 --timeout x;    ok "--timeout inválido: error" test "$RC" -ne 0

echo "$passed passed, $failed failed"
(( failed == 0 ))
