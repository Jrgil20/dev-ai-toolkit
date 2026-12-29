#!/usr/bin/env bash
# Run `opencode run` for delegated, non-interactive work with tiered model routing,
# recursion guards, worktree-safe --auto enforcement, optional server reuse, and deterministic gates.
# Usage: opencode-run.sh [--tier fast|mid|heavy|heavy-alt|free] [--dir <path>] [--gate <cmd>] [--no-archive] [opencode run args...]
# The gate runs with pipefail: a pipeline fails when any of its commands fails.
# --gate is rejected (64) with -w/--worktree in any spelling, including -w=slug, -wslug and -cw.
# Env:
#   OPENCODE_HARD_TIMEOUT        Hard timeout in seconds (default: 600, integer 11..86400)
#   OPENCODE_SERVER              Optional running `opencode serve` URL to skip cold-start
#   OPENCODE_MAX_DEPTH           Max nested delegation depth (default: 1)
#   OPENCODE_ALLOW_AUTO_IN_PLACE Set to 1 to allow --auto without -w/--worktree
#   OPENCODE_MODEL_FAST          Default: opencode-go/deepseek-v4.1-flash
#   OPENCODE_MODEL_MID           Default: opencode-go/kimi-k3
#   OPENCODE_MODEL_HEAVY         Default: opencode-go/gpt-6-luna
#   OPENCODE_MODEL_HEAVY_ALT     Default: opencode-go/kimi-k3.1-pro
#   OPENCODE_MODEL_FREE          Default: opencode/deepseek-v4.1-flash-free
set -uo pipefail

hard="${OPENCODE_HARD_TIMEOUT:-600}"
max_depth="${OPENCODE_MAX_DEPTH:-1}"
cur_depth="${OPENCODE_DELEGATION_DEPTH:-${DELEGATION_DEPTH:-0}}"
model_fast="${OPENCODE_MODEL_FAST:-opencode-go/deepseek-v4.1-flash}"
model_mid="${OPENCODE_MODEL_MID:-opencode-go/kimi-k3}"
model_heavy="${OPENCODE_MODEL_HEAVY:-opencode-go/gpt-6-luna}"
model_heavy_alt="${OPENCODE_MODEL_HEAVY_ALT:-opencode-go/kimi-k3.1-pro}"
model_free="${OPENCODE_MODEL_FREE:-opencode/deepseek-v4.1-flash-free}"

die() { echo "opencode-run: $1" >&2; exit "$2"; }

