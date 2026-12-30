# Pull request to dev-ai-toolkit

Read this only when the user wants to submit code.

1. **Get the issue accepted.** An external PR must link an open issue labelled `accepted`; CI fails
   otherwise. If there is no issue, create it with the main process and stop there.
2. **Check the license.** Tell the user their code will be published under the repository's MIT
   `LICENSE`. If it includes third-party material, state its origin and license in the issue first.
3. **Work in a fork**, on a branch `feat/…`, `fix/…` or `docs/…`. Do not touch the installed copy:
   the symlinks of `install.sh` point to it.
4. **Follow `AGENTS.md`** of the repository: dates, generated catalog, tests, evals and changelog.
   Change only what the issue describes.
5. **Run every command** under «Verificación antes de dar algo por terminado» in `AGENTS.md`. All must
   exit 0. If one fails for a reason outside the change, report it; do not disable it.
6. **Sanitize the description** and fix whatever it reports. Exit 1 means it replaced something.
   ```bash
   SKILL_DIR="/path/to/toolkit-contribute"  # folder that contains this SKILL.md
   python3 "$SKILL_DIR/scripts/contribute.py" sanitize < pr.md > pr-clean.md
   ```
7. **Show the user the diff, title and description**, and wait for a clear yes before pushing or opening
   the PR. Fill in the repository's template and include `Closes #N`.

If `accepted` was added after opening the PR, edit its description to run the check again.
