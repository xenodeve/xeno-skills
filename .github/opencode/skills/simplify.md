---
name: simplify
description: Quality pass over a xeno-skills PR covering reuse, simplification, efficiency and altitude. Reports only; it does not hunt for bugs and does not edit files. Use after the correctness review.
---

# simplify (xeno-skills)

This is a quality pass, not a bug hunt. Apply the `karpathy-guidelines` skill: the simplest thing that works, and surgical diffs. Report suggestions only and never edit files.

## Look for

- **Reuse:** new code that duplicates an existing helper in `hooks/`, `.githooks/`, `scripts/` or a test helper under `tests/`. Name the existing one.
- **Simplification:** abstractions with a single user, unused options or flags, speculative generality, and dead branches that the change itself introduced.
- **Efficiency:** work a hook repeats on every tool call that it could skip early (hooks run on every call, so latency matters), and repeated subprocesses in loops. Report these only when they plausibly matter.
- **Altitude:** a rule placed in the wrong layer, for example a checkable rule left as skill prose when a hook or test could enforce it, or text added to `using-t4` that belongs in a leaf skill.
- **Surgical:** unrelated edits, reformatting or "improvements" that no line of the PR's goal needs.

## Output section

Write this section exactly as follows:

```
### simplify: reuse / simplification / efficiency / altitude
- [minor|nit] path:line — suggestion — what it saves
```

If you have no suggestions, write `- no suggestions`.
