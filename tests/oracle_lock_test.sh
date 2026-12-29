#!/usr/bin/env bash
# Tests para skills/adversarial-verification/scripts/oracle-lock.sh.
# Ejecución: bash tests/oracle_lock_test.sh (sin red ni dependencias externas).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/adversarial-verification/scripts/oracle-lock.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_in() {
  local dir="$1"; shift
  OUT="$(cd "$dir" && bash "$SCRIPT" "$@" 2>"$WORK/stderr")"
  CODE=$?
  ERR="$(cat "$WORK/stderr")"
}

check() {
  local desc="$1"; shift
  if "$@"; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "FAIL: $desc"
  fi
}
contains() { [[ "$1" == *"$2"* ]]; }

# Preparar workspace con archivos y rutas con espacios
PROJ="$WORK/proj"
mkdir -p "$PROJ/specs" "$PROJ/tests/contract suite"
echo "contrato v1" > "$PROJ/specs/orders.md"
echo "test 1" > "$PROJ/tests/contract suite/order acceptance.test.ts"
echo "test 2" > "$PROJ/tests/contract suite/refund.test.ts"

# --- 1. verify sin manifiesto -> sale 2
run_in "$PROJ" verify
check "sin manifiesto: sale 2" test "$CODE" -eq 2
check "sin manifiesto: reporta error" contains "$ERR" ".oracle-lock"

# --- 2. lock + verify limpio (incluyendo espacios en rutas)
run_in "$PROJ" lock specs/orders.md "tests/contract suite"
check "lock: sale 0" test "$CODE" -eq 0
check "lock: reporta 3 archivos bloqueados" contains "$OUT" "Bloqueados 3 archivo(s)"

run_in "$PROJ" verify
check "verify limpio: sale 0" test "$CODE" -eq 0
check "verify limpio: reporta OK" contains "$OUT" "OK: 3 archivo(s)"

# --- 3. list muestra el manifiesto
run_in "$PROJ" list
check "list: sale 0" test "$CODE" -eq 0
check "list: incluye archivo con espacios" contains "$OUT" "tests/contract suite/order acceptance.test.ts"

# --- 4. Modificar un archivo bloqueado -> sale 1 + MODIFICADO
echo "contrato alterado" > "$PROJ/specs/orders.md"
run_in "$PROJ" verify
check "modificado: sale 1" test "$CODE" -eq 1
check "modificado: reporta MODIFICADO" contains "$OUT" "MODIFICADO: specs/orders.md"

# Restaurar para siguiente caso
echo "contrato v1" > "$PROJ/specs/orders.md"

# --- 5. Eliminar un archivo bloqueado -> sale 1 + FALTA
rm "$PROJ/tests/contract suite/refund.test.ts"
run_in "$PROJ" verify
check "eliminado: sale 1" test "$CODE" -eq 1
check "eliminado: reporta FALTA" contains "$OUT" "FALTA: tests/contract suite/refund.test.ts"

# Restaurar para siguiente caso
echo "test 2" > "$PROJ/tests/contract suite/refund.test.ts"

# --- 6. Agregar un archivo nuevo en un directorio bloqueado -> sale 1 + NUEVO
echo "intruso" > "$PROJ/tests/contract suite/extra.test.ts"
run_in "$PROJ" verify
check "nuevo en dir bloqueado: sale 1" test "$CODE" -eq 1
check "nuevo en dir bloqueado: reporta NUEVO" contains "$OUT" "NUEVO: tests/contract suite/extra.test.ts"

rm "$PROJ/tests/contract suite/extra.test.ts"

# --- 7. Manifiesto personalizado con --file
run_in "$PROJ" lock --file locks/custom.lock specs/orders.md
check "--file lock: sale 0" test "$CODE" -eq 0
run_in "$PROJ" verify --file locks/custom.lock
check "--file verify: sale 0" test "$CODE" -eq 0

# --- 8. Ruta inexistente en lock -> sale 2
run_in "$PROJ" lock specs/no-existe.md
check "ruta inexistente: sale 2" test "$CODE" -eq 2


# --- Manifiesto vacío/sin cabecera y symlinks no permitidos
EMPTY="$WORK/lock-edge"
mkdir -p "$EMPTY/spec"
echo "spec v1" > "$EMPTY/spec/a.md"
echo "extra" > "$EMPTY/file.txt"
: > "$EMPTY/empty.lock"
run_in "$EMPTY" verify --file empty.lock
check "empty manifest: sale 2" test "$CODE" -eq 2
printf 'deadbeef  file.txt\n' > "$EMPTY/nohdr.lock"
run_in "$EMPTY" verify --file nohdr.lock
check "manifest sin cabecera: sale 2" test "$CODE" -eq 2
printf '# oracle-lock v1\n' > "$EMPTY/headeronly.lock"
run_in "$EMPTY" verify --file headeronly.lock
check "manifiesto solo cabecera: sale 2" test "$CODE" -eq 2
run_in "$EMPTY" lock --file good.lock spec
check "lock de directorio: sale 0" test "$CODE" -eq 0
ln -s ../file.txt "$EMPTY/spec/link.md"
run_in "$EMPTY" verify --file good.lock
check "symlink añadido: verify sale 1" test "$CODE" -eq 1
check "symlink añadido: se reporta" contains "$OUT" "SYMLINK"
run_in "$EMPTY" lock --file bad.lock spec
check "lock con symlink: sale 2" test "$CODE" -eq 2

echo "oracle_lock_test: $passed passed, $failed failed"
(( failed == 0 ))
