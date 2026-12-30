---
name: toolkit-contribute
description: "Prepare, sanitize and submit a contribution to dev-ai-toolkit itself: bug report, improvement proposal, new skill idea or pull request. Use when the user says «quiero colaborar con este toolkit», «encontré un error en el toolkit», «reporta este fallo del toolkit», «proponer una mejora al toolkit», «enviar mi papercut al proyecto», or wants to contribute to dev-ai-toolkit. Not for contributing to other repositories or for local-only friction notes (log-papercut)."
metadata:
  added: "2026-12-30"
  updated: "2026-12-30"
  review-by: "2027-06-30"
  volatility: "tooling"
  status: "active"
  lang: "en"
  origin: "own"
---

# Contribute to dev-ai-toolkit

Turn what the user found into one well-formed issue in `Jrgil20/dev-ai-toolkit`. The project defines
the format; you fill it in. Issues are **public**, so nothing is sent until the user approves the exact text.

Talk to the user in their language. Write the issue in Spanish or English.

## Pick the route

| The user has | Route |
|---|---|
| Something that fails or contradicts its documentation | `--kind error` |
| A papercut already recorded with `log-papercut` | `--kind error --from-papercut <file>` |
| A change to something existing, or an idea for a skill | `--kind mejora` (`--component nuevo-skill` for a new one) |
| Code ready or wanting to write it | Issue first, then `references/pull-request.md` |
| A vulnerability | Stop. Point to `SECURITY.md`; never open an issue |

If the user only says "I want to contribute", ask which of these it is.

## Process (fixed order)

1. **Collect facts.** Reuse what this session already shows and ask only for what is missing. For an
   error, reproduce it with the minimal command when it is safe. Never invent output, steps or versions.
2. **Check the owner.** If the fault is in `vendor/` or `external/` content, tell the user it belongs
   upstream. Continue here only if the problem is how this toolkit packages it.
3. **Create the draft.** Pass every private client, project or person name in the evidence with `--redact`.
   ```bash
   SKILL_DIR="/path/to/toolkit-contribute"  # folder that contains this SKILL.md
   python3 "$SKILL_DIR/scripts/contribute.py" new --kind error \
     --component agy \
     --title "agy-run.sh sale 65 en --mode plan" \
     --happened "Comando y líneas de salida relevantes" \
     --expected "Lo que promete la ayuda" \
     --steps "1. … 2. …" \
     --agent claude-code --redact "Cliente Privado"
   ```
   For `--kind mejora` use `--problem`, `--proposal` and optionally `--alternatives`.
   Expected: exit 0, the full draft, an ID, an approval code and similar issues.
4. **Review it yourself.** The sanitizer catches known patterns only. Look for private names, internal
   URLs and proprietary code. If anything remains, run `new` again with `--redact` or shorter evidence.
5. **Ask for approval.** Show the user the complete title and body, say it will be public under their
   GitHub account, and list similar issues. Then wait. "I want to contribute" is not approval of the text.
6. **Send only after a clear yes**, with the code of the draft they saw.
   ```bash
   SKILL_DIR="/path/to/toolkit-contribute"  # folder that contains this SKILL.md
   python3 "$SKILL_DIR/scripts/contribute.py" send DRAFT_ID --approve CODE
   ```
   - Same case as an existing issue: add `--comment-on N` instead of opening another.
   - No `gh` session: the script prints a prefilled form link and the user submits it.
7. **Report the result.** Give the issue URL, or say plainly that the link still has to be submitted.
   CI labels it within minutes; `needs-info` means the issue must be edited.

`contribute.py list` shows the local record of drafts and submissions.

## Error recovery

- **Exit 2, missing data:** ask the user for the listed fields. Do not fill them with guesses.
- **Exit 2, unknown component:** use the skill's folder name, or `otro`.
- **Exit 2, wrong code:** the draft changed or is another one. Run `show`, and ask for approval again.
- **Exit 3, duplicate:** offer `--comment-on N` with the user's case.
- **Timeout while sending:** check the repository's issues before retrying; it may already exist.
- **GitHub rejects it:** retry with `--web`. Never work around it with direct `gh` or API calls.

## When not to use

- Do not use for other repositories or for the user's own product bugs.
- Suggest contributing at most once per session, and never while the user is mid-task.
- One problem per issue. No bulk submissions, and no issues found by scanning the repo unasked.
- Never send in the background, on a schedule or on the user's assumed behalf.