command -v opencode >/dev/null 2>&1 || die "opencode not found on PATH." 127
command -v timeout >/dev/null 2>&1 || die "timeout (coreutils) not found on PATH." 127
[[ "$hard" =~ ^[0-9]{1,5}$ ]] && (( 10#$hard > 10 && 10#$hard <= 86400 )) || die "OPENCODE_HARD_TIMEOUT must be an integer between 11 and 86400." 64
hard=$((10#$hard))
[[ "$max_depth" =~ ^[0-9]+$ ]] && [[ "$cur_depth" =~ ^[0-9]+$ ]] || die "DELEGATION_DEPTH and OPENCODE_MAX_DEPTH must be non-negative integers." 64
if (( 10#$cur_depth >= 10#$max_depth )); then
  die "refusing recursive delegation (depth=${cur_depth}, max=${max_depth}). Finish locally instead of re-delegating." 67
fi
next_depth=$((10#$cur_depth + 1))

tier=""
tier_set=0
workdir=""
gate_cmd=""
gate_set=0
maybe_worktree=0
no_archive=0
has_model=0
has_session=0
has_archived=0
has_auto=0
has_worktree=0
has_server_flag=0
pass_args=()

# read_short_group <token>: reads a short-option token that is not a plain -c, -m, -s or -w,
# such as -w=slug, -wslug or -cw. It sets has_model/has_session, and maybe_worktree when the token
# could mean -w. maybe_worktree only blocks --gate; it never counts as isolation for --auto.
# Returns 0 when the group ends in -m or -s, so the next argument is that option's value.
read_short_group() {
  local rest="${1#-}" letter known=1
  while [[ "$rest" == [a-zA-Z]* ]]; do
    letter="${rest:0:1}"; rest="${rest:1}"
    case "$letter" in
      w) maybe_worktree=1; return 1 ;;
      c) if (( known )); then has_session=1; fi ;;
      m|s|f)
        if (( known )) && [[ "$letter" == m ]]; then has_model=1; fi
        if (( known )) && [[ "$letter" == s ]]; then has_session=1; fi
        # The rest is this option's value, unless it is only option letters (-sw may be -s -w).
        if [[ "$rest" =~ ^[cmsf]*w[cmsfw]*$ ]]; then maybe_worktree=1; fi
        [[ -z "$rest" && "$letter" != f ]]; return ;;
      *) known=0 ;;
    esac
  done
  return 1
}

while (( $# )); do
  case "$1" in
    --tier)
      (( $# >= 2 )) || die "--tier requires a value (fast|mid|heavy|heavy-alt|free)." 64
      tier="$2"; tier_set=1; shift 2 ;;
    --tier=*)
      tier="${1#--tier=}"; tier_set=1; shift ;;
    --dir)
      (( $# >= 2 )) || die "--dir requires a directory path." 64
      workdir="$2"; shift 2 ;;
    --dir=*)
      workdir="${1#--dir=}"; shift ;;
    --gate)
      (( $# >= 2 )) || die "--gate requires a shell command string." 64
      gate_cmd="$2"; gate_set=1; shift 2 ;;
    --gate=*)
      gate_cmd="${1#--gate=}"; gate_set=1; shift ;;
    --no-archive)
      no_archive=1; shift ;;
    -m|--model)
      (( $# >= 2 )) || die "$1 requires a provider/model value." 64
      has_model=1; pass_args+=("$1" "$2"); shift 2 ;;
    --model=*)
      has_model=1; pass_args+=("$1"); shift ;;
    -c|--continue)
      has_session=1; pass_args+=("$1"); shift ;;
    -s|--session)
      (( $# >= 2 )) || die "$1 requires a session ID." 64
      has_session=1; pass_args+=("$1" "$2"); shift 2 ;;
    --session=*)
      has_session=1; pass_args+=("$1"); shift ;;
    --archived)
      has_archived=1; pass_args+=("$1"); shift ;;
    --auto)
      has_auto=1; pass_args+=("$1"); shift ;;
    --auto=*)
      has_auto=1; pass_args+=("$1"); shift ;;
    -w|--worktree)
      has_worktree=1
      if (( $# >= 2 )) && [[ "$2" != -* ]]; then
        pass_args+=("$1" "$2"); shift 2
      else
        pass_args+=("$1"); shift
      fi ;;
    --worktree=*)
      has_worktree=1; pass_args+=("$1"); shift ;;
    --server)
      (( $# >= 2 )) || die "--server requires a URL." 64
      has_server_flag=1; pass_args+=("$1" "$2"); shift 2 ;;
    --server=*|--standalone)
      has_server_flag=1; pass_args+=("$1"); shift ;;
    --)
      shift
      for arg in "$@"; do
        case "$arg" in
          --auto|--auto=*) has_auto=1 ;;
        esac
      done
      pass_args+=("--" "$@"); break ;;
    -[a-zA-Z]?*)
      if read_short_group "$1" && (( $# >= 2 )); then
        pass_args+=("$1" "$2"); shift 2
      else
        pass_args+=("$1"); shift
      fi ;;
    *)
      pass_args+=("$1"); shift ;;
  esac
done

if (( has_model && tier_set )); then
  die "cannot combine --tier with -m/--model; pass one or the other." 64
fi

if (( tier_set )) && [[ -z "$tier" ]]; then
  die "--tier cannot be empty; expected one of: fast, mid, heavy, heavy-alt, free." 64
fi

if (( has_auto && ! has_worktree )) && [[ "${OPENCODE_ALLOW_AUTO_IN_PLACE:-0}" != "1" ]]; then
  die "--auto requires worktree isolation (-w/--worktree) to protect the main checkout. Add -w <slug> or set OPENCODE_ALLOW_AUTO_IN_PLACE=1." 64
fi

if (( gate_set )) && [[ -z "${gate_cmd//[[:space:]]/}" ]]; then
  die "--gate cannot be empty: nothing would be verified." 64
fi

if (( gate_set && ! has_worktree && maybe_worktree )); then
  die "--gate cannot be combined with -w/--worktree, and one short option group may contain -w. Write -w separately and drop --gate, or pass a value that starts with a dash as --option=value (a prompt goes after --)." 64
fi

if (( has_worktree )) && [[ -n "$gate_cmd" ]]; then
  die "--gate cannot be combined with -w/--worktree: the gate would run outside the worktree and could validate unchanged code. Run the gate inside the worktree or omit -w." 64
fi

if [[ -n "$workdir" && ! -d "$workdir" ]]; then
  die "directory does not exist: $workdir" 64
fi

resolved_model=""
if (( ! has_model )); then
  case "${tier:-fast}" in
    fast)      resolved_model="$model_fast" ;;
    mid)       resolved_model="$model_mid" ;;
    heavy)     resolved_model="$model_heavy" ;;
    heavy-alt) resolved_model="$model_heavy_alt" ;;
    free)      resolved_model="$model_free" ;;
    *)         die "unknown tier '${tier}'; expected one of: fast, mid, heavy, heavy-alt, free." 64 ;;
  esac
