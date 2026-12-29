#!/usr/bin/env bash
# Tests for install.sh (arguments, stack detection, symlink resolution).
# Run: bash tests/install_test.sh   (no network; temp HOME; real links only inside $WORK)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL="$ROOT/install.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

run_install() {  # run_install <dir> <home> [args...]
  local dir="$1" home="$2"; shift 2
  OUT="$(cd "$dir" && HOME="$home" bash "$INSTALL" "$@" 2>"$WORK/stderr")"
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

mkdir -p "$WORK/proj1"
# --- --stack without a value must fail instead of turning --dry-run into a real install.
run_install "$WORK/proj1" "$WORK/home1" --stack --dry-run
check "--stack --dry-run: sale 2" test "$CODE" -eq 2
check "--stack --dry-run: pide un valor" contains "$ERR" "--stack requiere un valor"
check "--stack --dry-run: no crea .claude" test ! -e "$WORK/home1/.claude"
run_install "$WORK/proj1" "$WORK/home1" --stack foo --dry-run
check "--stack desconocido: sale 2" test "$CODE" -eq 2
check "--stack desconocido: explica" contains "$ERR" "stack desconocido"
run_install "$WORK/proj1" "$WORK/home1" --dry-run
check "dry-run normal: sale 0" test "$CODE" -eq 0
check "dry-run normal: no crea .claude" test ! -e "$WORK/home1/.claude"
check "dry-run normal: lista skills" contains "$OUT" "[DRY]  skill code-review"

# --- --stack with spaces and valid stacks (only checks the plan; no writes).
run_install "$WORK/proj1" "$WORK/home1" --project --stack "supabase, react" --dry-run
check "stack con espacios: sale 0" test "$CODE" -eq 0
check "stack con espacios: incluye ambos stacks" contains "$OUT" "stacks: supabase,react"
# Valid with or without initialised submodules (it plans the link or the download).
check "stack con espacios: planifica el pack de react" contains "$OUT" "external/vercel"

# --- Broken symlink gets a specific warning.
mkdir -p "$WORK/home2/.claude/skills"
ln -s /nonexistent/old "$WORK/home2/.claude/skills/code-review"
run_install "$WORK/proj1" "$WORK/home2" --dry-run
check "broken symlink: warns" contains "$OUT" "enlace roto"

# --- Invoked through a symlink, it resolves the real repository (agents are listed).
ln -s "$INSTALL" "$WORK/install-link.sh"
OUT="$(cd "$WORK/proj1" && HOME="$WORK/home3" bash "$WORK/install-link.sh" --dry-run 2>"$WORK/stderr")"
CODE=$?
check "symlink invocation: sale 0" test "$CODE" -eq 0
check "symlink invocation: lists agents" contains "$OUT" "agent code-reviewer"

# --- Stack detection reads real dependency sections, not keywords/description.
mkdir -p "$WORK/proj2"
cat > "$WORK/proj2/package.json" <<'JSON'
{"name":"x","keywords":["react"],"description":"react app","dependencies":{"@supabase/supabase-js":"^2"}}
JSON
run_install "$WORK/proj2" "$WORK/home4" --project --stack auto --dry-run
check "deps: detects supabase only" test "$(sed -n 's/^Stacks detectados en .*: //p' <<<"$OUT")" = supabase

mkdir -p "$WORK/proj3"
cat > "$WORK/proj3/pyproject.toml" <<'TOML'
[project]
name = "x"
dependencies = ["supabase>=2"]
TOML
run_install "$WORK/proj3" "$WORK/home5" --project --stack auto --dry-run
check "pyproject: detects supabase" contains "$OUT" "Stacks detectados en $WORK/proj3: supabase"

# --- --stack: empty or blank values never fall back to "install everything".
for value in "" " " $'\t' "," " , " "react,,supabase" $'react\nfoo' "react supabase"; do
  for form in split joined; do
    rm -rf "$WORK/proj-blank" "$WORK/home-blank"; mkdir -p "$WORK/proj-blank"
    if [[ "$form" == split ]]; then
      run_install "$WORK/proj-blank" "$WORK/home-blank" --project --stack "$value"
    else
      run_install "$WORK/proj-blank" "$WORK/home-blank" --project "--stack=$value"
    fi
    label="--stack inválido ($form) $(printf '%q' "$value")"
    check "$label: sale 2" test "$CODE" -eq 2
    check "$label: explica" contains "$ERR" "Error:"
    check "$label: no instala" test ! -e "$WORK/proj-blank/.claude"
  done
done
run_install "$WORK/proj1" "$WORK/home1" --project --stack react,,supabase --dry-run
check "elemento vacío en la lista: lo explica" contains "$ERR" "contiene un valor vacío"
run_install "$WORK/proj1" "$WORK/home1" --project --stack= --dry-run
check "--stack=: pide un valor" contains "$ERR" "--stack requiere un valor"
run_install "$WORK/proj1" "$WORK/home1" --project --stack=--dry-run
check "--stack=--dry-run: pide un valor" contains "$ERR" "--stack requiere un valor"
run_install "$WORK/proj1" "$WORK/home1" --project --stack $' supabase ,\treact, ' --dry-run
check "stack recortado: sale 0" test "$CODE" -eq 0
check "stack recortado: solo los packs pedidos" contains "$OUT" "stacks: supabase,react"

# --- Stack detection, in three environments: tomllib, Python without tomllib, no python3.
REAL_PY="$(command -v python3)"
mkdir -p "$WORK/bin-old" "$WORK/bin-none"
cat > "$WORK/bin-old/python3" <<SH
#!/usr/bin/env bash
# Simulates Python < 3.11: same interpreter, but importing tomllib fails.
exec "$REAL_PY" -I -c 'import sys; sys.modules["tomllib"] = None; exec(sys.stdin.read())'
SH
chmod +x "$WORK/bin-old/python3"
for tool in bash dirname basename pwd readlink git awk sed grep sort paste cat head tr mkdir ln; do
  tool_path="$(type -P "$tool")" && ln -s "$tool_path" "$WORK/bin-none/$tool"
done

detected() {  # detected <env> <dir>: prints the detected stacks
  local path="$PATH"
  case "$1" in
    old) path="$WORK/bin-old:$PATH" ;;
    none) path="$WORK/bin-none" ;;
  esac
  (cd "$2" && PATH="$path" HOME="$WORK/home-detect" "$BASH" "$INSTALL" --project --stack auto --dry-run 2>/dev/null) |
    sed -n 's/^Stacks detectados en .*: //p'
}
expect_stack() {  # expect_stack <case> <file> <expected>; content on stdin
  local dir="$WORK/detect/$1" got code env
  mkdir -p "$dir"; cat > "$dir/$2"
  for env in tomllib old none; do
    got="$(detected "$env" "$dir")"
    code=$?   # the installer's own code, thanks to pipefail
    check "detección ($env) $1: código esperado 0, obtenido $code" test "$code" -eq 0
    check "detección ($env) $1: texto esperado '$3', obtenido '$got'" test "$got" = "$3"
  done
}

