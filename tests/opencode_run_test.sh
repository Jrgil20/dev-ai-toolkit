#!/usr/bin/env bash
# Tests for skills/opencode/scripts/opencode-run.sh.
# Run: bash tests/opencode_run_test.sh   (no network, no real opencode: a stub replaces it)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/opencode/scripts/opencode-run.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
OUT=""
ERR=""
CODE=0

mkdir -p "$WORK/bin" "$WORK/repo"
cat >"$WORK/bin/opencode" <<'STUB'
#!/usr/bin/env bash
if [ "${STUB_SLEEP:-0}" != 0 ]; then sleep "$STUB_SLEEP"; fi
if [ "${STUB_GEO:-0}" = 1 ]; then
  echo "Error: This model is not available in your country"
  exit 1
fi
[ -n "${STUB_STDERR:-}" ] && echo "$STUB_STDERR" >&2
echo "PWD: $(pwd)"
echo "DEPTH: ${OPENCODE_DELEGATION_DEPTH:-unset}/${DELEGATION_DEPTH:-unset}"
echo "ARGS: $*"
exit "${STUB_EXIT:-0}"
STUB
chmod +x "$WORK/bin/opencode"

run() {  # run <env assignments...> -- <wrapper args...>: sets OUT, ERR and CODE
  local envs=()
  while [ "$1" != "--" ]; do envs+=("$1"); shift; done
  shift
  OUT="$(env -u OPENCODE_HARD_TIMEOUT -u OPENCODE_MODEL_FAST -u OPENCODE_MODEL_MID \
    -u OPENCODE_MODEL_HEAVY -u OPENCODE_MODEL_HEAVY_ALT -u OPENCODE_MODEL_FREE \
    -u OPENCODE_SERVER -u OPENCODE_DELEGATION_DEPTH -u DELEGATION_DEPTH \
    -u OPENCODE_MAX_DEPTH -u OPENCODE_ALLOW_AUTO_IN_PLACE \
    PATH="$WORK/bin:$PATH" "${envs[@]}" bash "$SCRIPT" "$@" 2>"$WORK/stderr")"
  CODE=$?
  ERR="$(cat "$WORK/stderr")"
}

check() {  # check <description> <command...>
  local desc="$1"; shift
  if "$@"; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "FAIL: $desc"
  fi
}

# Default tier is fast (deepseek-v4.1-flash) with --archived.
run -- "hello"
check "default exits 0" [ "$CODE" -eq 0 ]
check "default uses fast model and --archived" grep -qF "ARGS: run --archived -m opencode-go/deepseek-v4.1-flash hello" <<<"$OUT"

# Mid tier routes to kimi-k3.
run -- --tier mid "explore repo"
check "mid tier exits 0" [ "$CODE" -eq 0 ]
check "mid tier uses kimi-k3" grep -qF "ARGS: run --archived -m opencode-go/kimi-k3 explore repo" <<<"$OUT"

# Heavy tier routes to gpt-6-luna; heavy-alt routes to kimi-k3.1-pro.
run -- --tier heavy "debug race"
check "heavy tier uses gpt-6-luna" grep -qF "ARGS: run --archived -m opencode-go/gpt-6-luna debug race" <<<"$OUT"
run -- --tier=heavy-alt "design system"
check "heavy-alt tier uses kimi-k3.1-pro" grep -qF "ARGS: run --archived -m opencode-go/kimi-k3.1-pro design system" <<<"$OUT"

# Free tier routes to deepseek-v4.1-flash-free and honors env override.
run -- --tier free "draft commit"
check "free tier uses deepseek-v4.1-flash-free" grep -qF "ARGS: run --archived -m opencode/deepseek-v4.1-flash-free draft commit" <<<"$OUT"
run OPENCODE_MODEL_FREE=opencode/mimo-v2.6-flash-free -- --tier free "draft commit"
check "free tier honors OPENCODE_MODEL_FREE" grep -qF "ARGS: run --archived -m opencode/mimo-v2.6-flash-free draft commit" <<<"$OUT"

# Explicit -m/--model works and does not inject default tier model.
run -- -m opencode/big-pickle "hi"
check "explicit -m exits 0" [ "$CODE" -eq 0 ]
check "explicit -m forwarded without duplicate" grep -qF "ARGS: run --archived -m opencode/big-pickle hi" <<<"$OUT"

# Combining --tier and -m is rejected with 64.
run -- --tier mid -m opencode-go/kimi-k3 "hi"
check "tier + -m exits 64" [ "$CODE" -eq 64 ]
check "tier + -m explains conflict" grep -qF "cannot combine --tier with -m/--model" <<<"$ERR"

# Unknown or explicitly empty tier is rejected with 64.
run -- --tier ultra "hi"
check "unknown tier exits 64" [ "$CODE" -eq 64 ]
run -- --tier= "hi"
check "empty --tier= exits 64" [ "$CODE" -eq 64 ]
run -- --tier "" "hi"
check "empty --tier arg exits 64" [ "$CODE" -eq 64 ]

