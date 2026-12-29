#!/usr/bin/env bash
# Tests para skills/mutation-testing/scripts/mutation-scope.sh.
# Ejecución: bash tests/mutation_scope_test.sh (sin red ni dependencias externas).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/mutation-testing/scripts/mutation-scope.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_in() {  # run_in <dir> [args...]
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

init_repo() {
  local dir="$1"
  mkdir -p "$dir"
  (
    cd "$dir"
    git init -q -b main
    touch README.md
    git add README.md
    git -c user.name=t -c user.email=t@t commit -q -m "init"
  )
}

# --- 1. StrykerJS con pnpm-lock.yaml, excluye tests y aplica --include
REPO_TS="$WORK/ts-repo"
init_repo "$REPO_TS"
mkdir -p "$REPO_TS/src/payments" "$REPO_TS/src/ui" "$REPO_TS/src/__tests__"
echo '{"devDependencies":{"@stryker-mutator/core":"^8.0.0"}}' > "$REPO_TS/package.json"
touch "$REPO_TS/pnpm-lock.yaml"
echo "export const charge = () => 1;" > "$REPO_TS/src/payments/charge.ts"
echo "export const button = () => 1;" > "$REPO_TS/src/ui/button.ts"
echo "test('x', () => {});" > "$REPO_TS/src/payments/charge.test.ts"
echo "test('y', () => {});" > "$REPO_TS/src/__tests__/other.ts"
(cd "$REPO_TS" && git add . && git -c user.name=t -c user.email=t@t commit -q -m "feat")
# Nuevo cambio en rama (comparado contra HEAD~1)
run_in "$REPO_TS" --base HEAD~1
check "stryker: detecta stryker" contains "$OUT" "Herramienta: stryker"
check "stryker: usa pnpm exec" contains "$OUT" "pnpm exec stryker run --incremental --mutate"
check "stryker: incluye archivos de producción" contains "$OUT" "src/payments/charge.ts"
check "stryker: excluye .test.ts" lacks "$OUT" "charge.test.ts"
check "stryker: excluye __tests__" lacks "$OUT" "__tests__/other.ts"
check "stryker: sale con 0" test "$CODE" -eq 0

run_in "$REPO_TS" --base HEAD~1 --include 'payments'
check "stryker --include: incluye payments" contains "$OUT" "src/payments/charge.ts"
check "stryker --include: excluye ui" lacks "$OUT" "src/ui/button.ts"

# --- 2. mutmut (Python) con pyproject.toml
REPO_PY="$WORK/py-repo"
init_repo "$REPO_PY"
mkdir -p "$REPO_PY/app" "$REPO_PY/tests"
printf '[tool.mutmut]\npaths_to_mutate = ["app"]\n' > "$REPO_PY/pyproject.toml"
echo "def calc(x): return x + 1" > "$REPO_PY/app/billing.py"
echo "def latest(): return 1" > "$REPO_PY/app/latest_invoice.py"
echo "def test_calc(): pass" > "$REPO_PY/tests/test_billing.py"
(cd "$REPO_PY" && git add . && git -c user.name=t -c user.email=t@t commit -q -m "py")
run_in "$REPO_PY" --base HEAD~1
check "mutmut: detecta mutmut" contains "$OUT" "Herramienta: mutmut"
check "mutmut: sugiere snippet source_paths" contains "$OUT" 'source_paths = ["app/billing.py", "app/latest_invoice.py"]'
check "mutmut: no excluye latest_invoice.py" contains "$OUT" "app/latest_invoice.py"
check "mutmut: excluye tests/" lacks "$OUT" "test_billing.py"
check "mutmut: sale con 0" test "$CODE" -eq 0

# --- 3. PITest (Maven) con conversión a FQCN
REPO_JAVA="$WORK/java-repo"
init_repo "$REPO_JAVA"
mkdir -p "$REPO_JAVA/src/main/java/com/acme/pay" "$REPO_JAVA/src/test/java/com/acme/pay"
echo "<project><plugins><plugin><artifactId>pitest-maven</artifactId></plugin></plugins></project>" > "$REPO_JAVA/pom.xml"
echo "class Invoice {}" > "$REPO_JAVA/src/main/java/com/acme/pay/Invoice.java"
echo "class InvoiceTest {}" > "$REPO_JAVA/src/test/java/com/acme/pay/InvoiceTest.java"
(cd "$REPO_JAVA" && git add . && git -c user.name=t -c user.email=t@t commit -q -m "java")
run_in "$REPO_JAVA" --base HEAD~1
check "pitest: detecta pitest" contains "$OUT" "Herramienta: pitest"
check "pitest: convierte ruta a FQCN" contains "$OUT" "-DtargetClasses=\"com.acme.pay.Invoice\""
check "pitest: excluye src/test" lacks "$OUT" "InvoiceTest"
check "pitest: sale con 0" test "$CODE" -eq 0

