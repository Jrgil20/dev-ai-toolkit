# `blackboxd` en Linux — operación y referencia

Leer solo cuando haga falta el fallback HTTP, operar el servicio o actualizar el binario.

## Instalación aplicada (Pop!_OS 24.04, usuario)

- Binario: `~/.local/bin/blackboxd` (release, 2.8 MB, sha256 `6a76cc7dcb707fca9a88b985af07478d4c9d5206fb63b147c5ed05e6864cda42`, compilado del commit `3f04f14` de `Jrgil20/blackbox:fix/blackboxd-anomalies`, PR #1).
- Servicio systemd de usuario: `~/.config/systemd/user/blackboxd.service` (`active`/`enabled`, `WantedBy=default.target`; el usuario tiene `Linger=yes`, así que arranca sin login).
- DB: `~/.local/share/blackbox/blackboxd.db` (SQLite WAL, `synchronous=FULL`).
- MCP: `http://127.0.0.1:47821/mcp` (bind exclusivo a loopback).
- Registro MCP aplicado: OpenCode (`mcp.servers.blackbox`, tipo `remote`, URL local) y Claude Code (`--scope user`, servidor `blackbox`).

Unidad instalada (resumen): `Environment="BLACKBOX_DB=%h/.local/share/blackbox/blackboxd.db"`,
`Environment="BLACKBOX_MCP_PORT=47821"`, `ExecStart=%h/.local/bin/blackboxd`,
`Restart=on-failure`, `RestartSec=3`, `MemoryMax=64M`, `NoNewPrivileges=yes`.
No usar la unidad upstream `blackboxd/blackboxd.service`: corre como root, sin `HOME` ni `BLACKBOX_DB` (termina escribiendo en `./.local/share/...`).

## Operación

```bash
systemctl --user status blackboxd.service --no-pager -l
bash -c 'echo "active=$(systemctl --user is-active blackboxd)"; curl -fsS http://127.0.0.1:47821/health'
journalctl --user -u blackboxd -n 20 --no-pager
systemctl --user restart blackboxd.service
```

Esperado: `active`, `/health` → `{"status":"ok","service":"blackboxd","host":"..."}`, RSS ≈ 5 MB y 2 hilos.

## Endpoints HTTP

| Método | Ruta | Uso |
|---|---|---|
| GET | `/health` | Liveness: `{"status":"ok","service":"blackboxd","host":"..."}` |
| GET | `/status` | `{host, latest}` (último sample o `null`) |
| POST | `/mcp` | JSON-RPC 2.0 MCP (solo loopback) |

Límites del parser HTTP: headers ≤ 16 KiB (431), pedido total ≤ 1 MiB (413), `Transfer-Encoding: chunked` rechazado (501), cuerpo truncado → 400. Notificaciones JSON-RPC (sin `id`) → 202 vacío; arrays/batches → 400; tool desconocido → `-32602`; método desconocido → `-32601`.

## Tools MCP (3, solo lectura)

| Tool | Argumentos | Devuelve |
|---|---|---|
| `get_current_health` | — | `{host, latest}` |
| `get_recent_samples` | `limit` 1–3600 (default 60) | `{host, samples[]}` cronológico ascendente |
| `get_anomalies` | `limit` 1–200 (default 20) | `{host, anomalies[]}` |

Campos de muestra: `ts` (ms), `cpuPct`, `ramPct`, `ramUsedMb`, `ramTotalMb`, `load1`, `diskReadMbS`, `diskWriteMbS`.
Anomalías: `ram_pressure` si `ramPct ≥ 90`, `cpu_spike` si `cpuPct ≥ 90`; `warning` 90–94.9, `critical` ≥ 95; una fila por segundo sobre el umbral.

## Fallback HTTP (sin MCP en la sesión)

```bash
# initialize / ping / tools/list
curl -fsS -X POST http://127.0.0.1:47821/mcp -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' | jq -r '.result.tools[].name'

# último estado
curl -fsS -X POST http://127.0.0.1:47821/mcp -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"get_current_health"}}' \
  | jq -r '.result.content[0].text' | jq .

# últimas N muestras
curl -fsS -X POST http://127.0.0.1:47821/mcp -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_recent_samples","arguments":{"limit":10}}}' \
  | jq -r '.result.content[0].text' | jq .

# anomalías
curl -fsS -X POST http://127.0.0.1:47821/mcp -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"get_anomalies","arguments":{"limit":20}}}' \
  | jq -r '.result.content[0].text' | jq .
```

Éxito: HTTP 200 y JSON-RPC con `result.content[0].text` (un string JSON que se vuelve a parsear con `jq`).

## Configuración y DB

- `BLACKBOX_DB`: ruta de la DB (la unidad la fija en `~/.local/share/blackbox/blackboxd.db`).
- `BLACKBOX_MCP_PORT`: puerto loopback (default 47821).
- `BLACKBOX_HUB_URL` + `BLACKBOX_HUB_TOKEN`: opcionales para push a un Fleet Hub propio; sin token o con CR/LF no hace push. Push de heartbeat cada 10 ticks y un POST por cada anomalía (1/s mientras dura el pico) — no configurar contra un hub sin tenerlo en cuenta.
- Retención: muestras 24 h; anomalías 7 días (prune cada 300 ticks, `samples` y `anomalies` por separado).
- Muestreo: 1 Hz con `Instant` (sin drift); cada muestra se inserta con `synchronous=FULL`.

Ver la DB en solo lectura si hace falta (no escribir a mano):

```bash
python3 - <<'PY'
import sqlite3, os
p = os.path.expanduser('~/.local/share/blackbox/blackboxd.db')
c = sqlite3.connect(f'file:{p}?mode=ro', uri=True)
print('samples:', c.execute('select count(*) from samples').fetchone()[0],
      'anomalies:', c.execute('select count(*) from anomalies').fetchone()[0])
PY
```

## Registro MCP en clientes

```bash
# OpenCode (remoto streamable HTTP, global)
opencode mcp add --global --url http://127.0.0.1:47821/mcp blackbox

# Claude Code (scope usuario)
claude mcp add --scope user --transport http blackbox http://127.0.0.1:47821/mcp
```

Hermes (si está instalado): bloque `mcp_servers.blackbox.url: http://127.0.0.1:47821/mcp` en `~/.hermes/config.yaml`.
La configuración MCP vive en cada cliente, no dentro de este skill.

## Actualización y procedencia

- Procedencia: fork `Jrgil20/blackbox`, rama `fix/blackboxd-anomalies` (commit `3f04f14`, PR #1 abierto contra `GdCastellano/blackbox:main`). El `main` upstream no compila en `parse_meminfo` (E0689) y borra todas las anomalías cada 5 min; no usarlo sin el fix.
- Recompilar desde una copia limpia: `cd blackboxd && cargo test --release && cargo build --release`; esperado 8 tests OK y binario release. Instalar con `install -Dm755 target/release/blackboxd ~/.local/bin/blackboxd` y `systemctl --user restart blackboxd.service`.
- Cuando el PR #1 se mergee y/o se publique un release Linux, actualizar la rama/asset upstream y recalcular el sha256; ajustar `updated` de este skill.
- El hub (`hub/`, PR #2 de `Jrgil20`) es opcional y se despliega aparte en Cloudflare Workers + D1; no es requerido para el MCP local.
