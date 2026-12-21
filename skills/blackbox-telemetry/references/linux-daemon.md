# `blackboxd` en Linux — operación y referencia

Leer solo cuando haga falta el fallback HTTP, operar el servicio o actualizar el binario.

## Instalación aplicada (Pop!_OS 24.04, usuario)

- Binario: `~/.local/bin/blackboxd` v0.2.0 (release, 2.8 MB, sha256 `471590699b19196e9100ff926544e55c80c38c682de8fcbff19cc5e72c3f1daa`, compilado limpio de `GdCastellano/blackbox` `main` `a387a0a`, tag `v0.2.0`, 15 tests OK).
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
Anomalías: `ram_pressure` si `ramPct ≥ 90`, `cpu_spike` si `cpuPct ≥ 90`; `warning` 90–94.9, `critical` ≥ 95; una fila por segundo sobre el umbral. Desde v0.2.0 existe además `crypto_mining`: severidad `critical`, `value` 1.0, `threshold` 0.0; escaneo heurístico de `/proc` cada 5 s (cooldown 60 s por `pid+nombre`) que matchea binarios de mineros conocidos (`xmrig`, `cpuminer`, `minerd`, etc.), URLs `stratum://`, hosts de pools conocidos y flags como `--randomx`, `--stratum`, `--donate-level` o `--algo`/`--coin` con `-o`/`--url`/`--pool`; el `message` es `Crypto miner detected: pid … (nombre) matched <motivo>`. Puede dar falsos positivos; verificar con `ps -fp <pid>`.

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
- `BLACKBOX_HUB_URL` + `BLACKBOX_HUB_TOKEN`: opcionales para push a un Fleet Hub propio; sin token o con CR/LF no hace push. Push de heartbeat cada 10 ticks y un POST por cada anomalía (1/s mientras dura un pico de CPU/RAM; las de `crypto_mining` solo cuando pasa el cooldown de 60 s) — no configurar contra un hub sin tenerlo en cuenta.
- Retención: muestras 24 h; anomalías 7 días (prune cada 300 ticks, `samples` y `anomalies` por separado).
- Muestreo: 1 Hz con `Instant` (sin drift); cada muestra se inserta con `synchronous=FULL`.
- Detección de criptominería: escaneo de `/proc` cada 5 ticks (aprox. 5 s), cooldown en memoria por `(pid, nombre)` de 60 s; el binario no persiste PIDs ni cmdlines en las muestras, solo el `message` de la anomalía `crypto_mining`.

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

- Estado upstream (2026-12-20): PR #2 (`fix/hub-validation-pwa`) mergeado; PR #1 (`fix/blackboxd-anomalies`) cerrado e integrado manualmente a `main` en `a062727`/`f370793` conservando la cadencia `next_tick` y la retención de anomalías de 7 días. Release `v0.2.0` publicada (tag `v0.2.0` → `09fc3e3`; `main` `a387a0a` hace el bump a 0.2.0) solo con asset Windows `BlackBox_0.2.0_x64-setup.exe`; no hay binario Linux publicado, así que se compila de fuente.
- Fork `Jrgil20/blackbox`: `main` y tags (`v0.1.0`, `v0.2.0`) sincronizados con upstream; las ramas de los PR (`fix/blackboxd-anomalies` `3f04f14`, `fix/hub-validation-pwa` `cd8dc95`) quedan como histórico.
- Recompilar desde una copia limpia de `main` (`a387a0a`): `cd blackboxd && cargo test --release && cargo build --release`; esperado 15 tests OK y binario release v0.2.0. Instalar con `install -Dm755 target/release/blackboxd ~/.local/bin/blackboxd` y `systemctl --user restart blackboxd.service`. Verificar log `blackboxd v0.2.0` y repetir `/health`/`tools/list`.
- Cuando se publique un release Linux, actualizar asset/origen y recalcular el sha256; ajustar `updated` de este skill.
- El hub (`hub/`, PR #2 mergeado) es opcional y se despliega aparte en Cloudflare Workers + D1; no es requerido para el MCP local.
