---
name: test-quality
description: xeno-skills test-quality review of a PR that changes code. Checks that every behaviour change is tested through public interfaces, including error and edge paths, and flags branches no test exercises (likely surviving mutants).
---

# test-quality (xeno-skills)

## Trigger

Run this skill when the diff changes code: anything under `hooks/`, `.githooks/`, `scripts/`, `tests/` or the bootstrap `references/hooks/` and `references/guards/`, or any `.py`, `.sh`, `.js` or `.ts` file. Skip it for PRs that only change docs or skill prose, with the reason "no code changes".

## Check

1. **Coverage of change.** Each behaviour change in the diff has a new or changed test under `tests/` (bash `test-*.sh`, run by `tests/hooks/run-all.sh`, or `tests/ci/` for the OpenCode helpers). Name each change that has none.
2. **Behaviour, not implementation.** Tests run the hook or script and assert what it emits: the deny JSON, the exit status, the file it writes. Flag tests that:
   - assert only that a command ran;
   - match a word that also appears in a path or in the interpreter's own error (a red that would pass against a missing file);
   - mirror the implementation line by line.
3. **Error and edge paths.** Look for tests of the deny path, a missing or malformed `.claude/t4.json`, empty input, quoting and whitespace in commands, and Windows line endings.
4. **Likely surviving mutants.** For each new branch or condition, ask whether any test would fail if the condition were inverted, the boundary moved by one, or the branch deleted. Each branch no test exercises is a finding. A green test that could never go red (no positive control) is a finding too.

## Output section

```
### test-quality: coverage / behaviour / edges / mutants
- [severity] path:line — untested or weakly tested behaviour — the test that would catch it
```

Use `major` when a gate's deny path is untested, and `minor` or `nit` otherwise. If there are no findings, write `- no findings`.
