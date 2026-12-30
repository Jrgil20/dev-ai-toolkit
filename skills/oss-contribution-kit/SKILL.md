---
name: oss-contribution-kit
description: "Contribution kit for an open source project the user maintains. Use when the maintainer wants stars («pon el badge de danos una estrella»), testers («quiero que la gente ayude a probar»), or a repo ready for contributors («agrega formas de colaborar», «prepara el repo para recibir colaboradores»). To report something to dev-ai-toolkit itself, use toolkit-contribute."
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

1. **Read the project.** Done when you can state its README language, its license, whether it is public,
   and which contribution files it already has. In a private repository, visitors cannot use the badges
   or forms: say so before continuing.
2. **Agree on the set.** Propose two or three requests with one reason each. Done when the maintainer
   has chosen them; if the request already named them, that is the choice.
3. **Preview.** Done when the command exits 0 with a diff and «Nada se ha escrito».
   ```bash
   SKILL_DIR="/path/to/oss-contribution-kit"  # folder that contains this SKILL.md
   python3 "$SKILL_DIR/scripts/contribution_kit.py" --root . --ask star,test --lang es
   ```
   Add `--security` only if the maintainer will enable private vulnerability reporting.
4. **Write the real need.** For `test`, ask what needs testing now: feature, device or version. Done
   when you have the maintainer's answer, or their decision to keep the generic invitation.
5. **Apply** the same command with `--apply` on a branch, then put that need in `CONTRIBUTING.md`: a
   later run rewrites the README blocks and would erase it there. Done when `git diff` and
   `git status` show only the previewed files.
6. **Resolve every «Aviso».** Existing files are kept, so merge missing rules into them by hand. Done
   when each notice is either fixed or listed for the maintainer.
7. **Hand over the diff.** Done when the maintainer has seen it and knows the forms work only from the
   default branch. Commit, push or open a PR when they ask for it.

To change the requests later, run it again. Forms and `CONTRIBUTING.md` from the previous set stay:
list what must be edited or removed by hand.

## Stars

Stars are given by people: a badge and one sentence invite them. GitHub forbids automated starring and
rewards for engagement ([Acceptable Use Policies](https://docs.github.com/en/site-policy/acceptable-use-policies/github-acceptable-use-policies), section 4).
Never star a repository unless the account owner explicitly asks for that repository.

## Error recovery

- **Exit 2, repository not detected:** the remote is not plainly on github.com (GitLab, SSH alias). Confirm
  the GitHub repository with the maintainer, then pass `--repo owner/name`.
- **Exit 2, missing or empty license:** drop `code` or have the maintainer choose a license. If the
  project already has one under an unusual name, ask them to rename it (`LICENSE`, `LICENSE-MIT`).
- **Exit 2, symbolic link:** the real file may live outside the project. Ask before editing it by hand.
- **Exit 2, README is not Markdown:** add the invitations to it by hand; do not create a second README.
- **Exit 2, unreadable template name:** ask the maintainer to write it on one line; do not guess that it is free.
- **Exit 2, unclosed code block:** show the maintainer where the README fence opens and close it first.
- **Exit 2, broken markers:** repair the `contribute` comments in the README, then preview again.
- **Exit 1 while applying:** inspect `git status`; restore only the files in the preview.

## When not to use

- Do not use on repositories the user does not maintain.
- Not for private or internal projects without outside contributors.
- Not for community management, funding pages or CI triage of issues.
