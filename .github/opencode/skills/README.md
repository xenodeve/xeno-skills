# .github/opencode/skills — skills for the OpenCode reviewer

The OpenCode workflows (`.github/workflows/opencode-*.yml`, via `.github/actions/opencode-run`) run the OpenCode CLI read-only in the repo checkout. OpenCode discovers project skills in `.opencode/skills/<id>/SKILL.md`; the action's first step (`install-skills.sh`, tested) writes each `<id>.md` here to that path just before the run. Together they carry the **review half** of `t4-dev-workflow` (#440). Every skill is read-only and produces findings only.

**These are not shipped skills, which is why they are not named `SKILL.md`.** The library this repo ships lives in `skills/`, and the `npx skills` installer scans the whole tree: a `SKILL.md` anywhere else would be installed into every user's agent (measured: storing them as `.opencode/skills/<id>/SKILL.md` took the installer from 74 to 82 skills). CI job `skill-discovery` fails, naming the file, on any `SKILL.md` outside `skills/`.

| Skill | Runs |
|---|---|
| `code-review` | Every PR review |
| `scrutinize` | Every PR review |
| `simplify` (applies `karpathy-guidelines`) | Every PR review |
| `security-review` | When the diff touches `.env*`, `.github/`, `.claude/`, `.opencode/`, `hooks/`, `.githooks/`, or the bootstrap `references/hooks/`, `references/guards/` or `references/opencode/` (the patterns are in `../config.json`) |
| `test-quality` | When the diff changes code (`hooks/`, `.githooks/`, `scripts/`, `tests/`, the bootstrap hook and guard copies, or any `.py`, `.sh`, `.js`, `.ts` file) |
| `skill-contract` | When the diff changes `skills/` |
| `t4-gates` | Every PR review (last) |
| `architecture-audit` | Weekly audit only |

`opencode-review.yml` works out the conditional triggers from the changed-file list (`post.py` `select_skills`, with the patterns in `../config.json` `conditionalSkills`, tested), then tells the model which skills to run and which to skip. The review lists each skipped skill as `Skipped: - <skill> — <reason>`. The posting script then appends the gate line `Verdict: <n> blocker, <n> major`, computed by `post.py`. It counts every `[blocker]`/`[major]` tag anywhere in the summary and in every inline comment body, including inline blocks that were not posted. A failed t4-gates row counts as a major, or as a blocker for gate 10 (the never-list). It overcounts and never undercounts. A review missing a `### <skill>` section for any skill that ran, or missing the `Skipped:` line, is not posted (cause `unavailable: malformed review`). Any model-written `Verdict:` is renamed `Model-verdict:`.

These skills are read from the **base revision** on PR events: the action installs the copy next to itself, which is `_trusted/` (the base). So a PR cannot change the reviewer that reviews it; an edit here takes effect on the PR after it merges. Any `.opencode/skills`, `.claude/skills` or `.agents/skills` the checkout brings is deleted first (OpenCode reads all three).

## Provenance

The workflows, the action, `post.py` and these skills' structure come from `Slow-Inc/OrionFX` (PRs #144, #148, #163), adapted to this repo.

| Skill | Source | Licence |
|---|---|---|
| `code-review` | Written for this repo. It is not a copy of Claude Code's bundled `/code-review`. | Repo |
| `scrutinize` | Written for this repo, following the method of the "scrutinize" skill from the 9arm skill set. That source has no licence file, so its text is not copied. | Repo |
| `simplify` | Written for this repo. It is not a copy of Claude Code's bundled `/simplify`. | Repo |
| `security-review` | Written for this repo. It is not a copy of Claude Code's bundled `/security-review`. | Repo |
| `test-quality` | Written for this repo. | Repo |
| `skill-contract` | Written for this repo from `CLAUDE.md` → Self-consistency rules. | Repo |
| `architecture-audit` | Written for this repo. It is not a copy of `improve-codebase-architecture`. | Repo |
| `t4-gates` | Written for this repo from `CLAUDE.md` and `docs/agents/workflow.md`. | Repo |
| `karpathy-guidelines` | A byte-identical copy of this repo's own `skills/karpathy-guidelines/SKILL.md` (a test compares them), which derives from `forrestchang/andrej-karpathy-skills` (MIT). | MIT, the repo `LICENSE` |

To update `karpathy-guidelines`, edit `skills/karpathy-guidelines/SKILL.md` and re-copy it here as `karpathy-guidelines.md`; the test fails until the two match.
