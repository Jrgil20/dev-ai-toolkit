#!/usr/bin/env bash
# Tests para skills/real-integration-testing/scripts/mock-audit.sh.
# Ejecución: bash tests/mock_audit_test.sh (sin red ni dependencias externas).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/real-integration-testing/scripts/mock-audit.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_audit() {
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
lacks() { [[ "$1" != *"$2"* ]]; }

FIX="$WORK/fixtures"
mkdir -p "$FIX/tests"

# TS mock-heavy (7 mocks, 2 asserts)
cat > "$FIX/tests/heavy.test.ts" <<'EOF'
jest.mock("./db");
const a = jest.fn().mockReturnValue(1);
const b = jest.fn().mockResolvedValue(2);
const c = vi.spyOn(obj, "run");
const d = sinon.stub();
expect(a()).toBe(1);
expect(b).toBeDefined();
EOF

# Python mock-heavy (mocks > asserts: 3 mocks, 1 assert)
cat > "$FIX/tests/test_py_heavy.py" <<'EOF'
from unittest import mock

@patch("app.repo.save")
def test_save(m):
    x = MagicMock()
    y = AsyncMock()
    assert m is not None
EOF

# Java con Testcontainers limpio (0 mocks, 2 asserts)
cat > "$FIX/tests/OrderIT.java" <<'EOF'
import org.testcontainers.containers.PostgreSQLContainer;
class OrderIT {
    void saves() {
        assertEquals(1, 1);
        assertThat(true);
    }
}
EOF

# Go limpio con gomock bajo umbral (1 mock, 2 asserts)
cat > "$FIX/tests/service_test.go" <<'EOF'
func TestSvc(t *testing.T) {
    ctrl := gomock.NewController(t)
    assert.Equal(t, 1, 1)
    require.NoError(t, nil)
}
EOF

# --- 1. Modo reporte por defecto sale 0 aunque haya MOCK-HEAVY
run_audit "$FIX" tests/heavy.test.ts tests/test_py_heavy.py tests/OrderIT.java tests/service_test.go
check "reporte: sale 0" test "$CODE" -eq 0
check "reporte: marca heavy.test.ts como MOCK-HEAVY" contains "$OUT" '| `tests/heavy.test.ts` | 7 | 2 | no | MOCK-HEAVY |'
check "reporte: marca test_py_heavy.py por mocks > asserts" contains "$OUT" '| `tests/test_py_heavy.py` | 3 | 1 | no | MOCK-HEAVY |'
check "reporte: detecta Testcontainers en OrderIT.java" contains "$OUT" '| `tests/OrderIT.java` | 0 | 2 | si | OK |'
check "reporte: service_test.go queda OK" contains "$OUT" '| `tests/service_test.go` | 1 | 2 | no | OK |'

# --- 2. --strict falla con 1 cuando hay MOCK-HEAVY
run_audit "$FIX" --strict tests/heavy.test.ts
check "--strict con MOCK-HEAVY: sale 1" test "$CODE" -eq 1

# --- 3. --strict pasa con 0 cuando todos están OK
run_audit "$FIX" --strict tests/OrderIT.java tests/service_test.go
check "--strict sin MOCK-HEAVY: sale 0" test "$CODE" -eq 0

# --- 4. --max-mocks personalizado (0 marca service_test.go)
run_audit "$FIX" --strict --max-mocks 0 tests/service_test.go
check "--max-mocks 0: marca y sale 1" test "$CODE" -eq 1
check "--max-mocks 0: muestra MOCK-HEAVY" contains "$OUT" "MOCK-HEAVY"

# --- 5. Modo --base en repo temporal (solo archivos de test cambiados)
REPO="$WORK/repo"
mkdir -p "$REPO/src" "$REPO/tests"
(
  cd "$REPO"
  git init -q -b main
  echo "expect(1).toBe(1);" > tests/old.test.ts
  git add .
  git -c user.name=t -c user.email=t@t commit -q -m "base"
  echo "export const x = 1;" > src/app.ts
  cp "$FIX/tests/heavy.test.ts" tests/new.test.ts
  git add .
  git -c user.name=t -c user.email=t@t commit -q -m "feat"
)
run_audit "$REPO" --base HEAD~1 --strict
check "--base: sale 1 por new.test.ts" test "$CODE" -eq 1
check "--base: incluye new.test.ts" contains "$OUT" "tests/new.test.ts"
check "--base: excluye old.test.ts no cambiado" lacks "$OUT" "tests/old.test.ts"
check "--base: excluye src/app.ts (no es test)" lacks "$OUT" "src/app.ts"

# --- 6. Error de uso: archivo inexistente o --max-mocks inválido -> sale 2
run_audit "$FIX" tests/no-existe.ts
check "archivo inexistente: sale 2" test "$CODE" -eq 2
run_audit "$FIX" --max-mocks abc tests/OrderIT.java
check "--max-mocks inválido: sale 2" test "$CODE" -eq 2

