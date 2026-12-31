---
name: reference-patterns
description: "Apply one proven engineering technique from public code by Google, the Go team, Tailscale, VS Code, TanStack, HTTPX or Karpathy to existing code. Use when the user asks how top engineers would write something («cómo lo haría un ingeniero de Google», «copia las buenas prácticas de proyectos de referencia», «aplica un patrón de referencia»), or wants typed errors, a queue per key, optimistic updates with rollback, an injectable clock or safe subprocesses («que no devuelva vacío cuando falla», «cola por clave», «inyecta el reloj»)."
metadata:
  added: "2026-12-30"
  updated: "2026-12-30"
  review-by: "2027-12-30"
  volatility: "conceptual"
  status: "active"
  lang: "en"
  origin: "own"
---

# Reference patterns

Ten techniques read in production code, each tied to the problem it solves. Start from a symptom in the
user's code, never from the technique. Talk to the user in their language.

## Choose by symptom

Effort and risk are estimates for one module, not measurements. Adjust them after reading the code.

| ID | Symptom in the code | Technique | Source | Effort | Risk |
|---|---|---|---|---|---|
| P1 | A `catch` returns `[]`, `null` or a neutral value | Typed errors | LevelDB, HTTPX | Medium | Medium |
| P2 | `shell: true`, or a child process without a deadline | Arguments as data, kill the tree | google/zx | Low | Low |
| P3 | `exec` of model-generated code in the same process | Separate process with limits | nanochat | Medium | Medium |
| P4 | Two async tasks read and write the same item | Queue per key | VS Code | Low | Low |
| P5 | The screen changes before saving and never reverts | Optimistic update with rollback | TanStack Query | Medium | Medium |
| P6 | `Date.now()` or `time.Now()` inside business rules | Injectable clock | Tailscale | Medium | Medium |
| P7 | Internal error text can reach the user | Public error apart from the cause | Tailscale | Medium | Low |
| P8 | Nobody knows why the code is like that, or what a lock protects | Comments that record decisions | Go, LevelDB | Low | Very low |
| P9 | A test cannot fail, or fails without saying why | Useful test failures | Google | Low | Very low |
| P10 | Commits mix refactor, feature and docs | One change, one idea | Google | Low, constant | Very low |

If several apply, suggest this order: P9 for the affected behavior, then P2 when untrusted input reaches a
shell, then P1. Do P3, P5 and P6 only with tests in place, because they change current behavior.

## Process (fixed order)

1. **Locate the symptom.** Done when you can quote the file and line. If there is none, say so and stop.
2. **Read only the matching card** in [`references/patterns.md`](references/patterns.md). Done when you can
   state what the technique does not solve.
3. **Look for a local solution.** Search the project for an existing helper that already does it, and reuse it.
   Done when you have found one or listed what you searched.
4. **Propose one technique**, with its effort, its risk and what will behave differently. Done when the user
   has agreed. If they asked for a review or a list, deliver that and stop here.
5. **Capture current behavior** with a test that shows the symptom. Done when it fails for the expected
   reason. P8 and P10 skip this step: they do not change behavior.
6. **Apply the smallest change.** Copy a file from `assets/` only if the card names one, and keep its
   attribution. Done when the test from step 5 passes and the diff contains one idea.
7. **Verify** with the card's check and the project's own suite. Done when both pass. Report the technique,
   the source link and what remains uncovered.

## Files to copy

| Pattern | File | Limit |
|---|---|---|
| P2 | [`assets/typescript/run.ts`](assets/typescript/run.ts) | Linux and macOS only |
| P3 | [`assets/python/run_untrusted.py`](assets/python/run_untrusted.py) | Not a security sandbox |
| P4 | [`assets/typescript/sequencer-by-key.ts`](assets/typescript/sequencer-by-key.ts) | One process only |
| P5 | [`assets/typescript/optimistic.ts`](assets/typescript/optimistic.ts) | In React prefer TanStack Query |
| P7 | [`assets/typescript/visible-error.ts`](assets/typescript/visible-error.ts) | Unclassified errors must still be logged |

They have no dependencies. When copying P3 or P4, also copy its notice from
[`assets/THIRD_PARTY_NOTICES.md`](assets/THIRD_PARTY_NOTICES.md).

## Error recovery

- **The symptom test passes before the change:** it does not capture the problem. Fix the test before touching the code.
- **Callers break after P1 or P7:** they relied on the empty value or the old message. List them, decide each
  one with the user and do not restore the silent fallback.
- **P2 cuts a legitimate job:** measure its real duration and raise the deadline. Do not remove it.
- **P4 stops responding for one key:** a task never settles. Give the task its own deadline.
- **A source link no longer resolves:** use the commit in the link to find the file and report it with `log-papercut`.

## When not to use

- Do not use to review a whole diff: that is `code-review`.
- Not for choosing layers or domain models: use `clean-architecture` or `ddd-patterns`.
- Not for measuring whether tests detect bugs at scale: use `mutation-testing`.
- Not for only writing a commit message: use `commit-and-pr`.
- Do not apply a technique because a famous project uses it. Without a symptom there is no change.
