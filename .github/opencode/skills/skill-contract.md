---
name: skill-contract
description: xeno-skills review of a PR that changes a shipped skill under skills/. Checks that every new rule or claim is asserted by a test, that the skill stays discoverable by the installer, and that the injected router stays within its byte cap. Findings only.
---

# skill-contract (xeno-skills)

## Trigger

Run this skill only when the diff changes files under `skills/`. Otherwise skip it with the reason "no skill changes".

## Check

- **Documented is not enforced.** Each new rule, figure or claim added to a `SKILL.md` or its `references/` has a `tests/skills/test-*.sh` that asserts it. Name each new rule with no test.
- **Figures are sourced.** A number in a skill names where it came from: a command, a file, a dated measurement.
- **Discoverable.** Every skill is its own directory with a `SKILL.md` whose `name:` matches the directory. No `SKILL.md` is nested inside another skill's directory (the installer stops descending at a directory that has its own `SKILL.md`), and none exists outside `skills/` (the installer scans the whole tree and would ship it).
- **Router budget.** `skills/t4/using-t4/SKILL.md` is injected at every session start and compaction under a 9000-byte cap. Text added there that belongs in a leaf skill is a finding.
- **One copy.** A rule changed in one place and also stated elsewhere (a skill and its `references/`, a hook and its bootstrap copy, an English doc and its Thai mirror) is changed in every copy.

## Output section

```
### skill-contract: enforced / sourced / discoverable / budget / copies
- [severity] path:line — finding — the test or change that fixes it
```

Use `major` for a new rule with no test, and `minor` or `nit` otherwise. If there are no findings, write `- no findings`.
