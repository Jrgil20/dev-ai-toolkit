#!/usr/bin/env bash
# Tests de skills/adb-device-testing/scripts/adb-phone.sh con un adb falso que guarda el estado del "teléfono".
# Uso: bash tests/adb_phone_test.sh   (sin red ni teléfono)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/skills/adb-device-testing/scripts/adb-phone.sh"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export FAKE="$WORK/phone" TMPDIR="$WORK/tmp"
unset ANDROID_SERIAL FAKE_FAIL
mkdir -p "$WORK/bin" "$TMPDIR"

passed=0; failed=0
ok() { local desc="$1"; shift; if "$@"; then passed=$((passed+1)); else failed=$((failed+1)); echo "FAIL: $desc"; fi; }
not() { ! "$@"; }

# FAKE_FAIL es una expresión regular: toda orden que coincida falla sin cambiar nada.
cat > "$WORK/bin/adb" <<'STUB'
#!/usr/bin/env bash
d="$FAKE/${ANDROID_SERIAL:-SER1}"; mkdir -p "$d"; touch "$d/reverse" "$d/forward"
echo "$*" >> "$d/log"
[[ -n "${FAKE_FAIL:-}" && "$*" =~ $FAKE_FAIL ]] && { echo "adb: error simulado" >&2; exit 1; }
drop() { awk -v p="$2" '$2 != p' "$1" > "$1.n"; mv "$1.n" "$1"; }
case "$1" in
  devices) printf 'List of devices attached\nSER1 device usb:1\n'; [[ -n "${FAKE_TWO:-}" ]] && echo 'SER2 device usb:2'; exit 0 ;;
  get-serialno) echo "${ANDROID_SERIAL:-SER1}" ;;
  get-state) echo device ;;
  reverse|forward)
    case "$2" in
      --list) cat "$d/$1" ;;
      --remove) grep -q " $3 " "$d/$1" || { echo "adb: error: listener not found" >&2; exit 1; }; drop "$d/$1" "$3" ;;
      --remove-all) : > "$d/$1" ;;
      *) drop "$d/$1" "$2"; echo "SER $2 $3" >> "$d/$1" ;;
    esac ;;
  shell)
    shift
    case "$*" in
      "settings get global stay_on_while_plugged_in") cat "$d/stay" 2>/dev/null || echo null ;;
      "settings put global stay_on_while_plugged_in "*) echo "${!#}" > "$d/stay" ;;
      "svc power stayon true") echo 7 > "$d/stay" ;;
      "grep devtools_remote"*) echo "00000000: 00010000 0001 01 1 @chrome_devtools_remote" ;;
      *"dumpsys window"*) echo "isKeyguardShowing=false" ;;
      *"dumpsys power"*) echo "mWakefulness=Awake" ;;
      "am start"*)
        # Como el teléfono real: la línea se une y la interpreta otro shell.
        PWNED="$d/pwned" OUT="$d/url" sh -c "am() { shift 4; printf '%s' \"\$1\" > \"\$OUT\"; }; touch() { : > \"\$PWNED\"; }; $*"
        echo "${FAKE_START:-Starting: Intent}" ;;
    esac ;;
esac
STUB
printf '#!/usr/bin/env bash\n' > "$WORK/bin/sleep"   # las pausas del script no aportan nada aquí
printf '#!/usr/bin/env bash\n[[ -n "${FAKE_SOCKET:-}" ]] && echo "{\\"Browser\\": \\"Chrome\\"}"\n' > "$WORK/bin/curl"
chmod +x "$WORK/bin/adb" "$WORK/bin/sleep" "$WORK/bin/curl"; export PATH="$WORK/bin:$PATH"

P="$FAKE/SER1"
new_phone() { rm -rf "$FAKE" "$TMPDIR"; mkdir -p "$P" "$TMPDIR"; touch "$P/reverse" "$P/forward" "$P/log"; echo 3 > "$P/stay"; }
run() { OUT="$(bash "$S" "$@" 2>&1)"; RC=$?; }
has() { grep -qF -- "$2" "$1"; }

# --- up y down: restauran el valor previo y solo los túneles propios
new_phone
echo "SER tcp:7777 tcp:7777" > "$P/reverse"; echo "SER tcp:6666 tcp:6666" > "$P/forward"
run up 8080 9000; ok "up sale con 0" test "$RC" -eq 0
ok "up crea los túneles" has "$P/reverse" "tcp:9000 tcp:9000"
run down; ok "down sale con 0" test "$RC" -eq 0
ok "down restaura la pantalla" test "$(cat "$P/stay")" = 3
ok "down quita su túnel" not has "$P/reverse" "tcp:8080"
ok "down respeta un reverse ajeno" has "$P/reverse" "tcp:7777"
ok "down respeta un forward ajeno" has "$P/forward" "tcp:6666"
ok "down sin open no cierra el navegador" not has "$P/log" "force-stop"

