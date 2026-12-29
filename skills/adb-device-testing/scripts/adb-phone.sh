#!/usr/bin/env bash
# adb-phone.sh — probar una app web local en un teléfono Android conectado por USB.
#
#   adb-phone.sh find                      # ruta de adb
#   adb-phone.sh devices                   # lista y valida el dispositivo (reinicia el servidor adb si no aparece)
#   adb-phone.sh info                      # modelo, Android, GPU/hardware, pantalla, Hz, RAM, batería
#   adb-phone.sh cdp                       # abre el túnel de DevTools si Chrome lo expone (0 = listo, 1 = no)
#   adb-phone.sh up 5173 3001 9000         # adb reverse de cada puerto + pantalla siempre encendida
#   adb-phone.sh wake                      # enciende la pantalla (rAF se pausa con la pantalla apagada); falla si hay PIN
#   adb-phone.sh open 'http://localhost:5173/?x=1&y=2' [paquete]   # abre la URL en una pestaña nueva (Chrome por defecto)
#   adb-phone.sh await FILE ANTES [SEG]    # espera a que FILE tenga más de ANTES líneas y muestra la última
#   adb-phone.sh shot captura.png          # captura de pantalla
#   adb-phone.sh stop [paquete]            # cierra la app
#   adb-phone.sh down                      # deshace solo lo que hicieron up, cdp y open; si algo falla, sale 1 y lo recuerda
#
# Varios dispositivos: exporta ANDROID_SERIAL=<serial>. Solo toca el dispositivo indicado y solo estos ajustes:
# stay_on_while_plugged_in (se guarda y se restaura en `down`) y los túneles reverse/forward que crea él mismo.
# Un túnel que ya existía se reutiliza sin apropiárselo; si el puerto apunta a otro destino, se detiene.
# Si otra herramienta sustituyó un túnel propio, `down` lo conserva y avisa.
set -euo pipefail

PKG_DEFAULT="com.android.chrome"
CDP_TARGET="localabstract:chrome_devtools_remote"

die() { echo "adb-phone: $*" >&2; exit 1; }

find_adb() {
  command -v adb 2>/dev/null && return 0
  local d
  for d in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Android/Sdk" /usr/lib/android-sdk /opt/android-sdk; do
    [[ -n "$d" && -x "$d/platform-tools/adb" ]] && { echo "$d/platform-tools/adb"; return 0; }
  done
  return 1
}

ADB="$(find_adb)" || die "no encuentro adb (PATH, ANDROID_HOME, ~/Android/Sdk). Instala platform-tools."
adb() { "$ADB" "$@"; }
sh_() { adb shell "$@" | tr -d '\r'; }

# --- Estado: un archivo por teléfono con lo que hay que deshacer, una línea `clave=valor` por elemento.
STATE=""
need_state() {
  [[ -n "$STATE" ]] && return 0
  local serial="${ANDROID_SERIAL:-}"
  [[ -n "$serial" ]] || serial="$(adb get-serialno | tr -d '\r')" || die "no pude leer el serial del teléfono."
  [[ -n "$serial" && "$serial" != "unknown" ]] || die "no pude leer el serial del teléfono."
  STATE="${TMPDIR:-/tmp}/adb-device-testing.${serial//[^A-Za-z0-9._-]/_}.state"
}
remember() { grep -qxF -- "$1" "$STATE" 2>/dev/null || printf '%s\n' "$1" >> "$STATE" || die "no pude escribir $STATE."; }

forget() {
  local rest; rest="$(grep -vxF -- "$1" "$STATE" || true)"
  if [[ -n "$rest" ]]; then printf '%s\n' "$rest" > "$STATE"; else rm -f "$STATE"; fi
}

valid_pkg() { [[ "$1" =~ ^[A-Za-z][A-Za-z0-9_.]*$ ]] || die "nombre de paquete inválido: $1"; }

