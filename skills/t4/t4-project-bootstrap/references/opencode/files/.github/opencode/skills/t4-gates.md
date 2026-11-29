---
name: t4-gates
description: T4 gate checklist for a pull request, covering issue link, TDD, behavioural tests, security-review trigger, bug-fix records, bilingual body, honest trailer, evidence-backed claims, documented-is-enforced, the never-list and self-consistency copies. Use as the last review step.
---

# t4-gates

Check the PR against each item. Mark it `pass`, `fail` or `n/a`, with one line of evidence. The rules come from `CLAUDE.md` and `docs/agents/workflow.md`. A `fail` on any item is `major` (the poster counts every failed row), except item 10, where it is a `blocker`.

1. **Issue link.** The PR title or body references an issue (`#n`), following the order PRD → issues → PR.
2. **TDD present.** Behaviour changes come with new or changed tests in `tests/`. Docs-only PRs are `n/a`.
3. **Tests exercise behaviour.** Tests run the hook or script and assert what it emits. The `test-quality` section has the detail.
4. **Security-review trigger.** If the change touches `.github/`, `.claude/`, `.opencode/`, `.githooks/` or another security path, the PR states that a security review ran.
5. **Bug-fix record.** A PR that fixes a bug (title `fix…`, or it says "fixes" or "bug") links a post-mortem or engineering record, in `docs/reports/` or the issue, and that record matches the fix. Other PRs are `n/a`.
6. **Bilingual PR body.** English first, then a Thai mirror of the same depth. A Thai section that only summarizes is a `fail`.
7. **Honest trailer.** The `T4-Gates:` trailer or the gates section of the PR body names who reviewed (for example `code-review=ran`, `not-run` or `n-a`). It does not claim a review the PR shows no evidence of, and a `not-run` carries a checkable reason.
8. **Claims backed by evidence.** Every "verified", "tested", "passes", "fixed" or "no behaviour change" in the body points to evidence such as a test, a run, a log or a link. "No verdict before evidence."
9. **Documented is enforced.** A new rule the PR adds to `CLAUDE.md` or `docs/agents/` is backed by a test, a hook or a CI check, or the PR says it is procedure only. `n/a` when no rule changed.
10. **Never-list.** No secret, token or real credential in the diff. No dangerous git (`reset --hard`, force-push, `clean -f`, `branch -D`) added to a script or doc as a routine step. No gate weakened to let this PR through.
11. **Self-consistency.** Files the repo's `CLAUDE.md` says must change together did change together, and governed docs keep their EN/TH mirror.

## Output section

Write this section exactly as follows:

```
### t4-gates: checklist
| # | Gate | Result | Evidence |
```

Give one row per item above. Below the table, add one bullet per `fail`, tagged with its severity, so the verdict counts it: `- [major] gate 6 — Thai section summarizes instead of mirroring`.
