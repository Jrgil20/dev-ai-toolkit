# CLI-Anything Installation Matrix (On-Demand)

Verified against `HKUDS/CLI-Anything` commit `34f5195` (2026-09-22), `cli-anything-hub` `0.4.1` on PyPI, checked 2026-12-20.

Always confirm with the user before running any global install command.

## 1. CLI-Hub package manager (consume existing CLIs)

Requires Python >= 3.10.

```bash
# Recommended: isolated environment
pipx install cli-anything-hub

# Or via pip (preferably inside a virtualenv)
pip install cli-anything-hub
```

Core commands:
```bash
cli-hub list
cli-hub search <query>
cli-hub info <name>
cli-hub install <name>
cli-hub update <name>
cli-hub uninstall <name>
cli-hub launch <name> [args...]
```

## 2. CLI-Hub meta-skill (autonomous discovery for SKILL-compatible agents)

Works with Claude Code, Codex, Antigravity, OpenClaw, Nanobot, Reasonix, and other SKILL-compatible agents:

```bash
npx skills add HKUDS/CLI-Anything --skill cli-hub-meta-skill -g -y
```

## 3. Generator plugin by coding agent (build new CLIs)

### Claude Code

```bash
/plugin marketplace add HKUDS/CLI-Anything
/plugin install cli-anything
```

Entrypoint:
```text
/cli-anything <software-path-or-repo>
/cli-anything:refine <software-path-or-repo> "focus area"
```

Legacy fallback (older Claude Code builds only, after confirming the plugin is loaded): `/cli-anything:cli-anything`.
Windows note: requires Git for Windows (`bash` + `cygpath`) or WSL.

### Cursor

Generator plugin (from `cursor-plugin/`):
```bash
git clone https://github.com/HKUDS/CLI-Anything.git
bash CLI-Anything/cursor-plugin/scripts/install.sh
```

Windows PowerShell:
```powershell
.\CLI-Anything\cursor-plugin\scripts\install.ps1
```

Installs to `~/.cursor/plugins/local/cli-anything` by default (upgrade with `--force` / `-Force`). Consumer track uses `npx skills` + `cli-hub`.

### OpenCode (Experimental)

```bash
git clone https://github.com/HKUDS/CLI-Anything.git

# Global install
cp CLI-Anything/opencode-commands/*.md ~/.config/opencode/commands/
cp CLI-Anything/cli-anything-plugin/HARNESS.md ~/.config/opencode/commands/

# Or project-level install
cp CLI-Anything/opencode-commands/*.md .opencode/commands/
cp CLI-Anything/cli-anything-plugin/HARNESS.md .opencode/commands/
```

Note: older OpenCode versions use `command/` (singular). `HARNESS.md` must live in the same directory as the commands. Adds `/cli-anything`, `/cli-anything-refine`, `/cli-anything-test`, `/cli-anything-validate`, and `/cli-anything-list`.

### Codex (Experimental / Community)

```bash
git clone https://github.com/HKUDS/CLI-Anything.git
bash CLI-Anything/codex-skill/scripts/install.sh
```

Windows PowerShell:
```powershell
.\CLI-Anything\codex-skill\scripts\install.ps1
```

Installs to `$CODEX_HOME/skills/cli-anything` (or `~/.codex/skills/cli-anything`).
