---
name: security-review
description: xeno-skills security review of a PR diff. Run only when the diff touches security paths (.env, .github/, .claude/, .opencode/, the gate and guard scripts in hooks/, .githooks/ and their bootstrap copies). Reports high-confidence, exploitable issues only.
---

# security-review (xeno-skills)

## Trigger

Run this skill only when the diff touches at least one of these paths:
- `.env*`
- `.github/**`, `.claude/**`
- `hooks/**`, `.githooks/**`, and their shipped copies under `skills/t4/t4-project-bootstrap/references/hooks/` and `references/guards/`. These are the gate every T4 repo installs, so a weakness here ships to every repo.
- `.github/opencode/**`: the reviewer's own skills (`skills/*.md`), `install-skills.sh` and `config.json`. A PR that weakens them can hide its own defects, so check that no skill was loosened to suppress findings and no trigger pattern was narrowed. `.opencode/**` and `opencode.json` are deleted before each run, so a PR adding them is suspicious too.
- `skills/t4/t4-project-bootstrap/references/opencode/**`: the same tooling as shipped to every repo the bootstrap sets up.

Otherwise skip it with the reason "no security paths touched".

## Look for (high confidence only)

- **Secrets in the diff:** keys, tokens and passwords. Credential IDs that only work with OIDC (the OpenCode `sk_…` client IDs, stored as repo variables) are not secrets.
- **Workflows:**
  - `pull_request_target`, or `workflow_run` that checks out PR code;
  - untrusted event text (titles, bodies, comments, branch names) interpolated with `${{ }}` directly into `run:`;
  - `permissions` broader than the job needs, such as `contents: write` on a job that only reads;
  - secrets or tokens reachable by fork PRs;
  - third-party actions not pinned by full SHA;
  - a token held by a script that a PR can change.
- **Hooks and guards:** a change that weakens a gate, for example:
  - an error path that now allows instead of denies;
  - a command form that now slips past the match (quoting, `$(…)`, an alias, an MCP tool);
  - skipping the issue reference, the `T4-Gates:` trailer, the verify run or the dangerous-git block;
  - a root `hooks/` script and its bootstrap copy that now differ.

Report a finding only with a concrete attack path, stating who the attacker is, what they control and what they gain. Do not report DoS, missing hardening, or theoretical issues.

## Output section

```
### security-review: secrets / workflows / hooks
- [severity] path:line — issue — attack path — fix
```

Severity is `blocker` for an exploitable secret leak or a write/escalation path, `major` for an exploit that needs specific conditions, and `minor` for a weak boundary that is not exploitable today. If there are no findings, write `- no findings`.