# --no-archive and -c/-s omit --archived.
run -- --no-archive "hi"
check "--no-archive omits --archived" grep -qF "ARGS: run -m opencode-go/deepseek-v4.1-flash hi" <<<"$OUT"
run -- -c "follow up"
check "-c omits --archived" grep -qF "ARGS: run -m opencode-go/deepseek-v4.1-flash -c follow up" <<<"$OUT"
run -- -s sess_123 "follow up"
check "-s omits --archived" grep -qF "ARGS: run -m opencode-go/deepseek-v4.1-flash -s sess_123 follow up" <<<"$OUT"

# --dir runs inside target directory; missing dir exits 64.
run -- --dir "$WORK/repo" "hi"
check "--dir changes cwd" grep -qF "PWD: $WORK/repo" <<<"$OUT"
run -- --dir "$WORK/nope" "hi"
check "missing --dir exits 64" [ "$CODE" -eq 64 ]

# Geo-restricted model error maps to exit 66 with actionable message.
run STUB_GEO=1 -- -m opencode/beam-free "hi"
check "geo-restriction exits 66" [ "$CODE" -eq 66 ]
check "geo-restriction suggests --tier free" grep -qF "geo-restricted" <<<"$ERR"

# Non-zero exit propagates and reports code.
run STUB_EXIT=3 -- "hi"
check "exit code propagates" [ "$CODE" -eq 3 ]
check "exit code reported" grep -qF "opencode exited with code 3" <<<"$ERR"

# Invalid timeout rejected with 64; leading-zero decimal handled safely.
run OPENCODE_HARD_TIMEOUT=5 -- "hi"
check "too-small timeout exits 64" [ "$CODE" -eq 64 ]
run OPENCODE_HARD_TIMEOUT=abc -- "hi"
check "non-numeric timeout exits 64" [ "$CODE" -eq 64 ]
# Leading-zero decimal handled safely.
run OPENCODE_HARD_TIMEOUT=018 -- "hi"
check "leading-zero timeout accepted as decimal" [ "$CODE" -eq 0 ]

# Recursion guard: increments depth and blocks depth >= max with exit 67.
run -- "hi"
check "depth incremented to 1" grep -qF "DEPTH: 1/1" <<<"$OUT"
run OPENCODE_DELEGATION_DEPTH=1 -- "hi"
check "recursive delegation exits 67" [ "$CODE" -eq 67 ]
check "recursive delegation explains refusal" grep -qF "refusing recursive delegation" <<<"$ERR"
run DELEGATION_DEPTH=1 -- "hi"
check "generic DELEGATION_DEPTH also exits 67" [ "$CODE" -eq 67 ]

# --auto requires worktree unless explicitly allowed in place.
run -- --auto "edit files"
check "--auto without worktree exits 64" [ "$CODE" -eq 64 ]
check "--auto explains worktree requirement" grep -qF "requires worktree isolation" <<<"$ERR"
run -- --auto -w fix-auth "edit files"
check "--auto with -w exits 0" [ "$CODE" -eq 0 ]
check "--auto with -w forwards flags" grep -qF -- "--auto -w fix-auth edit files" <<<"$OUT"
run OPENCODE_ALLOW_AUTO_IN_PLACE=1 -- --auto "edit files"
check "--auto with opt-in exits 0" [ "$CODE" -eq 0 ]
run -- --auto=fix-auth "edit files"
check "--auto=slug without worktree exits 64" [ "$CODE" -eq 64 ]
run -- -- --auto "edit files"
check "-- --auto without worktree exits 64" [ "$CODE" -eq 64 ]
run -- -w fix-auth -- --auto "edit files"
check "-- --auto with worktree exits 0" [ "$CODE" -eq 0 ]
check "-- forwarded with --auto" grep -qF -- "-w fix-auth -- --auto edit files" <<<"$OUT"

# OPENCODE_SERVER injects --server unless caller overrides with --standalone or --server.
run OPENCODE_SERVER=http://127.0.0.1:4096 -- "hi"
check "OPENCODE_SERVER injects --server" grep -qF "ARGS: run --server http://127.0.0.1:4096 --archived -m opencode-go/deepseek-v4.1-flash hi" <<<"$OUT"
run OPENCODE_SERVER=http://127.0.0.1:4096 -- --standalone "hi"
check "--standalone suppresses OPENCODE_SERVER" grep -qF "ARGS: run --archived -m opencode-go/deepseek-v4.1-flash --standalone hi" <<<"$OUT"

# --format json passes through cleanly.
run -- --format json "hi"
check "--format json forwarded" grep -qF "ARGS: run --archived -m opencode-go/deepseek-v4.1-flash --format json hi" <<<"$OUT"

