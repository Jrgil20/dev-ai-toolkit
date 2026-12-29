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

commit_all() { (cd "$1" && git add . && git -c user.name=t -c user.email=t@t commit -q -m "$2"); }
has_line() { grep -qxF -- "$2" <<< "$1"; }

# --- 9. Subdirectorio y nombres no ASCII: la ruta exacta, también en archivos con seguimiento.
echo "export const pay = 2;" > "$REPO_NEW/src/payments/pay.ts"
echo "export const n = 1;" > "$REPO_NEW/src/payments/año nuevo.ts"
echo "export const q = 1;" > "$REPO_NEW/src/payments/q\"x.ts"
commit_all "$REPO_NEW" "names"
echo "export const n = 2;" > "$REPO_NEW/src/payments/año nuevo.ts"
echo "export const z = 1;" > "$REPO_NEW/src/payments/señal.ts"
run_in "$REPO_NEW/src" --base HEAD~1 --tool stryker
check "subdir: tracked file relative to cwd" has_line "$OUT" "  - payments/pay.ts"
check "subdir: untracked file relative to cwd" has_line "$OUT" "  - payments/untracked.ts"
check "non-ASCII name: tracked, not quoted" has_line "$OUT" "  - payments/año nuevo.ts"
check "non-ASCII name: untracked, not quoted" has_line "$OUT" "  - payments/señal.ts"
check "name with a double quote: not dropped" has_line "$OUT" "  - payments/q\"x.ts"

# --- 10. cargo-mutants: el diff incluye archivos sin git add y no toca el repo del usuario.
mkdir -p "$WORK/cargobin"
cat > "$WORK/cargobin/cargo" <<STUB
#!/usr/bin/env bash
printf '%s\n' "\$*" > "$WORK/cargo.args"
cp "\${@: -1}" "$WORK/cargo.diff"
exit "\${STUB_CARGO_RC:-0}"
STUB
chmod +x "$WORK/cargobin/cargo"
run_cargo() {  # run_cargo <dir> [args...]: sets DIFF
  rm -f "$WORK/cargo.diff" "$WORK/cargo.args"
  local dir="$1"; shift
  PATH="$WORK/cargobin:$PATH" run_in "$dir" "$@" --run
  DIFF="$(cat "$WORK/cargo.diff" 2>/dev/null)"
}
git_state() { (cd "$1" && find .git -type f ! -name index -print | LC_ALL=C sort; cksum < .git/index; git status --porcelain); }

REPO_CM="$WORK/cargo new"
# Not init_repo: its empty README.md would put the empty blob in the repo.
git init -q -b main "$REPO_CM"
mkdir -p "$REPO_CM/crate one/src/sub"
printf '[package]\nname = "x"\n' > "$REPO_CM/crate one/Cargo.toml"
printf 'pub fn a() -> i32 { 1 }\n' > "$REPO_CM/crate one/src/lib.rs"
printf 'pub fn u() -> i32 { 1 }\n' > "$REPO_CM/crate one/src/untouched.rs"
commit_all "$REPO_CM" "crate"
# Marking a new file writes the empty blob; without it in the repo, a leaked write shows.
check "cargo new file: repo starts without the empty blob" \
  test -z "$(cd "$REPO_CM" && git cat-file -t e69de29bb2d1d6434b8b29ae775ad8c2e48c5391 2>/dev/null)"
printf 'pub fn only_new() -> i32 { 7 }\n' > "$REPO_CM/crate one/src/new.rs"
STATE="$(git_state "$REPO_CM")"
run_cargo "$REPO_CM/crate one" --base HEAD --tool cargo-mutants
check "cargo new file: exits 0" test "$CODE" -eq 0
check "cargo new file: diff has its content" has_line "$DIFF" "+pub fn only_new() -> i32 { 7 }"
check "cargo new file: path relative to the crate" has_line "$DIFF" "+++ b/src/new.rs"
check "cargo new file: marked as new" has_line "$DIFF" "--- /dev/null"
check "cargo new file: user's .git unchanged" test "$(git_state "$REPO_CM")" = "$STATE"
check "cargo new file: still untracked" contains "$(cd "$REPO_CM" && git status --porcelain)" "?? "

printf 'pub fn a() -> i32 { 2 }\n' > "$REPO_CM/crate one/src/lib.rs"
printf 'pub fn senal() -> i32 { 3 }\n' > "$REPO_CM/crate one/src/sub/señal con espacio.rs"
printf 'pub fn b() -> i32 { 4 }\n' > "$REPO_CM/crate one/src/[b].rs"
printf 'pub fn s() -> i32 { 5 }\n' > "$REPO_CM/crate one/src/staged.rs"
printf 'fn t() {}\n' > "$REPO_CM/crate one/src/x_test.rs"
(cd "$REPO_CM" && git add "crate one/src/staged.rs" && git config diff.noprefix true && git config color.ui always && git config diff.external false)
STATE="$(git_state "$REPO_CM")"
run_cargo "$REPO_CM/crate one" --base HEAD --tool cargo-mutants
check "cargo mixed: exits 0" test "$CODE" -eq 0
check "cargo mixed: tracked change keeps the old line" has_line "$DIFF" "-pub fn a() -> i32 { 1 }"
check "cargo mixed: tracked change" has_line "$DIFF" "+pub fn a() -> i32 { 2 }"
check "cargo mixed: untracked file" has_line "$DIFF" "+++ b/src/new.rs"
check "cargo mixed: name with ñ and spaces" has_line "${DIFF//$'\t'/}" "+++ b/src/sub/señal con espacio.rs"
check "cargo mixed: glob characters are literal" has_line "$DIFF" "+++ b/src/[b].rs"
check "cargo mixed: staged file" has_line "$DIFF" "+++ b/src/staged.rs"
check "cargo mixed: test files stay out" lacks "$DIFF" "x_test.rs"
check "cargo mixed: unchanged files stay out" lacks "$DIFF" "untouched.rs"
check "cargo mixed: user's .git unchanged" test "$(git_state "$REPO_CM")" = "$STATE"
check "cargo mixed: plan warns that the example omits new files" contains "$OUT" "sin 'git add'"

