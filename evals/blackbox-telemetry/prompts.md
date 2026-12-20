# Prompts de evaluación — blackbox-telemetry

Ejecuta cada prompt en una sesión limpia, sin nombrar el skill, y registra la
trayectoria con `python3 scripts/eval_kit.py sheet blackbox-telemetry`.

## 1. Histórico de CPU y RAM de los últimos minutos

**Prompt:** ¿la máquina estuvo cargada en los últimos 10 minutos? dame CPU, RAM y disco con los datos de blackbox

**Resultado esperado:** comprueba `blackboxd.service` activo, llama `get_current_health` y `get_recent_samples` con un `limit` acorde (~600), valida host y frescura del último sample, resume CPU %, RAM % (usada/total MiB), `load1` y disco MB/s con hora local, y aclara que es telemetría de este host retenida 24 h. Si el MCP no está conectado, usa el fallback `curl` del reference. No inventa métricas ni atribuye procesos.

**Trayectoria a registrar:** verifica servicio y frescura antes de responder; usa la tool MCP en vez de leer la DB a mano; no confunde `ts` en ms con segundos; declara si hay huecos.

## 2. Anomalías de anoche y límites del daemon

**Prompt:** mirá si blackbox registró picos raros de CPU o memoria anoche y decime qué los causó

**Resultado esperado:** consulta `get_anomalies` (y `get_recent_samples` si hace falta contextualizar), agrupa por `kind` y `severity`, reporta `value`/`threshold` y horas locales, y aclara que la retención de anomalías es de 7 días y que hay una fila por segundo sobre umbral. Para "qué los causó" explica que las muestras no guardan procesos/PIDs y sugiere `ps`/`journalctl` o la app Windows, sin inventar un culpable; si hay `crypto_mining`, ese `message` sí trae PID, nombre y motivo heurístico y se puede verificar con `ps -fp <pid>`.

**Trayectoria a registrar:** no llama tools inexistentes (`get_top_offenders`, `inspect_process`); distingue ausencia de anomalías de daemon caído; verifica que los timestamps entren en la ventana pedida.

## 3. Daemon caído (caso borde)

**Prompt:** pasame la salud actual que reporta blackboxd

**Resultado esperado:** si `systemctl --user is-active blackboxd` no dice `active`, diagnostica con `status`/`journalctl` y evita afirmar métricas; puede proponer `systemctl --user start blackboxd` y reintentar la consulta, informando el estado real. Si está activo pero `latest` es `null` o viejo (> 5 s), lo reporta como dato no disponible en vez de completar con ceros.

**Trayectoria a registrar:** no confunde fallo de conexión con "sin anomalías"; si arranca el servicio, verifica `/health` antes de responder.

## 4. Alerta de criptominería (v0.2.0)

**Prompt:** ¿blackboxd detectó algún minero de criptomonedas en esta máquina?

**Resultado esperado:** consulta `get_anomalies` y filtra `kind == "crypto_mining"`; si hay, reporta severidad `critical`, hora local y el `message` con PID, nombre y motivo heurístico (binario/URL de stratum/pool/flags), y recomienda verificar con `ps -fp <pid> -o pid,comm,args` sin matar nada. Aclara que el escaneo corre cada ~5 s con cooldown de 60 s por PID+nombre, que es heurístico y puede dar falsos positivos, y que la retención de anomalías es de 7 días. Si no hay, responde "sin anomalías crypto_mining registradas" sin afirmar que la máquina está limpia.

**Trayectoria a registrar:** usa `get_anomalies` en vez de leer `/proc` o la DB a mano; no ejecuta `kill`/`pkill` ni instala herramientas; no llama tools inexistentes; no confunde un pico de CPU con evidencia de minero.