# Destino actual de un puerto (vacío si no hay túnel): tunnel_target reverse|forward PUERTO
tunnel_target() {
  local list; list="$(adb "$1" --list | tr -d '\r')" || return 1
  awk -v p="tcp:$2" '$2 == p { print $3; exit }' <<<"$list"
}

# ensure_tunnel reverse|forward PUERTO DESTINO: crea el túnel y lo anota, o reutiliza el que ya apunta ahí.
ensure_tunnel() {
  local kind="$1" port="$2" want="$3" now
  now="$(tunnel_target "$kind" "$port")" || die "no pude listar los túneles $kind."
  [[ "$now" == "$want" ]] && return 0
  [[ -z "$now" ]] || die "el puerto $port ya tiene un túnel $kind hacia $now: usa otro puerto o quítalo tú."
  adb "$kind" "tcp:$port" "$want" >/dev/null || die "no pude crear el túnel $kind tcp:$port."
  remember "$kind=$port $want"
}

# drop_tunnel reverse|forward PUERTO DESTINO: retira el túnel solo si sigue apuntando a DESTINO.
# 0 = ya no existe; 1 = pendiente (no se pudo listar o retirar); 2 = otro lo sustituyó y se conserva.
drop_tunnel() {
  local now
  now="$(tunnel_target "$1" "$2" 2>/dev/null)" || return 1
  [[ -n "$now" ]] || return 0
  if [[ "$now" != "$3" ]]; then
    echo "adb-phone: conservo el túnel $1 tcp:$2: ahora apunta a $now, no a $3; ya no es propio." >&2
    return 2
  fi
  adb "$1" --remove "tcp:$2" >/dev/null 2>&1 && return 0
  now="$(tunnel_target "$1" "$2" 2>/dev/null)" && [[ -z "$now" ]]
}

# undo_tunnel LÍNEA: drop_tunnel de `clase=puerto destino`. Sin destino (formato anterior), lo deduce.
undo_tunnel() {
  local kind="${1%%=*}" port="${1#*=}" want
  if [[ "$port" == *" "* ]]; then want="${port#* }"; port="${port%% *}"
  elif [[ "$kind" == reverse ]]; then want="tcp:$port"
  else want="$CDP_TARGET"; fi
  drop_tunnel "$kind" "$port" "$want"
}

device_lines() { adb devices -l | tail -n +2 | sed '/^[[:space:]]*$/d'; }

cmd_devices() {
  local out; out="$(device_lines)"
  if [[ -z "$out" ]]; then  # el servidor adb a veces queda mudo: un reinicio lo arregla
    adb kill-server >/dev/null 2>&1 || true
    adb start-server >/dev/null 2>&1 || true
    sleep 2
    out="$(device_lines)"
  fi
  [[ -n "$out" ]] || die "no hay dispositivo: revisa el cable, la depuración USB y el modo de transferencia de archivos."
  echo "$out"
  grep -q "unauthorized" <<<"$out" && die "unauthorized: acepta la clave RSA en la pantalla del teléfono y repite."
  grep -q "offline" <<<"$out" && die "offline: desconecta y reconecta el cable."
  local n; n="$(grep -c " device " <<<"$out" || true)"
  if (( n > 1 )) && [[ -z "${ANDROID_SERIAL:-}" ]]; then die "hay $n dispositivos: exporta ANDROID_SERIAL=<serial>."; fi
}

# Despierta la pantalla y exige que no haya bloqueo. Nunca intenta desbloquear un teléfono con PIN, patrón o huella.
ensure_unlocked() {
  adb shell input keyevent KEYCODE_WAKEUP
  sleep 1
  # capturar y comparar: `| grep -q` con pipefail da falso negativo (SIGPIPE a dumpsys)
  locked() { local w; w="$(sh_ dumpsys window)"; [[ "$w" == *isKeyguardShowing=true* ]]; }
  if locked; then
    adb shell wm dismiss-keyguard >/dev/null 2>&1 || true  # solo funciona si el bloqueo no es seguro (deslizar)
    sleep 1
  fi
  if locked; then die "el teléfono está bloqueado: desbloquéalo tú (la skill no lo hace) y repite."; fi
}

