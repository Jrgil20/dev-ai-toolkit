#!/usr/bin/env bash
# Tests for install.sh (arguments, stack detection, symlink resolution).
# Run: bash tests/install_test.sh   (no network; temp HOME; dry-run only)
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
check "stack con espacios: incluye react" contains "$OUT" "[react]"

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
check "deps: detects supabase only" contains "$OUT" "Stacks detectados en $WORK/proj2: supabase"

mkdir -p "$WORK/proj3"
cat > "$WORK/proj3/pyproject.toml" <<'TOML'
[project]
name = "x"
dependencies = ["supabase>=2"]
TOML
run_install "$WORK/proj3" "$WORK/home5" --project --stack auto --dry-run
check "pyproject: detects supabase" contains "$OUT" "Stacks detectados en $WORK/proj3: supabase"

echo "install_test: $passed passed, $failed failed"
(( failed == 0 ))
