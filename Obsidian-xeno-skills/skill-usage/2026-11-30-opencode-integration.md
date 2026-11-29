---
name: 2026-11-30-opencode-integration
description: Porting OrionFX's OpenCode reviewer, merge gate and one-pass setup into xeno-skills (#440, #441) — a test written after its code, two independent reviews that each found a real bypass, and a CI that never ran.
metadata:
  type: feedback
---

# 2026-11-29/30 — the OpenCode integration, and what the reviews found

**Session ran in `xeno-skills`**, in the worktree `D:\Github\xeno-skills-oc`. Work: PR #442 (slice 1,
the OpenCode workflows), PR #443 (#441, the merge gate `hooks/t4-opencode-gate`, ported from
OrionFX PR #150 at `116845f`), PR #444 (#440 slice 2, the bootstrap bundle and `setup-opencode.sh`).

## 1. A test written after its code went green on the first run (TDD skipped, unstated)

**Rule** — `t4-dev-workflow` / `using-t4`: TDD is mandatory. **What I did:** `setup-opencode.sh` and
the bundle first, then `tests/skills/test-opencode-bundle.sh`, which passed 44/0 on its first run.
No case was ever seen red. The independent review then found an infinite loop
(`--pr-client-id` with no value), which the suite did not cover. Filed on #352.

## 2. Independent review found a real bypass twice, each confirmed by running it

- Gate (#443): a merge with `--repo <gated repo>` was judged by the project directory's repo
  config; with the 404 deviation that let it through. Fixed in `a858dfb`.
- Slice 1 (#442): `install-skills.sh` left `.opencode/skill/` and `opencode.json` `skills.paths`, so
  a PR could still rewrite its own reviewer. Fixed in `9f12f30`.

Both were my own deviations or my own claims ("a PR cannot rewrite its reviewer"), stated as
settled before anything had tested them against the CLI's source.

## 3. Nothing here ran in CI

GitHub Actions on the account is locked by billing: every job fails at start. The OpenCode
review has never posted, `pip install` in `t4-verify.yml` has never run, and the gate has only
been exercised by the local suites plus one read-only run against PR #442 with real GitHub data
(it allowed the fallback path, as the policy says). The fallback markers on all three PRs carry
that reason.

## 4. Route first came after the first repo reads

`using-t4`: route before exploring. The first answers came from reading issues and OrionFX before
any routing skill was loaded. Filed on #423.

## Held

- Change-site survey before the gate port (advisor-prompted): three wiring files, two copies, two
  `t4.json`, `.gitattributes` — all found before the first edit, none surfaced late.
- No force-push: the rebased branches were rebuilt by merge on the remote heads, trees identical.