# --- 4. cargo-mutants (Rust con .cargo/mutants.toml)
REPO_RS="$WORK/rs-repo"
init_repo "$REPO_RS"
mkdir -p "$REPO_RS/src" "$REPO_RS/tests" "$REPO_RS/.cargo"
echo '[package]' > "$REPO_RS/Cargo.toml"
echo 'timeout = 60' > "$REPO_RS/.cargo/mutants.toml"
echo "pub fn add(a: i32, b: i32) -> i32 { a + b }" > "$REPO_RS/src/lib.rs"
echo "fn test_it() {}" > "$REPO_RS/tests/integration_test.rs"
(cd "$REPO_RS" && git add . && git -c user.name=t -c user.email=t@t commit -q -m "rs")
run_in "$REPO_RS" --base HEAD~1
check "cargo-mutants: detecta cargo-mutants" contains "$OUT" "Herramienta: cargo-mutants"
check "cargo-mutants: usa --in-diff" contains "$OUT" "cargo mutants --in-diff"
check "cargo-mutants: excluye tests/" lacks "$OUT" "integration_test.rs"
check "cargo-mutants: sale con 0" test "$CODE" -eq 0

# --- 4b. Diverged branch: commits solo en main no contaminan el alcance
(
  cd "$REPO_TS"
  git checkout -q -b feat-x
  echo "export const feat = 1;" > src/payments/feat.ts
  git add . && git -c user.name=t -c user.email=t@t commit -q -m "feat-x"
  git checkout -q main
  echo "export const upstream = 1;" > src/payments/upstream_only.ts
  git add . && git -c user.name=t -c user.email=t@t commit -q -m "main advance"
  git checkout -q feat-x
)
run_in "$REPO_TS" --base main
check "merge-base: incluye archivo de feat-x" contains "$OUT" "src/payments/feat.ts"
check "merge-base: excluye cambio solo en main" lacks "$OUT" "src/payments/upstream_only.ts"

# --- 5. Sin archivos de producción cambiados -> sale 0 con mensaje
run_in "$REPO_RS" --base HEAD
check "sin cambios: sale con 0" test "$CODE" -eq 0
check "sin cambios: informa ausencia de archivos" contains "$OUT" "No hay archivos de producción cambiados"

# --- 6. Sin herramienta detectada -> sale 3 con sugerencias
REPO_EMPTY="$WORK/empty-repo"
init_repo "$REPO_EMPTY"
run_in "$REPO_EMPTY" --base main
check "sin herramienta: sale con 3" test "$CODE" -eq 3
check "sin herramienta: muestra sugerencias" contains "$ERR" "@stryker-mutator/core"

# --- 7. Referencia base inexistente -> sale 2
run_in "$REPO_TS" --base refs/heads/no-existe
check "base inválida: sale con 2" test "$CODE" -eq 2
check "base inválida: explica error" contains "$ERR" "no existe"

# --- 8. Ayuda -h -> sale 0
run_in "$REPO_TS" -h
check "ayuda: sale con 0" test "$CODE" -eq 0
check "ayuda: muestra uso" contains "$OUT" "mutation-scope.sh"


# --- 7. Untracked files, subdirectories, invalid regex and unscoped --run.
REPO_NEW="$WORK/untracked-repo"
init_repo "$REPO_NEW"
echo '{"devDependencies":{"@stryker-mutator/core":"1.0.0"}}' > "$REPO_NEW/package.json"
mkdir -p "$REPO_NEW/src/payments"
echo "export const pay = 1;" > "$REPO_NEW/src/payments/pay.ts"
(cd "$REPO_NEW" && git add . && git -c user.name=t -c user.email=t@t commit -q -m "base")
echo "export const neu = 1;" > "$REPO_NEW/src/payments/untracked.ts"
run_in "$REPO_NEW" --base HEAD
check "untracked: includes new production file" contains "$OUT" "src/payments/untracked.ts"
check "untracked: exits 0" test "$CODE" -eq 0
run_in "$REPO_NEW/src" --base HEAD --tool stryker
check "subdir: reports path relative to cwd" contains "$OUT" "payments/untracked.ts"
check "subdir: exits 0" test "$CODE" -eq 0
run_in "$REPO_NEW" --base HEAD --include '['
check "invalid --include regex: exits 2" test "$CODE" -eq 2
check "invalid --include regex: explains" contains "$ERR" "expresión regular válida"

REPO_MUT="$WORK/mutmut-reject"
init_repo "$REPO_MUT"
printf '[tool.mutmut]\nsource_paths = ["app.py"]\n' > "$REPO_MUT/pyproject.toml"
echo "def f(): return 1" > "$REPO_MUT/app.py"
(cd "$REPO_MUT" && git add . && git -c user.name=t -c user.email=t@t commit -q -m "py")
run_in "$REPO_MUT" --base HEAD~1 --run
check "mutmut --run: rejects unscoped run" test "$CODE" -eq 2
check "mutmut --run: explains" contains "$ERR" "no permite acotar"

REPO_GRADLE="$WORK/gradle-pitest"
init_repo "$REPO_GRADLE"
echo "plugins { id 'info.solidsoft.pitest' }" > "$REPO_GRADLE/build.gradle"
mkdir -p "$REPO_GRADLE/src/main/java/demo"
echo "class A {}" > "$REPO_GRADLE/src/main/java/demo/A.java"
(cd "$REPO_GRADLE" && git add . && git -c user.name=t -c user.email=t@t commit -q -m "gradle")
run_in "$REPO_GRADLE" --base HEAD~1 --run
check "gradle pitest --run: rejects unscoped run" test "$CODE" -eq 2
check "gradle pitest --run: explains" contains "$ERR" "no recibe el alcance"

echo "mutation_scope_test: $passed passed, $failed failed"
(( failed == 0 ))
