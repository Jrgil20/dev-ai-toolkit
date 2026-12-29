#!/usr/bin/env node
// cdp.mjs — cliente mínimo del protocolo de DevTools para el Chrome de un teléfono Android.
// Requiere Node >= 22 (WebSocket global) y el túnel: `adb-phone.sh cdp` (adb forward tcp:9222 -> chrome_devtools_remote).
//
//   node cdp.mjs targets                       # pestañas abiertas
//   node cdp.mjs go <url>                      # navega la pestaña elegida a la URL (Page.navigate)
//   node cdp.mjs eval '<expresión JS>'         # evalúa en la página y imprime el resultado como JSON
//   node cdp.mjs shot <archivo.png>            # captura de la página
//   node cdp.mjs console <segundos>            # imprime console.* y excepciones durante N segundos
//   node cdp.mjs close --match <texto> | --all  # cierra las pestañas que coinciden, o todas
//
// Opciones: --port 9222  --match <texto de la URL>  --timeout 15 (segundos por respuesta)
// Sin --match se usa la primera pestaña de tipo page, salvo en `close`, que exige --match o --all.
// Sale 1 si la pestaña no responde a tiempo, se corta la conexión o el teléfono rechaza la orden.
import { writeFileSync } from "node:fs";

if (typeof WebSocket === "undefined") {
  console.error("cdp.mjs necesita Node >= 22 (WebSocket global).");
  process.exit(2);
}

// `cdp.mjs ... | head -1` cierra la tubería: terminar en silencio en vez de soltar un EPIPE.
process.stdout.on("error", (e) => { if (e.code === "EPIPE") process.exit(0); throw e; });

const argv = process.argv.slice(2);
const opt = (name, fallback) => {
  const i = argv.indexOf(`--${name}`);
  if (i < 0) return fallback;
  const [, v] = argv.splice(i, 2);
  if (!v || v.startsWith("--")) { console.error(`cdp: --${name} necesita un valor`); process.exit(2); }
  return v;
};
const flag = (name) => { const i = argv.indexOf(`--${name}`); if (i >= 0) argv.splice(i, 1); return i >= 0; };
const port = opt("port", "9222");
const match = opt("match", "");
const all = flag("all");
const limit = Number(opt("timeout", "15")) * 1000;
if (!(limit > 0 && limit <= 2 ** 31 - 1)) { console.error("cdp: --timeout debe ser un número de segundos mayor que 0"); process.exit(2); }
const [cmd, ...rest] = argv;
const base = `http://127.0.0.1:${port}`;

async function json(path, init) {
  const r = await fetch(`${base}${path}`, { signal: AbortSignal.timeout(limit), ...init });
  if (!r.ok) throw new Error(`${path}: HTTP ${r.status}`);
  return r.json();
}

async function pageTargets() {
  const targets = await json("/json");
  return targets.filter((t) => t.type === "page" && t.url.includes(match));
}

// Rechaza si `promise` no termina dentro del límite.
function within(promise, what) {
  let timer;
  const late = new Promise((_, rej) => { timer = setTimeout(() => rej(new Error(`${what}: sin respuesta en ${limit / 1000} s`)), limit); });
  return Promise.race([promise, late]).finally(() => clearTimeout(timer));
}

async function connect(target) {
  const ws = new WebSocket(target.webSocketDebuggerUrl);
  let id = 0;
  const pending = new Map();
  const listeners = [];
  let fail;
  const lost = new Promise((_, rej) => { fail = rej; }); // se rechaza cuando se pierde la conexión
  lost.catch(() => {});
  const drop = () => {
    const e = new Error("se cortó la conexión con la pestaña");
    fail(e);
    for (const p of pending.values()) p.rej(e);
    pending.clear();
  };
  await within(new Promise((res, rej) => { ws.onopen = res; ws.onclose = ws.onerror = () => rej(new Error("no se pudo abrir el WebSocket de la pestaña")); }), "conexión");
  ws.onclose = drop;
  ws.onerror = drop;
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id && pending.has(d.id)) {
      const p = pending.get(d.id);
      pending.delete(d.id);
      d.error ? p.rej(new Error(d.error.message)) : p.res(d.result);
    } else if (d.method) listeners.forEach((l) => l(d));
  };
  const send = (method, params = {}) => within(new Promise((res, rej) => {
    if (ws.readyState !== WebSocket.OPEN) return rej(new Error("se cortó la conexión con la pestaña"));
    const i = ++id;
    pending.set(i, { res, rej });
    ws.send(JSON.stringify({ id: i, method, params }));
  }), method);
  return { send, lost, on: (l) => listeners.push(l), close: () => { ws.onclose = ws.onerror = null; ws.close(); } };
}