# --- 7. Crate Rust: poda target/ y audita tests inline #[cfg(test)] en src/main.rs
CRATE="$WORK/rust-crate"
mkdir -p "$CRATE/src" "$CRATE/target/release/build/foo"
cat > "$CRATE/target/release/build/foo/private_test.rs" <<'EOF'
#[test]
fn private() {
    expect(1);
    assert_eq!(1, 1);
}
EOF
cat > "$CRATE/src/main.rs" <<'EOF'
fn main() {}

#[cfg(test)]
mod tests {
    #[test]
    fn t() {
        assert_eq!(1, 1);
    }
}
EOF
OUT="$(cd "$WORK" && bash "$SCRIPT" rust-crate 2>"$WORK/stderr")"
CODE=$?
ERR="$(cat "$WORK/stderr")"
check "rust: sale 0" test "$CODE" -eq 0
check "rust: ignora target/private_test.rs" lacks "$OUT" "private_test.rs"
check "rust: audita src/main.rs con 0 mocks y aserciones" contains "$OUT" '| `rust-crate/src/main.rs` | 0 | 1 | no | OK |'
check "rust: solo audita un archivo" contains "$OUT" "Resumen: 1 archivo(s) auditados"


# --- 8. Untracked files, subdirectories, assert.equal, unreadable files and leading zeros.
(
  cd "$REPO"
  cat > tests/untracked.test.ts <<'EOF2'
jest.mock("a"); jest.mock("b"); jest.mock("c"); jest.mock("d"); jest.mock("e"); jest.mock("f");
it("x", () => { expect(1).toBe(1); });
EOF2
)
run_audit "$REPO" --base HEAD~1 --strict
check "untracked: included in --base" contains "$OUT" "tests/untracked.test.ts"
check "untracked: exits 1 in strict" test "$CODE" -eq 1
run_audit "$REPO/tests" --base HEAD~1 --strict
check "subdir: reports path relative to cwd" contains "$OUT" "new.test.ts"
check "subdir: exits 1 in strict" test "$CODE" -eq 1

cat > "$FIX/tests/assert_equal.test.ts" <<'EOF2'
jest.mock("a"); jest.mock("b"); jest.mock("c");
it("x", () => { assert.equal(1, 1); assert.equal(2, 2); assert.equal(3, 3); });
EOF2
run_audit "$FIX" --strict tests/assert_equal.test.ts
check "assert.equal is counted as assertion" contains "$OUT" '| `tests/assert_equal.test.ts` | 3 | 3 | no | OK |'
check "assert.equal: not flagged" test "$CODE" -eq 0
run_audit "$FIX" --max-mocks 08 tests/assert_equal.test.ts
check "leading-zero --max-mocks: exits 0" test "$CODE" -eq 0

if (( EUID != 0 )); then
  echo 'expect(1).toBe(1);' > "$FIX/tests/unreadable.test.ts"
  chmod 000 "$FIX/tests/unreadable.test.ts"
  run_audit "$FIX" --strict tests/unreadable.test.ts
  check "unreadable file: marked and fails strict" contains "$OUT" "UNREADABLE"
  check "unreadable file: exits 1 in strict" test "$CODE" -eq 1
  chmod 644 "$FIX/tests/unreadable.test.ts"
else
  echo "SKIP: unreadable file case (running as root)"
fi

# --- 9. Nombres que git entrecomilla: se auditan una sola vez, sin rastrear y rastreados
audit_name() {
  local how="$1" shown="$2" args; shift 2
  for args in "" "--base=main"; do
    run_audit "$ODD" --strict $args
    check "$how ${args:-auto} [$shown]: sale 1" test "$CODE" -eq 1
    check "$how ${args:-auto} [$shown]: aparece" contains "$OUT" "| \`tests/$shown\` | 7 | 2 | no | MOCK-HEAVY |"
    check "$how ${args:-auto} [$shown]: una sola vez" contains "$OUT" "Resumen: 1 archivo(s) auditados | MOCK-HEAVY: 1 "
  done
}
n=0
for name in 'con espacio.test.ts' 'con"comilla.test.ts' 'con\barra.test.ts' $'con\ttab.test.ts' $'con\nsalto.test.ts' 'añadido.test.ts'; do
  n=$((n + 1)); ODD="$WORK/odd$n"; mkdir -p "$ODD/tests"
  shown="${name//$'\n'/\\n}"   # el salto se muestra como \n para no partir la tabla
  git -C "$ODD" init -q -b main
  git -C "$ODD" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
  git -C "$ODD" checkout -q -b feat
  cp "$FIX/tests/heavy.test.ts" "$ODD/tests/$name"
  audit_name "sin rastrear" "$shown"
  git -C "$ODD" add . && git -C "$ODD" -c user.name=t -c user.email=t@t commit -q -m feat
  audit_name "rastreado" "$shown"
  run_audit "$ODD" --strict tests
  check "carpeta [$shown]: sale 1" test "$CODE" -eq 1
  check "carpeta [$shown]: aparece" contains "$OUT" "| \`tests/$shown\` | 7 | 2 | no | MOCK-HEAVY |"