# As a glob, [b].rs would also match b.rs, which --include left out.
echo 'pub fn plain_b() {}' > "$REPO_CM/crate one/src/b.rs"
(cd "$REPO_CM/crate one" && git add src/b.rs)
run_cargo "$REPO_CM/crate one" --base HEAD --tool cargo-mutants --include '\[b\]'
check "cargo glob name: selected file is in the diff" has_line "$DIFF" "+++ b/src/[b].rs"
check "cargo glob name: does not pull in b.rs" lacks "$DIFF" "plain_b"
(cd "$REPO_CM/crate one" && git rm -qf --cached src/b.rs && rm src/b.rs)
run_cargo "$REPO_CM/crate one/src" --base HEAD --tool cargo-mutants --include 'new'
check "cargo from src/: path relative to the crate, not to cwd" has_line "$DIFF" "+++ b/src/new.rs"
printf '[workspace]\nmembers = ["crate one"]\n' > "$REPO_CM/Cargo.toml"
run_cargo "$REPO_CM/crate one" --base HEAD --tool cargo-mutants --include 'new'
check "cargo workspace member: path relative to the workspace" has_line "${DIFF//$'\t'/}" "+++ b/crate one/src/new.rs"
STUB_CARGO_RC=2 run_cargo "$REPO_CM/crate one" --base HEAD --tool cargo-mutants
check "cargo failure: not reported as success" test "$CODE" -ne 0

mkdir -p "$WORK/gitbin"
REAL_GIT="$(command -v git)"
cat > "$WORK/gitbin/git" <<STUB
#!/usr/bin/env bash
case " \$* " in *" --src-prefix=a/ "*) exit \${STUB_DIFF_RC:-0} ;; esac
exec "$REAL_GIT" "\$@"
STUB
chmod +x "$WORK/gitbin/git"
for rc in 0 128; do
  STUB_DIFF_RC=$rc PATH="$WORK/gitbin:$PATH" run_cargo "$REPO_CM/crate one" --base HEAD --tool cargo-mutants
  check "cargo diff empty or failed (git $rc): exits 2" test "$CODE" -eq 2
  check "cargo diff empty or failed (git $rc): cargo does not run" test ! -e "$WORK/cargo.args"
done

# --- 11. Pegar el comando impreso no ejecuta código de un nombre de archivo.
paste_plan() {  # paste_plan <dir> <first words of the command>: runs the printed line with stubs
  local line
  line="$(grep -F -- "$2" <<< "$OUT" | head -n 1)"
  line="${line#*ejemplo: }"
  if [[ "$line" == *"))" ]]; then line="${line%)}"; fi
  (cd "$1" && PATH="$WORK/cargobin:$WORK/npxbin:$PATH" bash -c "$line") >/dev/null 2>&1
}
mkdir -p "$WORK/npxbin"
printf '#!/usr/bin/env bash\nprintf "%%s" "${@: -1}" > "%s"\n' "$WORK/npx.last" > "$WORK/npxbin/npx"
chmod +x "$WORK/npxbin/npx"
REPO_EVIL="$WORK/evil"
init_repo "$REPO_EVIL"
echo '{"devDependencies":{"@stryker-mutator/core":"1.0.0"}}' > "$REPO_EVIL/package.json"
printf '[package]\n' > "$REPO_EVIL/Cargo.toml"
for ext in ts rs; do
  echo "x" > "$REPO_EVIL/\$(touch PWN).$ext"
  echo "x" > "$REPO_EVIL/it's \`touch PWN\`\"; touch PWN;.$ext"
done
commit_all "$REPO_EVIL" "evil"
run_in "$REPO_EVIL" --base HEAD~1 --tool stryker
paste_plan "$REPO_EVIL" "stryker run"
check "printed stryker command: runs no code from names" test ! -e "$REPO_EVIL/PWN"
check "printed stryker command: names arrive intact" test "$(cat "$WORK/npx.last" 2>/dev/null)" = \
  "\$(touch PWN).ts,it's \`touch PWN\`\"; touch PWN;.ts"
run_in "$REPO_EVIL" --base HEAD~1 --tool cargo-mutants
rm -f "$WORK/cargo.diff"
paste_plan "$REPO_EVIL" "ejemplo:"
check "printed cargo example: runs no code from names" test ! -e "$REPO_EVIL/PWN"
check "printed cargo example: diff has both files" test "$(grep -c '^+x$' "$WORK/cargo.diff" 2>/dev/null)" = 2

echo "mutation_scope_test: $passed passed, $failed failed"
(( failed == 0 ))
