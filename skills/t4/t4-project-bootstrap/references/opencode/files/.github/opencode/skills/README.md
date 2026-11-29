# OpenCode reviewer skills

The skills the OpenCode review and audit jobs load through the `skill` tool. They are stored
as `<name>.md`, not `<name>/SKILL.md`, and `install-skills.sh` materialises them into
`.opencode/skills/<name>/SKILL.md` just before a run, from the copy next to the action (the
**base** revision on PR events), after deleting every project skill directory the PR could
have brought (`.opencode/skills`, `.claude/skills`, `.agents/skills`). So a PR cannot rewrite
the reviewer that reviews it.

Installed by the T4 bootstrap (`t4-project-bootstrap` → `references/opencode-layer.md`) from
xeno-skills; the design comes from Slow-Inc/OrionFX. Edit them freely for this repo: they are
this repo's copy, and the bootstrap's setup script reports a difference instead of
overwriting it.

| Skill | When it runs |
|---|---|
| `code-review`, `scrutinize`, `simplify` | every PR review |
| `security-review`, `test-quality` | when a changed path matches its pattern in `../config.json` `conditionalSkills` |
| `t4-gates` | every PR review, last |
| `architecture-audit` | the weekly audit only |
| `karpathy-guidelines` | referenced by the review prompt and by `simplify` |

To add a conditional reviewer, add `<name>.md` here and an entry to `conditionalSkills`.