# Deterministic --gate runs after exit 0 and exits 68 on failure.
run -- --dir "$WORK/repo" --gate "test -d ." "hi"
check "passing --gate exits 0" [ "$CODE" -eq 0 ]
check "passing --gate logs PASSED" grep -qF "gate PASSED" <<<"$ERR"
run -- --dir "$WORK/repo" --gate "echo boom; exit 2" "hi"
check "failing --gate exits 68" [ "$CODE" -eq 68 ]
check "failing --gate includes output" grep -qF "boom" <<<"$ERR"
run -- -w fix-auth --gate "true" "hi"
check "--gate with -w exits 64" [ "$CODE" -eq 64 ]
check "--gate with -w explains the risk" grep -qF "cannot be combined" <<<"$ERR"

# --gate runs with pipefail: a failing check piped into another command must fail.
for gate in "false | tee /dev/null" "false | cat" "exit 3 | cat | cat"; do
  run -- --gate "$gate" "hi"
  check "pipefail gate '$gate' exits 68" [ "$CODE" -eq 68 ]
  check "pipefail gate '$gate' is not PASSED" test "${ERR/gate PASSED/}" = "$ERR"
  run -- --dir "$WORK/repo" --gate "$gate" "hi"
  check "pipefail gate '$gate' with --dir exits 68" [ "$CODE" -eq 68 ]
done
run -- --gate "echo ok | cat" "hi"
check "passing pipeline gate exits 0" [ "$CODE" -eq 0 ]
run -- --gate "" "hi"
check "empty --gate exits 64" [ "$CODE" -eq 64 ]
run -- --gate= "hi"
check "empty --gate= exits 64" [ "$CODE" -eq 64 ]

# Every spelling of -w is rejected with --gate, and opencode never starts.
for spelling in "-w" "--worktree" "--worktree=s" "-w=s" "-ws" "-cw" "-cws" "-cw=s" "-sw" "-xw" "-w=" "-wfix-auth"; do
  run -- --gate "true" "$spelling" "hi"
  check "--gate with $spelling exits 64" [ "$CODE" -eq 64 ]
  check "--gate with $spelling does not run opencode" [ -z "$OUT" ]
  run -- "hi" "$spelling" --gate=true
  check "--gate=... after $spelling exits 64" [ "$CODE" -eq 64 ]
done
run -- -cw s --gate "true" "hi"
check "--gate with '-cw s' exits 64" [ "$CODE" -eq 64 ]

# Values of other options are not mistaken for -w.
accepted() {  # accepted <description> <args...>: the gate runs and the arguments arrive unchanged
  local desc="$1"; shift
  run -- --no-archive -m p/x --gate "true" "$@"
  check "gate allowed: $desc" [ "$CODE" -eq 0 ]
  check "arguments unchanged: $desc" grep -qxF -- "ARGS: run -m p/x $*" <<<"$OUT"
}
accepted "-s with value w" -s w hi
accepted "-s with value -w" -s -w hi
accepted "attached session id" -sses_window hi
accepted "attached session id with =" -s=window hi
accepted "attached file" -fsrc/window.ts hi
accepted "file named w" -f w hi
accepted "title starting with w" --title window hi
accepted "title with = and dash" --title=-ws hi
accepted "group ending in -s takes the next value" -cs -w hi
accepted "prompt after --" -- "-w is broken"
accepted "prompt that mentions -w" "fix the -w flag"
accepted "dash list prompt" "- review window"
run -- --gate "true" -mopencode/window "hi"
check "attached model value is not -w" [ "$CODE" -eq 0 ]
check "attached model value suppresses the default model" grep -qxF -- "ARGS: run --archived -mopencode/window hi" <<<"$OUT"

# An ambiguous spelling never counts as isolation for --auto; a clear one does.
for spelling in "-w=s" "-ws" "-sw" "-cw"; do
  run -- --auto "$spelling" "hi"
  check "--auto with $spelling exits 64" [ "$CODE" -eq 64 ]
done
run -- --auto --worktree=s "hi"
check "--auto with --worktree=s exits 0" [ "$CODE" -eq 0 ]
run -- -cw s "hi"
check "-cw without gate: continues the session (no --archived)" grep -qxF -- "ARGS: run -m opencode-go/deepseek-v4.1-flash -cw s hi" <<<"$OUT"

# Timeout kills hung opencode (skip with OPENCODE_TEST_FAST=1).
if [ "${OPENCODE_TEST_FAST:-0}" != 1 ]; then
  run OPENCODE_HARD_TIMEOUT=11 STUB_SLEEP=30 -- "hi"
  check "hang exits 124" [ "$CODE" -eq 124 ]
  check "hang mentions timeout" grep -qF "did not finish within 11s" <<<"$ERR"
fi

echo "opencode_run_test: $passed passed, $failed failed"
[ "$failed" -eq 0 ]
