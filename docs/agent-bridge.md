# Puente bidireccional entre agentes sobre WireGuard (`agent-bridge` v0.2)

Arquitectura de red y servicio HTTP/JSON ligero en Python 3.12 (solo librería estándar) para que dos máquinas en la misma LAN (Linux y Windows) descubran sus capacidades de IA (`agy`, `opencode`, `claude`), se deleguen tareas con streaming NDJSON, se notifiquen pushes Git y se integren de forma nativa mediante un shim MCP stdio sobre un túnel WireGuard cifrado.

## Ruta rápida

1. **Enlace WireGuard punto a punto (`wg0`, subred `10.10.0.0/30`):**
   - Nodo primario (Linux): `10.10.0.1/30`, puerto UDP `51820`, único `[Peer]` con la clave pública del nodo secundario y `Endpoint = <LAN_IP_SECONDARY>:51820`.
   - Nodo secundario (Windows): `10.10.0.2/30`, puerto UDP `51820`, único `[Peer]` con la clave pública del nodo primario y `Endpoint = <LAN_IP_PRIMARY>:51820`.
   - Pasar el perfil de `wg0` en Windows a `Private` (`Set-NetConnectionProfile -InterfaceAlias wg0 -NetworkCategory Private`).
2. **SSH dedicado sobre el túnel (`10.10.0.2`):**
   - Generar un par Ed25519 exclusivo fuera de `~/.ssh` por defecto y registrar la clave pública en el nodo Windows (`C:\ProgramData\ssh\administrators_authorized_keys` si es administrador, o en el usuario estándar dedicado si se reduce privilegios).
   - Restringir la regla de firewall del puerto `22/tcp` únicamente al origen `10.10.0.1`.
3. **Despliegue de `agent-bridge` y persistencia en ambos nodos (`8765/tcp` sobre `wg0`):**
   - Copiar el paquete Python 3.12 y compartir el token Bearer mediante archivo local con permisos estrictos (`600` en Linux, ACL restringida con `icacls` en Windows).
   - Abrir el puerto `8765/tcp` solo entre `10.10.0.1` y `10.10.0.2`.
   - En Linux, habilitar unidad `systemd --user` con `loginctl enable-linger <USER>` para que sobreviva al cierre de sesión.
   - En Windows, registrar la Tarea Programada (`-AtLogOn`, `-LogonType Interactive`, con política de reinicio ante fallos) o usar NSSM si se prefiere servicio SCM.
4. **Registro del shim MCP stdio (`bridge_mcp.py`) y verificación:**
   - Registrar `bridge_mcp.py` en `agy`, `claude` y `opencode` de cada nodo para que los agentes usen las tools nativas (`peer_health`, `peer_capabilities`, `ask_agent`, `task_status`, `cancel_task`).
   - Verificar desde CLI:
     ```bash
     python3 bridge_cli.py health
     python3 bridge_cli.py peer-info
     python3 bridge_cli.py ask agy --stream --mode plan "Confirmá tu hostname y recepción por agent-bridge."
     ```

## Decisiones de arquitectura y seguridad

| Capa / Aspecto | Decisión | Justificación |
|---|---|---|
| Aislamiento de red | Túnel WireGuard `10.10.0.0/30` punto a punto | Evita confiar en IPs LAN o dispositivos arbitrarios del switch; solo caben 2 hosts con clave pública explícita. |
| Bind del servidor | Prohibido `0.0.0.0`, `::` o cadena vacía (`BridgeConfig`) | Garantiza que el puerto `8765/tcp` escuche únicamente en la interfaz privada `wg0`. |
| Autenticación HTTP | `Authorization: Bearer <token>` validado con `hmac.compare_digest` | Evita comparación vulnerable a timing y separa la identidad criptográfica de red de la autorización de API. |
| Persistencia de tareas | SQLite en modo WAL (`tasks.db`) | Sobrevive reinicios, marca tareas huérfanas previas como `interrupted` y guarda eventos Git. |
| Observabilidad | Logs NDJSON con `RotatingFileHandler` (`bridge.ndjson.log`) | Registra ciclo de vida, duración, errores y rechazos de permisos headless (`permission_denied`). |
| Confinamiento y permisos | `allowed_roots` + `--settings` temporal por tarea (`permissions.py`) | Bloquea path traversal (`../`) y alinea las reglas allow/deny de `agy` y `claude` al `cwd` de cada tarea sin `--dangerously-skip-permissions`. |
| Control de carga | Semáforo (`max_concurrent`), prioridad baja (`nice`/`BELOW_NORMAL`), token bucket (`429`) y tope `max_streams` | Protege hardware secundario con menor CPU/RAM frente a ráfagas o streaming simultáneo. |
| Interfaz para agentes | Shim MCP stdio local (`bridge_mcp.py`, patrón submit/short-wait + poll) | Elimina escapes de shell entre Linux y PowerShell y evita timeouts en tareas largas. |
| Sincronización de código | Repositorio Git bare sobre SSH en `wg0` + hook `post-receive` + worktrees (`lin/*`, `win/*`) | Evita conflictos binarios o corrupción de `.git/` (frente a Syncthing/SSHFS) y notifica pushes vía `POST /events/git`. |
| Memoria compartida (Engram) | Instancia independiente o `engram serve` detrás del túnel (nunca SQLite por SMB/SSHFS) | SQLite compartido en red corrompe datos; usar API HTTP dedicada o sincronización explícita cuando el binario lo soporte. |