# Self-test: an installer that prints the right stacks but exits 7 must fail only the code check.
printf '#!/usr/bin/env bash\n"$BASH" %q "$@"\nexit 7\n' "$INSTALL" > "$WORK/exit7.sh"
self="$(INSTALL="$WORK/exit7.sh"; passed=0; failed=0
  expect_stack exit7 requirements.txt supabase <<<supabase
  echo "passed=$passed failed=$failed")"
for env in tomllib old none; do
  check "autoprueba ($env): detecta el código 7" contains "$self" \
    "FAIL: detección ($env) exit7: código esperado 0, obtenido 7"
done
check "autoprueba: ningún fallo de texto" lacks "$self" "exit7: texto"
check "autoprueba: 3 textos bien y 3 códigos mal" contains "$self" "passed=3 failed=3"

expect_stack pep621 pyproject.toml supabase <<<$'[project]\ndependencies = ["supabase>=2"]'
expect_stack pep621-multiline pyproject.toml supabase <<<$'[project]\ndependencies = [ # nota ]\n  "flask",\n  \'Supabase[x]>=2 ; python_version > "3.9"\',\n]'
expect_stack optional pyproject.toml supabase <<<$'[project.optional-dependencies]\ndb = ["supabase~=2.0"]'
expect_stack groups pyproject.toml supabase <<<$'[dependency-groups]\ndev = [{include-group = "x"}, "supabase"]\nx = []'
expect_stack poetry pyproject.toml supabase <<<$'[tool.poetry.dependencies]\npython = "^3.11"\nsupabase = "^2.0"'
expect_stack poetry-group pyproject.toml supabase <<<$'[tool.poetry.group.dev.dependencies]\nsupabase = {version = "^2", optional = true}'
expect_stack poetry-subtable pyproject.toml supabase <<<$'[tool.poetry.dependencies.supabase]\nversion = "^2"'
expect_stack toml-crlf pyproject.toml supabase <<<$'[project]\r\ndependencies = [\r\n  "supabase",\r\n]\r'
expect_stack toml-noise pyproject.toml ninguno <<'TOML'
# supabase
[project]
name = "supabase"
keywords = ["supabase"]
description = """
dependencies = ["supabase"]
"""
dependencies = [
  "my-supabase>=1",  # "supabase"
  "supabase-lite",
  "flask[supabase]",
]
[tool.poetry.group.supabase.dependencies]
flask = {extras = ["supabase"]}
[dependency-groups]
supabase = [{include-group = "supabase"}]
[tool.otro]
dependencies = ["supabase"]
TOML
expect_stack req-crlf requirements.txt supabase <<<$'flask\r\nsupabase\r\nrequests\r'
expect_stack req-extras requirements.txt supabase <<<'supabase[x]>=2 ; python_version > "3.9"  # nota'
expect_stack req-url requirements.txt supabase <<<'supabase@ https://example.invalid/x.whl'
expect_stack req-noise requirements.txt ninguno <<<$'# supabase\nmy-supabase>=1\nsupabase-lite\n-r supabase\nflask  # supabase\n./supabase'
expect_stack js-noise package.json ninguno <<<'{"name":"react","keywords":["react"],"scripts":{"vercel":"x","react":"y"},"x":{"dependencies":{"react":"1"}},"description":"\"dependencies\":{\"react\":1}","dependencies":{"netlify-cms-app":"1","my-supabase":"1"}}'
expect_stack js-all package.json "supabase,netlify,vercel,react" <<<$'{\n "dependencies": {"react": "19", "@supabase/supabase-js": "2"},\n "devDependencies": {\n  "vercel": "1",\n  "netlify-cli": "1"\n }\n}'
expect_stack js-bom package.json react <<<$'\xef\xbb\xbf{"dependencies":{"react":"1"}}'

