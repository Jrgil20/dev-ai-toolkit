---
name: opencode
description: "Trigger: delegate to OpenCode, opencode, save quota, offload task, use deepseek/kimi/gpt-6-luna/free model, or when planning well-scoped coding, testing, or mechanical steps (unit/mutation tests, adapters following an existing pattern, mocks, boilerplate, refactors). Delegates scoped tasks to the OpenCode CLI using a 4-tier model ladder and verifies results."
metadata:
  added: "2026-12-01"
  updated: "2026-12-28"
  review-by: "2027-06-28"
  volatility: "tooling"
  status: "active"
  lang: "en"
  origin: "own"
---

# OpenCode via `opencode`

Delegate bounded work to the OpenCode CLI (`opencode`, on `PATH`) to preserve primary-agent quota while keeping quality proportional to task difficulty. OpenCode is a draft/execution worker: the orchestrating agent stays responsible for reviewing output and verifying tests.

## Proactive delegation during planning

`opencode-go/deepseek-v4.1-flash` (`--tier fast`) is strong at day-to-day implementation and has a generous quota. When creating a plan, delegate any clearly bounded, verifiable step to it (or `--tier free` for drafts):

- **Good candidates to delegate:** feature endpoints, UI components, adapters/modules following an existing pattern, unit/mutation tests, refactors, and PR/commit drafts (`--tier free`). Pair coding steps with `--gate "<test/lint cmd>"` when a fast check exists. The exception is `-w`: the wrapper rejects that combination, so run the check inside the worktree afterwards.
- **Keep inline:** interactive debugging, SSH/remote operations, secrets or auth-critical edits, and trivial 1–2 line fixes where spawning OpenCode costs more than doing it directly.

## Tiered model ladder

Always start at `fast` (`opencode-go/deepseek-v4.1-flash`). Escalate only when scope or difficulty genuinely requires it. Ignore the rest of the catalog unless the user explicitly asks for another model.

| Tier | Flag | Verified Model ID | When to use |
| --- | --- | --- | --- |
| **1. Principal (default, ~80%)** | `--tier fast` | `opencode-go/deepseek-v4.1-flash` | Day-to-day coding: UI, endpoints, tests, refactors, quick fixes. Fast and cheap. |
| **2. Mid (higher load)** | `--tier mid` | `opencode-go/kimi-k3` | Multi-file changes, complex cross-layer flows, or deep repo exploration without losing context. |
| **3. Heavy (architecture / hard bugs)** | `--tier heavy` *(or `--tier heavy-alt`)* | `opencode-go/gpt-6-luna` *(alt: `opencode-go/kimi-k3.1-pro`)* | Only when blocked on a gnarly bug, system design, or critical pre-merge validation. |
| **4. Free / auxiliary** | `--tier free` | `opencode/deepseek-v4.1-flash-free` *(alt: `opencode/mimo-v2.6-flash-free`)* | Mechanical work where you want zero paid quota spend: mocks, commit messages, PR drafts, quick summaries. |

### Model ID notes (verified on OpenCode v2.4.3)

- Use full `provider/model` IDs from `opencode models`. Bare model names can resolve unpredictably.
- `gpt-6-luna-decision` / `#decision` is not a valid variant in OpenCode v2.4.3; use `opencode-go/gpt-6-luna` (or `opencode-go/kimi-k3.1-pro`).
- `beam-free` (`opencode-go/beam-free` and `opencode/beam-free`) is geo-restricted in some regions (`Error: This model is not available in your country`). The wrapper detects this and exits `66`; `--tier free` defaults to `opencode/deepseek-v4.1-flash-free` (override with `OPENCODE_MODEL_FREE`).
- Never route a personal Claude subscription through OpenCode.

## Running a task

Always invoke OpenCode through `scripts/opencode-run.sh`. Replace `/path/to/opencode` with the real path of this skill, and define `SKILL_DIR` in every command because each one runs in a new shell:

```bash
SKILL_DIR="/path/to/opencode"  # folder that contains this SKILL.md
bash "$SKILL_DIR/scripts/opencode-run.sh" --tier fast --dir /path/to/repo "<prompt>"
```

Useful flags:

