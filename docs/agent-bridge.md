# Puente bidireccional entre agentes sobre WireGuard (`agent-bridge`)

Arquitectura de red y servicio HTTP/JSON ligero en Python 3.12 (solo librería estándar) para que dos máquinas en la misma LAN (Linux y Windows) descubran sus capacidades de IA (`agy`, `opencode`, `claude`) y se deleguen tareas de forma bidireccional, cifrada y restringida exclusivamente entre sí.

## Ruta rápida

1. **Enlace WireGuard punto a punto (`wg0`, subred `10.10.0.0/30`):**
   - Nodo primario (Linux): `10.10.0.1/30`, puerto UDP `51820`, único `[Peer]` con la clave pública del nodo secundario y `Endpoint = <LAN_IP_SECONDARY>:51820`.
   - Nodo secundario (Windows): `10.10.0.2/30`, puerto UDP `51820`, único `[Peer]` con la clave pública del nodo primario y `Endpoint = <LAN_IP_PRIMARY>:51820`.
2. **SSH dedicado sobre el túnel (`10.10.0.2`):**
   - Generar un par Ed25519 exclusivo fuera de `~/.ssh` por defecto y registrar la clave pública en el nodo Windows (`C:\ProgramData\ssh\administrators_authorized_keys` si el usuario es administrador).
   - Restringir la regla de firewall del puerto `22/tcp` únicamente al origen `10.10.0.1`.
3. **Despliegue de `agent-bridge` en ambos nodos (`8765/tcp` sobre `wg0`):**
   - Copiar el paquete Python 3.12 y compartir el token Bearer mediante archivo local con permisos estrictos (`600` en Linux, ACL restringida con `icacls` en Windows).
   - Abrir el puerto `8765/tcp` solo entre `10.10.0.1` y `10.10.0.2` (en `ufw` con `in on wg0`, y en Windows Firewall con `LocalAddress`/`RemoteAddress` explícitos).
   - Arrancar el daemon en ambos nodos (en Windows vía Task Scheduler con `-AtLogOn` y `-LogonType Interactive`).
4. **Verificación bidireccional:**
   ```bash
   python3 bridge_cli.py peer-info
   python3 bridge_cli.py ask agy "Confirmá tu hostname y recepción por agent-bridge." --mode plan
   ```

## Decisiones de arquitectura y seguridad

| Capa / Aspecto | Decisión | Justificación |
|---|---|---|
| Aislamiento de red | Túnel WireGuard `10.10.0.0/30` punto a punto | Evita confiar en IPs LAN o dispositivos arbitrarios del switch; solo caben 2 hosts con clave pública explícita. |
| Bind del servidor | Prohibido `0.0.0.0`, `::` o cadena vacía (`BridgeConfig`) | Garantiza que el puerto `8765/tcp` escuche únicamente en la interfaz privada `wg0`. |
| Autenticación HTTP | `Authorization: Bearer <token>` validado con `hmac.compare_digest` | Evita comparación vulnerable a timing y separa la identidad criptográfica de red de la autorización de API. |
| Confinamiento de trabajo | `resolve_allowed_cwd` valida `cwd` contra `allowed_roots` | Impide path traversal (`../`) fuera de los directorios de trabajo autorizados. |
| Control de carga | Semáforo (`max_concurrent`: `2` en primario, `1` en secundario) + timeout | Protege hardware secundario con menor CPU/RAM (p. ej. 4 núcleos) frente a tareas simultáneas. |
| Dependencias | Python 3.12 stdlib pura (`ThreadingHTTPServer`, `urllib.request`) | Mismo código en Linux y Windows sin entornos virtuales ni paquetes externos. |

## Endpoints y CLI

| Recurso / Comando | Método | Descripción |
|---|---|---|
| `/health` | `GET` | Estado del nodo, nombre configurado y tareas activas. |
| `/capabilities` | `GET` | Sistema operativo, Python, CPU, RAM total/libre, disco y versiones de `agy`, `opencode` y `claude`. |
| `/tasks` | `POST` | Encola y ejecuta una tarea (`agent`, `prompt`, `cwd`, `mode`, `model`, `timeout_seconds`, `wait`). |
| `/tasks` | `GET` | Lista reciente de tareas (historial acotado en memoria). |
| `/tasks/<task_id>` | `GET` | Estado y salida (`stdout`, `stderr`, `exit_code`, `duration_ms`) de una tarea. |
| `bridge_cli.py peer-info` | CLI | Consulta `/capabilities` del nodo par configurado en `peer_url`. |
| `bridge_cli.py ask <agent> "<prompt>"` | CLI | Envía una tarea al par, espera o hace polling si responde `202` y devuelve el código de salida remoto. |

## Hallazgos verificados (Linux ↔ Windows)

1. **OpenSSH en Windows termina hijos de `Start-Process`:** al cerrar la sesión SSH, el Job Object de OpenSSH mata procesos iniciados con `Start-Process`. Solución: registrar una tarea en el Programador de Tareas (`Register-ScheduledTask` con `-LogonType Interactive` y sin límite de ejecución) y lanzarla con `Start-ScheduledTask`.
2. **Perfil de red de `wg0` en Windows:** la interfaz WireGuard suele clasificarse como `Public`; cualquier regla de firewall entrante debe contemplar ese perfil (o usar `Profile Any`) y acotarse con `LocalAddress` y `RemoteAddress` del túnel.
3. **Claves SSH para administradores en Windows:** OpenSSH lee `C:\ProgramData\ssh\administrators_authorized_keys` (UTF-8 sin BOM) y exige ACL estrictas (`SYSTEM` y `Administrators` únicamente, sin herencia).
4. **Sintaxis de `agy --print`:** `--print` toma su argumento de forma estricta (`--print=<prompt>`). Pasarlo separado antes de otro flag hace que `--print` consuma el flag siguiente como prompt.
5. **Permisos headless en `agy`:** en modo no interactivo (`--mode plan`), `agy` rechaza automáticamente llamadas a herramientas `command` si no están permitidas explícitamente en `settings.json` o mediante el flag correspondiente.
6. **Comillas en comandos remotos sobre SSH → PowerShell:** `sshd` en Windows recorta comillas dobles sin escapar al invocar `powershell.exe`; escapar las comillas internas (`\"`) o usar archivos temporales vía `scp` evita errores de sintaxis.

## Lista de verificación

- [ ] `wg show` reporta `latest handshake` reciente en ambos nodos y `ping` responde entre `10.10.0.1` y `10.10.0.2`.
- [ ] `ssh -i <dedicated_key> -o IdentitiesOnly=yes <USER>@10.10.0.2` autentica sin contraseña.
- [ ] Ambos servidores escuchan únicamente en su IP de `wg0` (`10.10.0.1:8765` y `10.10.0.2:8765`).
- [ ] `bridge_cli.py peer-info` responde `200 OK` en ambas direcciones.
- [ ] `bridge_cli.py ask agy "..." --mode plan` devuelve salida real del agente remoto.

## Próximos pasos

- Configurar servicio `systemd --user` en el nodo Linux para persistencia automática tras reinicios.
- Definir la estrategia de sincronización de repositorios entre ambos nodos (Git sobre el túnel vs. carpeta sincronizada) antes de delegar ediciones concurrentes.
- Restringir RDP (`3389/tcp`) en Windows únicamente al origen `10.10.0.1` si aún acepta conexiones desde la LAN.
- Exponer `bridge_cli.py` como skill o servidor MCP ligero para invocación nativa desde los agentes.