// Un argumento de console.* viene como RemoteObject: valor primitivo, o vista previa de propiedades para objetos.
function fmt(a) {
  if (a.value !== undefined) return typeof a.value === "string" ? a.value : JSON.stringify(a.value);
  if (a.preview?.properties) return `{${a.preview.properties.map((p) => `${p.name}: ${p.value}`).join(", ")}${a.preview.overflow ? ", …" : ""}}`;
  return a.description ?? a.type;
}

async function main() {
  switch (cmd) {
    case "targets": {
      for (const t of await pageTargets()) console.log(`${t.id}  ${t.url}`);
      return;
    }
    case "go": {
      // /json/new no funciona en Chrome Android (probado: 500 "Could not create new page"): se navega una pestaña existente.
      const url = rest[0];
      if (!url) throw new Error("uso: go <url>");
      const [t] = await pageTargets();
      if (!t) throw new Error("no hay pestañas: abre una con `adb-phone.sh open <url>`");
      const c = await connect(t);
      const r = await c.send("Page.navigate", { url });
      c.close();
      if (r.errorText) throw new Error(`navegación fallida: ${r.errorText}`);
      console.log(`${t.id}  -> ${url}`);
      return;
    }
    case "eval": {
      if (!rest[0]) throw new Error("uso: eval '<expresión JS>'");
      const [t] = await pageTargets();
      if (!t) throw new Error("no hay pestañas que coincidan");
      const c = await connect(t);
      const r = await c.send("Runtime.evaluate", { expression: rest[0], awaitPromise: true, returnByValue: true });
      c.close();
      if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description ?? r.exceptionDetails.text);
      console.log(JSON.stringify(r.result.value));
      return;
    }
    case "shot": {
      if (!rest[0]) throw new Error("uso: shot <archivo.png>");
      const [t] = await pageTargets();
      if (!t) throw new Error("no hay pestañas que coincidan");
      const c = await connect(t);
      const r = await c.send("Page.captureScreenshot", { format: "png" });
      c.close();
      writeFileSync(rest[0], Buffer.from(r.data, "base64"));
      console.log(`${rest[0]} (${Buffer.from(r.data, "base64").length} bytes)`);
      return;
    }
    case "console": {
      const seconds = Number(rest[0] ?? 5);
      if (!(seconds > 0)) throw new Error("uso: console <segundos>");
      const [t] = await pageTargets();
      if (!t) throw new Error("no hay pestañas que coincidan");
      const c = await connect(t);
      c.on((d) => {
        if (d.method === "Runtime.consoleAPICalled") console.log(`[${d.params.type}] ${d.params.args.map(fmt).join(" ")}`);
        if (d.method === "Runtime.exceptionThrown") console.log(`[exception] ${d.params.exceptionDetails.exception?.description ?? d.params.exceptionDetails.text}`);
      });
      await c.send("Runtime.enable");
      await Promise.race([new Promise((r) => setTimeout(r, seconds * 1000)), c.lost]);
      c.close();
      return;
    }
    case "close": {
      if (all === Boolean(match)) throw new Error("close exige --match <texto de la URL> o --all, y no ambos");
      const found = await pageTargets();
      if (!found.length) throw new Error("no hay pestañas que coincidan");
      let failed = 0;
      for (const t of found) {
        const why = await fetch(`${base}/json/close/${t.id}`, { signal: AbortSignal.timeout(limit) }).then((r) => (r.ok ? "" : `HTTP ${r.status}`), (e) => e.message);
        if (why) { failed++; console.error(`cdp: no se cerró ${t.id}: ${why}`); } else console.log(`closed ${t.id}`);
      }
      if (failed) throw new Error(`${failed} de ${found.length} pestañas no se cerraron`);
      return;
    }
    default:
      console.error("comandos: targets | go <url> | eval <js> | shot <png> | console <s> | close --match <texto>|--all   (--port, --match, --timeout)");
      process.exit(2);
  }
}

// Salir explícitamente: una pestaña que no confirma el cierre del WebSocket dejaría el proceso vivo.
main().then(() => process.exit(0)).catch((e) => { console.error(`cdp: ${e.message}`); process.exit(1); });