cmd_info() {
  cmd_devices >/dev/null
  echo "modelo:      $(sh_ getprop ro.product.manufacturer) $(sh_ getprop ro.product.model)"
  echo "android:     $(sh_ getprop ro.build.version.release) (sdk $(sh_ getprop ro.build.version.sdk))"
  echo "hardware:    $(sh_ getprop ro.hardware) / egl: $(sh_ getprop ro.hardware.egl)"
  echo "pantalla:    $(sh_ wm size | tail -1 | sed 's/.*: //') @ $(sh_ wm density | tail -1 | sed 's/.*: //') dpi"
  echo "refresco:    $(sh_ dumpsys display | grep -o 'fps=[0-9.]*' | sort -u | tr '\n' ' ')"
  echo "ram:         $(sh_ grep MemTotal /proc/meminfo | awk '{printf "%.1f GB", $2/1048576}')"
  echo "batería:     $(sh_ dumpsys battery | awk '/level/{print $2 "%"}')"
  echo "pantalla on: $(sh_ dumpsys power | grep -o 'mWakefulness=[A-Za-z]*' | head -1)"
  echo "bloqueado:   $(sh_ dumpsys window | grep -o 'isKeyguardShowing=[a-z]*' | head -1)"
}

cmd_cdp() {
  cmd_devices >/dev/null
  local port="${CDP_PORT:-9222}" socks v line rc
  socks="$(sh_ "grep devtools_remote /proc/net/unix" 2>/dev/null || true)"
  if [[ "$socks" != *"@chrome_devtools_remote"* ]]; then
    echo "sin socket chrome_devtools_remote: Chrome recién arrancado o sin página en primer plano."
    echo "Abre una página con Chrome al frente y repite, o usa la sonda en página (references/perf-probe.md)."
    return 1
  fi
  need_state
  ensure_tunnel forward "$port" "$CDP_TARGET"
  v="$(curl -s -m 5 "http://127.0.0.1:$port/json/version" || true)"
  if [[ -z "$v" ]]; then
    for line in "forward=$port $CDP_TARGET" "forward=$port"; do
      grep -qxF -- "$line" "$STATE" 2>/dev/null || continue
      rc=0; undo_tunnel "$line" || rc=$?
      (( rc == 1 )) || forget "$line"  # 1 = pendiente: `down` lo reintenta
    done
    echo "el socket existe pero no responde: ciérralo y ábrelo de nuevo (am force-stop), o usa la sonda en página."
    return 1
  fi
  grep -o '"Browser": "[^"]*"' <<<"$v"
  echo "CDP listo en 127.0.0.1:$port (node cdp.mjs targets|go|eval|shot|console|close)"
}