mkdir -p "$WORK/broken"; printf '{"dependencies":' > "$WORK/broken/package.json"
printf '[project\n' > "$WORK/broken/pyproject.toml"
run_install "$WORK/broken" "$WORK/home-broken" --project --stack auto --dry-run
check "archivos ilegibles: avisa de package.json" contains "$ERR" "no se pudo leer package.json"
check "archivos ilegibles: sin traza" lacks "$ERR" "Traceback"

# --- Nothing from the inspected project is ever executed (sys.path must exclude it).
HOSTILE="$WORK/hostile"; mkdir -p "$HOSTILE"
for module in json re sys tomllib codecs encodings site sitecustomize usercustomize io os; do
  printf 'open(%s, "a").write("%s\\n")\n' "'$WORK/PWNED'" "$module" > "$HOSTILE/$module.py"
done
printf '{"dependencies":{"react":"1"}}' > "$HOSTILE/package.json"
printf '[project]\ndependencies = ["supabase"]\n' > "$HOSTILE/pyproject.toml"
for mode in --dry-run real; do
  args=(--project --stack auto --no-external); [[ "$mode" == real ]] || args+=("$mode")
  for pythonpath in "" "$HOSTILE" "."; do
    rm -f "$WORK/PWNED"
    OUT="$(cd "$HOSTILE" && PYTHONPATH="$pythonpath" HOME="$WORK/home-hostile" bash "$INSTALL" "${args[@]}" 2>"$WORK/stderr")"
    CODE=$?
    check "proyecto hostil ($mode, PYTHONPATH='$pythonpath'): sale 0" test "$CODE" -eq 0
    check "proyecto hostil ($mode, PYTHONPATH='$pythonpath'): no ejecuta módulos" test ! -e "$WORK/PWNED"
    check "proyecto hostil ($mode, PYTHONPATH='$pythonpath'): detecta igual" contains "$OUT" ": supabase,react"
  done
done

# --- A clone reached through a symlinked directory recognises its own links.
ln -s "$ROOT" "$WORK/clone-link"
mkdir -p "$WORK/home-clone/.claude/skills" "$WORK/other/code-review"
ln -s "$WORK/clone-link/skills/code-review" "$WORK/home-clone/.claude/skills/code-review"
ln -s "$WORK/other/code-review" "$WORK/home-clone/.claude/skills/test-strategy"
run_install "$WORK/proj1" "$WORK/home-clone" --dry-run
check "clon vía symlink: reconoce el enlace propio" contains "$OUT" "[OK]   skill code-review ya enlazado"
check "clon vía symlink: un enlace ajeno sigue siendo colisión" contains "$OUT" "[WARN] skill test-strategy: ya existe"

# --- CDPATH must not corrupt REPO_DIR; an install without skills is an error.
OUT="$(cd "$ROOT/.." && CDPATH=".:$PWD" HOME="$WORK/home-cdpath" bash "$(basename "$ROOT")/install.sh" --dry-run 2>&1)"
check "CDPATH: lista skills" contains "$OUT" "[DRY]  skill code-review"
check "CDPATH: lista agentes" contains "$OUT" "[DRY]  agent code-reviewer"
mkdir -p "$WORK/empty [x]"; cp "$INSTALL" "$WORK/empty [x]/install.sh"
OUT="$(cd "$WORK/proj1" && HOME="$WORK/home-empty" bash "$WORK/empty [x]/install.sh" 2>&1)"; CODE=$?
check "sin skills: sale 1" test "$CODE" -eq 1
check "sin skills: no crea .claude" test ! -e "$WORK/home-empty/.claude"
mkdir -p "$WORK/empty [x]/skills/uno"; : > "$WORK/empty [x]/skills/uno/SKILL.md"
OUT="$(cd "$WORK/proj1" && HOME="$WORK/home-empty" bash "$WORK/empty [x]/install.sh" --dry-run 2>&1)"
check "ruta con corchetes: lista el skill" contains "$OUT" "[DRY]  skill uno"

echo "install_test: $passed passed, $failed failed"
(( failed == 0 ))
