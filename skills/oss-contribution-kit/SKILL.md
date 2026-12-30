---
name: oss-contribution-kit
description: "Add ways to contribute to the user's own open source project: star badge, help-test badge and form, bug and idea forms, CONTRIBUTING.md and rules for AI agents, chosen to fit the project. Use when the maintainer says «agrega formas de colaborar a este proyecto», «pon el badge de danos una estrella», «quiero que la gente ayude a probar», «prepara el repo para recibir colaboradores», or asks to make a repo contributor-friendly. Not for sending a contribution to dev-ai-toolkit (toolkit-contribute) or for contributing to someone else's project."
metadata:
  added: "2026-12-30"
  updated: "2026-12-30"
  review-by: "2027-06-30"
  volatility: "tooling"
  status: "active"
  lang: "en"
  origin: "own"
---

# Open source contribution kit

Give a project the few invitations that suit it, in one consistent format. The maintainer decides what
to ask for; visitors and their agents get clear rules.

Talk to the user in their language. Generated text is available in Spanish (`es`) and English (`en`):
match the README.

## Choose what to ask for

Pick two or three. Asking for everything makes each request weaker.

| Project | Suggested `--ask` | Why |
|---|---|---|
| Library, CLI or tool in use | `star,report,idea` | Users find real failures |
| App, hardware or device-dependent | `test,report` | Coverage of devices is what is missing |
| Demo, hackathon or early prototype | `star,test` | Needs attention and first impressions |
| Course material, notes or templates | `star,idea` | Corrections and suggestions matter most |
| Stable, with time to review PRs | add `code` | Only if someone will review them |

`code` requires a license file. If there is none, explain that and let the maintainer choose one.

## Process (fixed order)

1. **Read the project.** Check the README language, license, existing `CONTRIBUTING`, issue forms and
   whether the repository is public. If it is private, say the badges and forms will not work for visitors.
2. **Propose the set** with one reason per request, and confirm it unless the user already chose.
3. **Preview.** Expected: exit 0, a diff and «Nada se ha escrito».
   ```bash
   SKILL_DIR="/path/to/oss-contribution-kit"  # folder that contains this SKILL.md
   python3 "$SKILL_DIR/scripts/contribution_kit.py" --root . --ask star,test --lang es
   ```
   Add `--security` only if the maintainer will enable private vulnerability reporting.
4. **Resolve every «Aviso».** The script keeps existing files. Merge its rules into an existing
   `CONTRIBUTING.md` by hand, keeping what the project already says.
5. **Apply** the same command with `--apply` on a branch. Expected: `git diff` shows only the previewed files.
6. **Adapt the text.** Replace the generic invitation to test with what needs testing now: feature,
   device or version. Never invent a need; ask the maintainer.
7. **Hand over.** Show the diff. Commit, push or open a PR only if the user asks. Forms work once they
   are on the default branch.

To change the requests later, run it again: it updates only its marked README blocks. It never deletes
forms or rewrites `CONTRIBUTING.md`; list what must be removed by hand.

## Stars

A badge and one sentence are enough. GitHub forbids automated starring and rewards for engagement
([Acceptable Use Policies](https://docs.github.com/en/site-policy/acceptable-use-policies/github-acceptable-use-policies), section 4).
Never star a repository unless the account owner explicitly asks for that repository.

## Error recovery

- **Exit 2, repository not detected:** pass `--repo owner/name`.
- **Exit 2, missing license:** drop `code` or have the maintainer choose a license.
- **Exit 2, broken markers:** repair the `contribute` comments in the README, then preview again.
- **Exit 1 while applying:** inspect `git status`; restore only the files in the preview.

## When not to use

- Do not use on repositories the user does not maintain.
- Not for private or internal projects without outside contributors.
- Not for community management, funding pages or CI triage of issues.