cmd_up() {
  [[ $# -ge 1 ]] || die "uso: up PUERTO..."
  local p prev
  for p in "$@"; do [[ "$p" =~ ^[0-9]+$ ]] || die "puerto inválido: $p"; done
  cmd_devices >/dev/null
  need_state
  if ! grep -q '^stay_on=' "$STATE" 2>/dev/null; then  # solo guarda el valor original la primera vez
    prev="$(sh_ settings get global stay_on_while_plugged_in)" || die "no pude leer el ajuste de pantalla: no cambio nada."
    [[ "$prev" == "null" ]] && prev=0
    [[ "$prev" =~ ^[0-9]+$ ]] || die "valor inesperado del ajuste de pantalla ('$prev'): no cambio nada."
    remember "stay_on=$prev"
  fi
  adb shell svc power stayon true || die "no pude mantener la pantalla encendida."
  for p in "$@"; do ensure_tunnel reverse "$p" "tcp:$p"; echo "reverse tcp:$p"; done
}

cmd_open() {
  [[ $# -ge 1 ]] || die "uso: open URL [paquete]"
  local url="$1" pkg="${2:-$PKG_DEFAULT}" out quoted
  [[ "$url" != *[[:cntrl:]]* ]] || die "la URL contiene caracteres de control."
  valid_pkg "$pkg"
  cmd_devices >/dev/null
  ensure_unlocked
  need_state
  # El teléfono vuelve a interpretar la línea: la URL viaja entre comillas simples y las suyas se escapan.
  quoted="'$(sed "s/'/'\\\\''/g" <<<"$url")'"
  out="$(sh_ am start -a android.intent.action.VIEW -d "$quoted" -f 0x10000000 "$pkg" 2>&1)" || die "no pude abrir la URL: $out"
  # `am start` sale con 0 aunque falle: lo dice en una línea que empieza por Error.
  ! grep -q '^Error' <<<"$out" || die "no pude abrir la URL: $out"
  remember "opened=$pkg"
  tail -1 <<<"$out"
}

cmd_await() {
  local file="$1" before="${2:-0}" timeout="${3:-120}" t0; t0=$(date +%s)
  while (( $(date +%s) - t0 < timeout )); do
    if [[ -f "$file" ]] && (( $(wc -l < "$file") > before )); then tail -1 "$file"; return 0; fi
    sleep 2
  done
  die "sin resultado en ${timeout}s (¿pestaña en segundo plano, pantalla apagada o túnel caído?)."
}

cmd_shot() {
  [[ $# -ge 1 ]] || die "uso: shot archivo.png"
  cmd_devices >/dev/null
  ensure_unlocked
  adb exec-out screencap -p > "$1"
  [[ "$(head -c 4 "$1" | tail -c 3)" == "PNG" ]] || die "la captura no es un PNG válido (¿pantalla bloqueada?)."
  echo "$1 ($(wc -c < "$1") bytes)"
}

cmd_stop() { valid_pkg "${1:-$PKG_DEFAULT}"; adb shell am force-stop "${1:-$PKG_DEFAULT}"; }

# Deshace cada línea del estado. Lo que falle se queda anotado para repetir `down`; un túnel sustituido se olvida.
cmd_down() {
  need_state
  if [[ ! -s "$STATE" ]]; then echo "nada que deshacer: no hay cambios anotados para este teléfono."; return 0; fi
  local line val ok rc kept=0 pending=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    val="${line#*=}"; ok=0
    case "$line" in
      reverse=*|forward=*)
        rc=0; undo_tunnel "$line" </dev/null || rc=$?
        if (( rc == 2 )); then kept=$((kept + 1)); continue; fi
        (( rc )) || ok=1 ;;
      stay_on=*) adb shell settings put global stay_on_while_plugged_in "$val" </dev/null && ok=1 ;;
      opened=*) adb shell am force-stop "$val" </dev/null && ok=1 ;;
    esac
    if (( ok )); then echo "deshecho: $line"; else pending+=("$line"); echo "adb-phone: no pude deshacer: $line" >&2; fi
  done < "$STATE"
  if (( ${#pending[@]} )); then
    printf '%s\n' "${pending[@]}" > "$STATE"
    die "quedan ${#pending[@]} cambios sin deshacer (anotados en $STATE): revisa la conexión y repite \`down\`."
  fi
  rm -f "$STATE"
  if (( kept )); then echo "restaurado lo propio; conservé $kept túnel(es) que ya no son propios (ver los avisos)"
  else echo "restauración completa"; fi
}

case "${1:-}" in
  find) echo "$ADB" ;;
  devices) cmd_devices ;;
  info) cmd_info ;;
  cdp) cmd_cdp ;;
  wake) cmd_devices >/dev/null; ensure_unlocked; echo "pantalla encendida y sin bloqueo" ;;
  up) shift; cmd_up "$@" ;;
  open) shift; cmd_open "$@" ;;
  await) shift; cmd_await "$@" ;;
  shot) shift; cmd_shot "$@" ;;
  stop) shift; cmd_stop "$@" ;;
  down) cmd_down ;;
  *) sed -n '2,19p' "$0"; exit 2 ;;
esac