# --- túnel previo igual: se reutiliza y se conserva; con otro destino, se detiene
new_phone; echo "SER tcp:8080 tcp:8080" > "$P/reverse"
run up 8080; ok "up acepta un túnel previo igual" test "$RC" -eq 0
run down
ok "un túnel previo igual se conserva" has "$P/reverse" "tcp:8080 tcp:8080"
new_phone; echo "SER tcp:8080 tcp:3000" > "$P/reverse"
run up 8080; ok "un puerto con otro destino da error" test "$RC" -ne 0
ok "el túnel con otro destino no se pisa" has "$P/reverse" "tcp:8080 tcp:3000"

# --- la segunda llamada a up no pisa el valor original
new_phone; run up 8080; run up 9000; run down
ok "dos up conservan el valor original" test "$(cat "$P/stay")" = 3
ok "dos up: down quita ambos túneles" test ! -s "$P/reverse"

# --- fallos: se propagan, el resto se intenta y lo pendiente se conserva
new_phone; run up 8080
FAKE_FAIL='settings put' run down
ok "down con restauración fallida sale distinto de 0" test "$RC" -ne 0
ok "aun así quita el túnel" not has "$P/reverse" "tcp:8080"
ok "el ajuste sigue sin restaurar" test "$(cat "$P/stay")" = 7
run down; ok "repetir down completa la restauración" test "$RC:$(cat "$P/stay")" = 0:3
new_phone; run up 8080
FAKE_FAIL='^reverse' run down; ok "down con túnel no retirado sale distinto de 0" test "$RC" -ne 0
run down; ok "repetir down retira el túnel" test "$RC:$(wc -c < "$P/reverse" | tr -d ' ')" = 0:0
new_phone; run up 8080; : > "$P/reverse"
run down; ok "un túnel que ya no existe no es un fallo" test "$RC" -eq 0
new_phone; FAKE_FAIL='settings get' run up 8080
ok "up sin poder leer el ajuste sale distinto de 0" test "$RC" -ne 0
ok "y no cambia la pantalla" test "$(cat "$P/stay")" = 3
new_phone; FAKE_FAIL='^reverse tcp' run up 8080; ok "up sin túnel sale distinto de 0" test "$RC" -ne 0
new_phone; FAKE_FAIL='stayon' run up 8080; ok "up sin pantalla encendida sale distinto de 0" test "$RC" -ne 0
new_phone; run up 80x; ok "puerto inválido da error" test "$RC" -ne 0

# --- estado por teléfono
new_phone; export FAKE_TWO=1; mkdir -p "$FAKE/SER2"; echo 1 > "$FAKE/SER2/stay"
ANDROID_SERIAL=SER1 run up 8080; ANDROID_SERIAL=SER2 run up 8080
ANDROID_SERIAL=SER2 run down
ok "cada teléfono recupera su valor" test "$(cat "$FAKE/SER2/stay")" = 1
ok "el otro teléfono no se toca" test "$(cat "$P/stay")" = 7
ANDROID_SERIAL=SER1 run down; ok "el primero también se restaura" test "$(cat "$P/stay")" = 3
unset FAKE_TWO

# --- open: la URL llega intacta y nada se ejecuta en el teléfono
for u in 'http://localhost:8080/?a=1&b=2' "http://localhost/'; touch x; echo '" 'http://localhost/$(touch x)`touch x`' "http://localhost/it's" 'http://localhost/a\b"c d'; do
  new_phone; run open "$u"
  ok "open entrega intacta: $u" test "$(cat "$P/url" 2>/dev/null)" = "$u"
  ok "open no ejecuta nada: $u" test ! -e "$P/pwned"
done
new_phone; run open http://localhost 'com.x; touch y'; ok "paquete inválido da error" test "$RC" -ne 0
new_phone; run open $'http://localhost/\ntouch x'; ok "URL con salto de línea da error" test "$RC" -ne 0
new_phone; FAKE_START='Error: Activity not started' run open http://localhost; ok "am start con Error da error" test "$RC" -ne 0
new_phone; FAKE_START='Starting: Intent { dat=http://localhost/?q=Error: }' run open 'http://localhost/?q=Error:'
ok "una URL que contiene Error: no es un fallo" test "$RC" -eq 0
new_phone; run open http://localhost; run down; ok "down cierra lo que open abrió" has "$P/log" "am force-stop com.android.chrome"

# --- cdp: solo retira el forward que creó
D="tcp:9222 localabstract:chrome_devtools_remote"
new_phone; echo "SER $D" > "$P/forward"
run cdp; ok "cdp sin respuesta da error" test "$RC" -ne 0
ok "y conserva el forward ajeno" has "$P/forward" "$D"
new_phone; run cdp; ok "cdp sin respuesta retira su forward" test ! -s "$P/forward"
new_phone; FAKE_SOCKET=1 run cdp; ok "cdp con respuesta sale con 0 y deja el forward" has "$P/forward" "$D"
run down; ok "down retira el forward de cdp" test "$RC:$(wc -c < "$P/forward" | tr -d ' ')" = 0:0

# --- --help muestra el uso completo y no toca el teléfono
new_phone; run --help
ok "la ayuda describe down" grep -q 'adb-phone.sh down' <<<"$OUT"

echo "$passed passed, $failed failed"
(( failed == 0 ))