- `--tier <fast|mid|heavy|heavy-alt|free>`: selects the tier model (default: `fast`). Cannot be combined with `-m`/`--model`.
- `-m <provider/model>`: explicit model override when the user names one.
- `--dir <path>`: runs OpenCode in the target repository directory.
- `--gate "<cmd>"`: runs a deterministic verification gate (e.g. `pnpm typecheck && pnpm test`) right after OpenCode succeeds; exits `68` with trimmed failure output if the gate fails.
  - It runs with `pipefail`, so `pnpm test | tail` fails when the tests fail. A reader that closes early (`cmd | head -1`, `cmd | grep -q x`) can also fail the gate; redirect to a file instead. With `;`, only the last command counts, so join checks with `&&`.
  - It cannot be empty and cannot be combined with `-w`/`--worktree` in any spelling (`-w=slug`, `-wslug`, `-cw`): the gate would run outside the worktree and could approve unchanged code. The wrapper exits `64` before starting OpenCode. To verify worktree edits, run the check inside the worktree yourself.
  - Ambiguous short groups are rejected too. Write short options separately (`-c -s <id>`), and pass a value that starts with a dash as `--title=-value`.
- `--auto`: auto-approve permissions not explicitly denied. Enforced by the wrapper to require `-w`/`--worktree` unless `OPENCODE_ALLOW_AUTO_IN_PLACE=1` is set.
- `-w [name]` / `--worktree`: isolate parallel or `--auto` edits in a dedicated git worktree. Not compatible with `--gate`. For `--auto`, write it as `-w` or `--worktree`; grouped or attached forms do not count as isolation.
- `--format json`: structured JSON output when the caller needs machine-parseable results.
- `-f <file>`: attach specific file context.
- `-c` / `-s <id>`: continue a previous session for a single follow-up instead of resending context.
- `--archived`: added automatically by the wrapper for fresh runs so scripted delegations do not clutter interactive session history (disable with `--no-archive`).
- `OPENCODE_SERVER`: set to a running `opencode serve` URL (e.g. `http://127.0.0.1:4096`) to skip per-call cold-start latency.
- `OPENCODE_DELEGATION_DEPTH` / `DELEGATION_DEPTH`: incremented automatically; recursive delegation exits `67` to prevent agent loops.
- `OPENCODE_HARD_TIMEOUT`: hard timeout in seconds (default `600`; exit `124`/`137` on timeout).

## Prompt contract (keeps context cheap)

OpenCode does not see this conversation. Every delegated prompt must state:

1. Goal and concrete acceptance criteria.
2. Exact file **paths** to read and edit (never paste large file contents).
3. Explicit boundaries: what **not** to touch.
4. Output format: `"Apply changes on disk (if editing). Reply with a concise digest (max 10 lines): files changed, what changed, checks run and result, open issues."`

## Isolation, permissions, and safety

- Never put API keys, tokens, or secrets in prompts.
- One editing task at a time in the main checkout; use `-w` or a dedicated `git worktree` for parallel or risky edits.
- Confirm with the user before delegating destructive or remote operations.
- To avoid repeated permission prompts in Antigravity, the user can add `"command(/home/<user>/.gemini/antigravity-cli/skills/opencode/scripts/opencode-run.sh)"` (or `"command(opencode)"`) to `permissions.allow` in `~/.gemini/antigravity-cli/settings.json`.
- On non-zero exit (`66` geo-block, `124` timeout, etc.), report the exact error output; do not silently swap models or retry in a loop.

## Proportional verification (match effort to risk)

Do not re-audit every line by hand when automated checks already prove correctness:

- **Low-risk / mechanical (`free`, small `fast` edits):** rely on the worker's 10-line digest + `git diff --stat` + existing tests/typecheck/lint. Only open full `git diff` if checks fail or scope looks off.
- **Multi-file / cross-layer (`mid`):** inspect `git diff --stat` and key contracts, then run tests/typecheck/build once.
- **Critical / architecture (`heavy`, security, auth, schema):** inspect full `git diff` and run full verification suite.
- Small issues: fix locally. Large issues: at most one follow-up with `-c` listing exact defects; if it still fails, escalate one tier (`fast` -> `mid` -> `heavy`) or finish locally.
- Report which tier/model ran, what it produced, and what checks passed or remain unverified.