## Endpoints, MCP y CLI

| Recurso / Herramienta | Tipo | Descripción |
|---|---|---|
| `/health` | `GET` | Estado, `protocol_version: "0.2"`, `uptime_seconds`, tareas activas/encoladas y capacidad. |
| `/capabilities` | `GET` | Sistema operativo, Python, CPU, RAM total/libre, disco y versiones de `agy`, `opencode` y `claude`. |
| `/tasks` | `POST` | Encola una tarea (`agent`, `prompt`, `cwd`, `mode`, `model`, `timeout_seconds`, `wait`, `stream`). |
| `/tasks` | `GET` | Lista reciente de tareas persistidas en SQLite. |
| `/tasks/<task_id>` | `GET` | Estado, salida y metadatos de una tarea. |
| `/tasks/<task_id>/events?since=<seq>` | `GET` | Replay desde ring buffer + streaming NDJSON chunked en vivo (heartbeat cada 15s). |
| `/tasks/<task_id>/cancel` | `POST` | Cancela una tarea en cola o termina su subproceso activo (`200` / `404` / `409`). |
| `/events/git` | `POST` / `GET` | Registra y consulta notificaciones de pushes desde hooks `post-receive` de repos bare. |
| `bridge_mcp.py` | MCP stdio | Expone `peer_health`, `peer_capabilities`, `ask_agent`, `task_status` y `cancel_task`. |
| `bridge_cli.py` | CLI | Subcomandos `health`, `peer-info`, `ask [--stream]`, `task <id>` y `cancel <id>`. |

## Hallazgos verificados (Linux ↔ Windows)

1. **OpenSSH en Windows termina hijos de `Start-Process`:** al cerrar la sesión SSH, el Job Object de OpenSSH mata procesos iniciados con `Start-Process`. Solución: registrar una tarea en el Programador de Tareas (`Register-ScheduledTask` con `-LogonType Interactive`, sin límite de ejecución y con reinicios automáticos) o servicio con NSSM.
2. **Linux `systemd --user` requiere linger:** sin `loginctl enable-linger <USER>`, systemd cierra el servicio de usuario al terminar la última sesión; además el `PATH` del servicio debe incluir explícitamente las rutas de binarios locales (`~/.local/bin`, `~/.opencode/bin`).
3. **Perfil de red de `wg0` en Windows:** la interfaz WireGuard suele clasificarse como `Public`; moverla a `Private` simplifica el firewall, manteniendo reglas acotadas por `LocalAddress` y `RemoteAddress` del túnel.
4. **Claves SSH para administradores en Windows:** OpenSSH lee `C:\ProgramData\ssh\administrators_authorized_keys` (UTF-8 sin BOM, ACL `SYSTEM` y `Administrators` únicamente). Para reducir el radio de impacto en operaciones autónomas, se recomienda migrar la cuenta de ejecución remota a un usuario Windows estándar dedicado.
5. **Sintaxis y permisos headless de `agy`:** `--print=<prompt>` debe ir unido con `=`, y en PowerShell las reglas de comando requieren patrones `command(regex:...)` en `settings.json`; pasar `--settings` por tarea desde `permissions.py` evita editar reglas globales o abrir permisos irrestrictos.
6. **Comillas en comandos remotos sobre SSH → PowerShell:** `sshd` en Windows recorta comillas dobles sin escapar al invocar `powershell.exe`; el shim MCP evita ese paso enviando el prompt vía JSON HTTP.
7. **Diferencias entre versiones de `opencode`:** las versiones `2.4.3` y `2.4.4` muestran diferencias al registrar servidores MCP (`mcp.<name>` vs `mcp.servers.<name>` vía `opencode mcp add --global`); conviene alinear versiones en ambos nodos.

## Lista de verificación

- [ ] `wg show` reporta `latest handshake` reciente en ambos nodos y `ping` responde entre `10.10.0.1` y `10.10.0.2`.
- [ ] `systemd --user` en Linux (`Linger=yes`) y `AgentBridgeServer` en Windows mantienen ambos daemons activos fuera de sesión.
- [ ] `bridge_cli.py health` y `peer-info` responden `200 OK` (`protocol_version: "0.2"`) en ambas direcciones.
- [ ] `bridge_cli.py ask agy --stream --mode plan` devuelve salida por streaming NDJSON desde el par.
- [ ] `bridge_mcp.py` responde `initialize`, `tools/list` y `tools/call(peer_health)` por stdio sin contaminar `stdout`.
- [ ] La suite de pruebas unitarias e integración pasa completa en ambos sistemas operativos.