fi

cmd_args=(run)
if (( ! has_server_flag )) && [[ -n "${OPENCODE_SERVER:-}" ]]; then
  cmd_args+=(--server "$OPENCODE_SERVER")
fi
if (( ! no_archive && ! has_archived && ! has_session )); then
  cmd_args+=(--archived)
fi
if [[ -n "$resolved_model" ]]; then
  cmd_args+=(-m "$resolved_model")
fi
cmd_args+=("${pass_args[@]}")

out_file="$(mktemp)"
err_file="$(mktemp)"
trap 'rm -f "$out_file" "$err_file"' EXIT

if [[ -n "$workdir" ]]; then
  (cd "$workdir" && OPENCODE_DELEGATION_DEPTH="$next_depth" DELEGATION_DEPTH="$next_depth" \
    timeout --kill-after=10 "$hard" opencode "${cmd_args[@]}" </dev/null) >"$out_file" 2>"$err_file"
  rc=$?
else
  OPENCODE_DELEGATION_DEPTH="$next_depth" DELEGATION_DEPTH="$next_depth" \
    timeout --kill-after=10 "$hard" opencode "${cmd_args[@]}" </dev/null >"$out_file" 2>"$err_file"
  rc=$?
fi

cat "$out_file"
cat "$err_file" >&2

case "$rc" in
  0)
    if [[ -n "$gate_cmd" ]]; then
      gate_out="$(mktemp)"
      if [[ -n "$workdir" ]]; then
        (cd "$workdir" && bash -o pipefail -c "$gate_cmd") >"$gate_out" 2>&1
        gate_rc=$?
      else
        bash -o pipefail -c "$gate_cmd" >"$gate_out" 2>&1
        gate_rc=$?
      fi
      if (( gate_rc == 0 )); then
        echo "opencode-run: gate PASSED ($gate_cmd)" >&2
      else
        echo "opencode-run: gate FAILED (exit $gate_rc): $gate_cmd" >&2
        tail -n 40 "$gate_out" >&2
        rm -f "$gate_out"
        exit 68
      fi
      rm -f "$gate_out"
    fi
    ;;
  124|137)
    echo "opencode-run: opencode did not finish within ${hard}s." >&2 ;;
  *)
    if grep -qiF "not available in your country" "$out_file" "$err_file"; then
      echo "opencode-run: model is geo-restricted in your region. Use --tier free (${model_free}) or pass another verified model from 'opencode models'." >&2
      rc=66
    else
      echo "opencode-run: opencode exited with code $rc." >&2
    fi
    ;;
esac

exit "$rc"
