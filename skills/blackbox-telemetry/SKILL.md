---
name: blackbox-telemetry
description: "Trigger: consultar la telemetría local de esta máquina o VPS con BlackBox/blackboxd (CPU, RAM, load, disco a 1 Hz), ver el histórico reciente, anomalías registradas (incluido crypto_mining), salud del vuelo o usar el MCP blackbox. Usar cuando el usuario pregunte qué pasó en la máquina hace unos minutos, pida el histórico de consumo o quiera diagnosticar picos con datos locales. No usar para sensores térmicos/baterías, atribución general por proceso ni alertas de Hermes (eso es solo app Windows)."
metadata:
  added: "2026-12-19"
  updated: "2026-12-20"
  review-by: "2027-06-20"
  volatility: "tooling"
  status: "active"
  lang: "es"
  origin: "own"
---

# Telemetría BlackBox (`blackboxd`)

## Contrato de activación

Usar cuando haya que leer la salud o el histórico local de **este** host (u otro con `blackboxd`): CPU %, RAM %, RAM usada/total, `load1` y throughput de disco a 1 Hz, más anomalías `cpu_spike`, `ram_pressure` y `crypto_mining` (desde v0.2.0).
El daemon expone MCP en `http://127.0.0.1:47821/mcp` (solo loopback) con tres tools de lectura: `get_current_health`, `get_recent_samples`, `get_anomalies`.

## Reglas duras

- Solo lectura: no modificar la DB, no matar procesos y no tocar umbrales ni el servicio salvo pedido explícito.
- Son datos de **este** host: verificar que `host` coincida con el esperado; no confundirlos con el Fleet Hub (Cloudflare) ni con otro equipo.
- Preferir las tools MCP del servidor `blackbox` (`get_current_health`, etc.); si no están conectadas en la sesión, usar el fallback HTTP de `references/linux-daemon.md`.
- `ts` y `last sample` están en milisegundos Unix; convertir a hora local al reportar.

## Pasos

1. `systemctl --user is-active blackboxd.service` → debe imprimir `active`. Si no, ir a Recuperación.
2. `get_current_health` → `{host, latest}`; comprobar `latest` no nulo y con antigüedad ≤ 5 s. `latest` puede ser `null` solo en el primer segundo tras arrancar.
3. `get_recent_samples {limit}` (entero 1–3600; default 60 ≈ 1 min) → muestras **cronológicas ascendentes**; usar solo la ventana necesaria.
4. `get_anomalies {limit}` (entero 1–200; default 20) → filas con `kind`, `severity`, `value`, `threshold` y `message`.
   - `cpu_spike` (`cpuPct ≥ 90`) y `ram_pressure` (`ramPct ≥ 90`): `warning` 90–94.9, `critical` ≥ 95; una fila **por segundo** sobre el umbral (no hay episodios plegados): contar segundos, no picos únicos.
   - `crypto_mining`: siempre `critical`, `value` 1.0, `threshold` 0.0; el escaneo de `/proc` corre cada 5 s y aplica cooldown de 60 s por `(pid, nombre)`. El `message` trae PID, nombre del proceso y motivo heurístico (`miner binary`, `stratum url`, `mining pool host`, flags de minero); el detector es heurístico y puede dar falsos positivos.
5. Contrastar con el sistema solo si el usuario lo pide: `vmstat 1 5`, `sensors`, `ps`/`top` y `journalctl` cubren proceso, temperatura y logs que BlackBox no guarda. Ante `crypto_mining`, verificar con `ps -fp <pid> -o pid,comm,args` (solo lectura) sin matar procesos.
6. Reportar con el Contrato de salida.

## Contrato de salida

- Host, hora local del último sample, CPU %, RAM % (usada/total MiB), `load1` y disco (MB/s lectura/escritura).
- Anomalías: cantidad por `kind` y `severity` en la ventana consultada; si no hay, "sin anomalías registradas". Si hay `crypto_mining`, incluir PID, nombre y motivo del `message`.
- Estado del servicio si influye en la respuesta (caído, dato viejo, MCP no conectado).
- Declarar límites cuando importen: muestras retenidas 24 h, anomalías 7 días, detección de mineros heurística cada 5 s con cooldown de 60 s, sin atribución general por proceso ni sensores.

## Recuperación de errores

- `is-active` no dice `active`: `systemctl --user status blackboxd.service --no-pager -l` y `journalctl --user -u blackboxd -n 20 --no-pager`; no inventar métricas.
- `connection refused` en `127.0.0.1:47821`: el daemon no corre; recién ahí `systemctl --user start blackboxd.service` y verificar `/health`.
- El servidor MCP `blackbox` no aparece en la sesión: usar el fallback `curl` de `references/linux-daemon.md`; en clientes MCP puede quedar `pending` unos segundos tras arrancar.
- `latest` viejo (> 5 s) o `null` persistente: revisar el servicio y reportar el hueco sin rellenar con valores supuestos.
- `error.code -32602`: tool o argumento inválido; usar los tres nombres y límites enteros de los pasos 2–4. `-32601`: método inexistente.

## Cuándo no usar

- No usar para térmicas, ventiladores, batería, Event Log, post-mortem, forense de procesos, reglas aprendidas ni alertas Hermes/Telegram: esas funciones viven solo en la app Windows, no en `blackboxd`.
- No usar para atribución general por proceso ni "quién causó el pico" de CPU/RAM: las muestras no guardan PIDs, nombres ni cmdline. La única excepción es la anomalía `crypto_mining`, que registra PID, nombre y motivo heurístico del match.
- No usar para monitoreo remoto de flota: el hub (`hub/`) y su MCP son otro sistema.
- No usar como histórico largo (semanas): la retención es de 24 h para muestras y 7 días para anomalías.

## Referencias

- `references/linux-daemon.md`: endpoints, ejemplos `curl`, DB SQLite, instalación/actualización, procedencia del binario y registro MCP en los clientes.