done
# La carpeta se recorre en orden de bytes
mkdir -p "$WORK/orden/tests"
for name in b.test.ts 'a"1.test.ts' B.test.ts; do echo 'expect(1).toBe(1);' > "$WORK/orden/tests/$name"; done
run_audit "$WORK/orden" tests
check "carpeta: conserva el orden" test "$(grep -o 'tests/[^`]*' <<<"$OUT" | tr '\n' ' ')" = 'tests/B.test.ts tests/a"1.test.ts tests/b.test.ts '

# --- 10. Si falla la enumeración no hay informe: sale 2, también con nombres ordinarios
STUB="$WORK/stub"; mkdir -p "$STUB" "$WORK/tmp" "$WORK/enum/tests"
cp "$FIX/tests/heavy.test.ts" "$WORK/enum/tests/normal.test.ts"
cp "$FIX/tests/heavy.test.ts" "$WORK/enum/tests/con espacio.test.ts"
# stub HERRAMIENTA REGEX: falla después de emitir la salida real si sus argumentos coinciden con REGEX
stub() {
  rm -f "$STUB"/*
  printf '#!/usr/bin/env bash\n[[ "$*" =~ %s ]] || exec %q "$@"\n%q "$@"\necho "%s: fallo simulado" >&2; exit 1\n' \
    "$2" "$(command -v "$1")" "$(command -v "$1")" "$1" > "$STUB/$1"
  chmod +x "$STUB/$1"
}
audit_stub() { PATH="$STUB:$PATH" TMPDIR="$WORK/tmp" run_audit "$@"; }
no_temps() { [[ -z "$(ls -A "$WORK/tmp")" ]]; }
incomplete() {
  check "$1: sale 2" test "$CODE" -eq 2
  check "$1: explica el error" contains "$ERR" "Error: no pude enumerar los archivos"
  check "$1: sin informe ni «No se encontraron archivos»" test -z "$OUT"
  check "$1: no deja temporales" no_temps
}
sort_bin="$(command -v sort)"
printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ "$a" == -z ]] && { echo "sort: invalid option -- z" >&2; exit 2; }; done\nexec %q "$@"\n' "$sort_bin" > "$STUB/sort"
chmod +x "$STUB/sort"
audit_stub "$WORK/enum" tests; incomplete "sort sin -z"
audit_stub "$WORK/enum" --strict tests; incomplete "sort sin -z --strict"
stub find .; audit_stub "$WORK/enum" --strict tests; incomplete "find falla"
stub git '^ls-files\ -z$'; audit_stub "$REPO"; incomplete "auto: falla ls-files de rastreados"
stub git '--others'; audit_stub "$REPO"; incomplete "auto: falla ls-files --others"
audit_stub "$REPO" --base HEAD~1; incomplete "--base: falla ls-files --others"
stub git '^(.*\ )?diff\ '; audit_stub "$REPO" --base HEAD~1 --strict; incomplete "--base: falla diff"
rm -f "$STUB"/*
if (( EUID != 0 )); then
  mkdir -p "$WORK/cerrado/tests/privado"
  cp "$FIX/tests/OrderIT.java" "$WORK/cerrado/tests/"
  chmod 000 "$WORK/cerrado/tests/privado"
  audit_stub "$WORK/cerrado" tests; incomplete "subdirectorio ilegible"
  chmod 755 "$WORK/cerrado/tests/privado"
else
  echo "SKIP: subdirectorio ilegible (ejecución como root)"
fi
TMPDIR="$WORK/no-existe" run_audit "$WORK/enum" tests
check "sin carpeta temporal: sale 2" test "$CODE" -eq 2
TMPDIR="$WORK/no-existe" run_audit "$WORK/enum" --strict tests/normal.test.ts
check "archivo suelto: no necesita carpeta temporal" test "$CODE" -eq 1

# Controles con las herramientas reales
audit_stub "$WORK/enum" --strict tests
check "control: carpeta con espacios sale 1" test "$CODE" -eq 1
check "control: audita los dos archivos" contains "$OUT" "Resumen: 2 archivo(s) auditados | MOCK-HEAVY: 2 "
check "control: no deja temporales (--strict)" no_temps
mkdir -p "$WORK/vacio/src"; echo 'x' > "$WORK/vacio/src/app.ts"
audit_stub "$WORK/vacio" --strict src
check "control: carpeta sin tests sale 0" test "$CODE" -eq 0
check "control: carpeta sin tests lo dice" contains "$OUT" "No se encontraron archivos de test"
check "control: no deja temporales (sin tests)" no_temps
audit_stub "$REPO" --base HEAD~1 --strict
check "control: --base sale 1 sin temporales" test "$CODE:$(ls -A "$WORK/tmp")" = 1:
TMPDIR="$REPO/tests" run_audit "$REPO"
check "el temporal propio no se audita" lacks "$OUT" "mock-audit."

echo "mock_audit_test: $passed passed, $failed failed"
(( failed == 0 ))
