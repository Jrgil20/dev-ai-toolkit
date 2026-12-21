---
name: cli-anything
description: "Use when making desktop or internal software agent-native, preferring a CLI over an MCP server to save tokens and improve precision, searching or installing community CLIs via CLI-Hub (GIMP, Blender, LibreOffice, Obsidian, etc.), or generating a new CLI harness for a codebase with HKUDS/CLI-Anything."
metadata:
  added: "2026-12-20"
  updated: "2026-12-20"
  review-by: "2027-06-20"
  volatility: "tooling"
  status: "active"
  lang: "en"
  origin: "own"
---

# Agent-Native CLIs with CLI-Anything

Use [HKUDS/CLI-Anything](https://github.com/HKUDS/CLI-Anything) (Apache-2.0, tracked in `catalog/community.yaml` under `hkuds-cli-anything`) to control software through structured command-line interfaces instead of heavy MCP servers or fragile GUI automation.

Nothing in this skill is pre-installed by `install.sh`. Install tools strictly on demand and only after user confirmation.

## Why CLI over MCP

| Dimension | CLI (`--json` + `--help`) | MCP Server |
| --- | --- | --- |
| Context cost | Zero persistent tool schemas; discover flags on demand via `--help` | Full tool schema injected into every turn |
| Composability | Pipes, redirects, shell scripts, standard file paths | One tool call per step through JSON-RPC |
| Determinism | Explicit exit codes, reproducible shell commands, structured `--json` | Opaque server state; harder to replay outside the agent |
| Maintenance | Standalone binary/package; easy to test and diff | Long-running process/daemon and client config |

**When MCP is still the better choice:**
- The integration needs long-lived stateful sessions or streaming callbacks.
- Auth is brokered remotely (OAuth flows, enterprise gateways) and cannot be safely handled via local CLI tokens.
- The vendor already ships a lean, well-maintained MCP server (or native API) and no CLI exists.

## When not to use this skill

- The target tool already has an official, first-class CLI (`gh`, `aws`, `ffmpeg`, `sqlite3`, `git`, `docker`, etc.) — use it directly.
- The task is a one-off action where generating and maintaining a harness costs more than doing the task directly.
- The user wants to build an MCP server, write a standalone shell script for local file ops, or delegate work to another coding agent (`agy`, `opencode`).
- The software is closed-source with no local API, file format, or source code to wrap.

## Decision order (fixed)

Follow this sequence strictly; stop at the first branch that applies:

1. **Native CLI exists** -> Use the official CLI directly. Do not install `cli-hub` or generate a wrapper.
2. **Pre-built harness exists in CLI-Hub** -> Install `cli-anything-hub` (if missing) and install the harness via `cli-hub install <name>`.
3. **No harness exists, source/API is available, and the workflow repeats** -> Use the CLI-Anything generator plugin (7-phase pipeline) to build a Click CLI with `--json` output and tests.
4. **None of the above** -> Fall back to an existing MCP server, direct library/SDK call, or ask the user how to proceed.

## Lazy install procedure

Never run global installs (`pip install`, `npx ... -g`, plugin installs) silently. Always check first and ask the user before modifying their environment.

1. **Check what is already installed:**
   ```bash
   cli-hub --version
   pip show cli-anything-hub
   ```
2. **If missing, ask the user** before installing and prefer isolated environments (`pipx` or a project virtualenv) over global `pip`:
   ```bash
   pipx install cli-anything-hub
   # or inside an active venv:
   pip install cli-anything-hub
   ```
3. **For agent-specific plugins/meta-skills** (Claude Code, Cursor, OpenCode, Codex, Antigravity), consult `references/install-matrix.md` and confirm with the user before running global commands like `npx skills add ... -g -y`.

## Usage pattern (existing CLIs)

Follow this exact loop for any CLI-Hub harness:

1. **Discover & inspect:**
   ```bash
   cli-hub search <keyword>
   cli-hub info <name>
   ```
   Verify upstream prerequisites (e.g., GIMP, Blender, or LibreOffice installed locally) before installing.
2. **Install on demand:**
   ```bash
   cli-hub install <name>
   ```
3. **Discover commands on demand** (avoid guessing flags):
   ```bash
   cli-hub launch <name> -- --help
   # or invoke the installed CLI binary directly with --help
   ```
4. **Execute with structured output:** pass `--json` whenever supported so responses are machine-parseable and compact.
5. **Verify the real artifact:** never trust exit code `0` alone. Check the generated file, render, diff, or output payload explicitly.

## Generating a new CLI (7-phase pipeline)

Use the generator plugin only when step 3 of the decision order applies. Requires **Python >= 3.10** and the target software's source repo or local installation.

In Claude Code (after installing the marketplace plugin):
```text
/cli-anything <software-path-or-repo>
```

Pipeline phases:
1. **Analyze** — scan source code and map actions to APIs/file formats.
2. **Design** — define command groups, state model, and `--json` schema.
3. **Implement** — build a Click CLI with REPL, JSON output, and undo/redo where applicable.
4. **Plan Tests** — produce `TEST.md` with unit and E2E plans.
5. **Write Tests** — implement pytest unit + E2E test suites.
6. **Document** — update `TEST.md` with real test results.
7. **Publish** — create `setup.py` / packaging and install to `PATH`.

To expand coverage incrementally without overwriting working commands:
```text
/cli-anything:refine <software-path-or-repo> "focus area"
```

**Review gate:** treat every generated CLI as a draft. Run its test suite (`pytest`), inspect changes with `git diff`, and verify it does not shell out unsafely or hardcode paths/secrets.

## Safety and supply-chain checks

- Community harnesses in CLI-Hub execute local code. Run `cli-hub info <name>` and review the upstream repo and license before installing.
- Never pass secrets, API keys, or tokens as CLI arguments (they leak via process lists and shell history); use environment variables or secret files.
- Keep `catalog/community.yaml` (`id: hkuds-cli-anything`) as the source of truth for verified upstream commit, version, and review date.

## Known pitfalls and error recovery

| Symptom | Cause | Recovery |
| --- | --- | --- |
| `cygpath: command not found` on Windows | Claude Code runs shell commands via `bash`, which is missing | Install Git for Windows (provides `bash` + `cygpath`) or run inside WSL. |
| `Unknown skill: cli-anything` in Claude Code | Plugin not loaded or marketplace not installed | Run `/reload-plugins`, verify with `/help cli-anything`, or reinstall via `/plugin marketplace add HKUDS/CLI-Anything` + `/plugin install cli-anything`. On older Claude Code builds only, try `/cli-anything:cli-anything`. |
| Harness installs but fails at runtime | Missing upstream desktop app or backend (GIMP, Blender, LibreOffice, etc.) | Check `cli-hub info <name>` and install the required upstream application on `PATH`. |
| Exit code `0` with empty or broken artifact | Wrapper swallowed a backend error or wrote to an unexpected path | Inspect `--json` output, pass absolute output paths, and verify the artifact on disk. |
| `pip install` pollutes global Python | Installed outside venv/pipx | Uninstall globally and reinstall with `pipx install cli-anything-hub` or inside a project venv. |

## References

- Per-platform installation commands (pip, Claude Code, Cursor, OpenCode, Codex, Antigravity): `references/install-matrix.md`
- Upstream tracking metadata (commit, version, license, review date): `catalog/community.yaml` (`hkuds-cli-anything`)
