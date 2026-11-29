---
name: test-quality
description: Test-quality review of a PR that changes code. Checks that every behaviour change is tested through public interfaces, including error and edge paths, and flags branches no test exercises (likely surviving mutants).
---

# test-quality

## Trigger

Run this skill when the diff changes code: any file the repo's `.github/opencode/config.json` counts as code. Skip it for PRs that only change docs or skill prose, with the reason "no code changes".

## Check

1. **Coverage of change.** Each behaviour change in the diff has a new or changed test under `tests/` (or wherever the repo keeps them: the `verify` command in `.claude/t4.json` runs them). Name each change that has none.
2. **Behaviour, not implementation.** Tests run the hook or script and assert what it emits: the deny JSON, the exit status, the file it writes. Flag tests that:
   - assert only that a command ran;
   - match a word that also appears in a path or in the interpreter's own error (a red that would pass against a missing file);
   - mirror the implementation line by line.
3. **Error and edge paths.** Look for tests of the deny path, empty and malformed input, boundaries, and the failure paths of every external call.
4. **Likely surviving mutants.** For each new branch or condition, ask whether any test would fail if the condition were inverted, the boundary moved by one, or the branch deleted. Each branch no test exercises is a finding. A green test that could never go red (no positive control) is a finding too.

## Output section

```
### test-quality: coverage / behaviour / edges / mutants
- [severity] path:line — untested or weakly tested behaviour — the test that would catch it
```

Use `major` when a gate's deny path is untested, and `minor` or `nit` otherwise. If there are no findings, write `- no findings`.
