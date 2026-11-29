# Hooks layer — keep the session on the T4 rails

Agents fail two ways in a T4 repo: they **don't invoke the skill** at all, and they **drift off the workflow** mid-task. This layer installs lifecycle hooks that fight both. It is the **universal (path A)** delivery — the hooks are committed into the repo's own `.claude/`, so they travel with the repo via git and fire for anyone who opens it, even without the `xeno-skills` plugin installed.

> The **native (path B)** delivery is the `xeno-skills` plugin, which ships the same hooks under `${CLAUDE_PLUGIN_ROOT}/hooks/` and registers them on install. A and B share a per-`session_id` lock (`$TMPDIR/t4-hooks/<id>.session-start`) so a machine that has both never injects twice.

## What the hooks do (and honestly can't)

| Hook | Event | Effect | Strength |
|---|---|---|---|
| `t4-session-start` | `SessionStart` (`startup\|clear\|compact`) | Injects the `using-t4` map content, once per session | **Solves** "didn't invoke at start" |
| `t4-prompt-reminder` | `UserPromptSubmit` | Injects a short rails reminder every turn | **Reduces** mid-session drift (soft) |
| `t4-gate` | `PreToolUse` (`Bash`) | **Blocks** `gh pr create` with no referenced issue; blocks dangerous git (`reset --hard`, force-push, `clean -f`, `branch -D`); before `gh pr merge` runs the repo's `verify` itself — and, with `"requireGreenCI"`, checks the PR's CI too | **Enforces** the discrete, checkable rules (hard) |
| `t4-opencode-gate` | `PreToolUse` (`^(Bash\|PowerShell\|Monitor\|mcp__github__.*[Mm]erge.*)$`, `timeout: 150`, `onFailure: "block"`) | Silent unless `.claude/t4.json` `"requireOpenCodeReview": true` (here or on the default branch). Then **denies** every merge except `gh pr merge <n> --match-head-commit <head sha>` as one plain command, and that one until the OpenCode review at the head says `Verdict: 0 blocker, 0 major` with every bot thread handled (#441; policy: the repo's `docs/agents/workflow.md` → Review gates) | **Enforces** the second-model review before merge (hard, opt-in) |

**These are Claude Code hooks.** They fire on Claude's tool events, so they bind Claude and nothing else — a repo that also runs Codex or Gemini has agents that never meet this gate, and neither does a human pushing from the same clone. `guards-layer.md` moves the checkable rules into git, where everyone meets them; install both.

Hooks that *inject context* are reminders — the model can still ignore them. Only the `PreToolUse` **deny** is a hard wall, and only for conditions a script can check. Fuzzy discipline (TDD order, bilingual quality) stays a soft nudge. Do not oversell this to the user.

## Files this installs into the target repo

All committed (not `.local`), so they ship with the repo:

```
<repo>/.claude/
├── settings.json                     # registers the three hooks (see references/hooks/settings.json)
├── t4.json                           # the marker every hook guards on (references/hooks/t4.json)
└── hooks/
    ├── run-hook.cmd                  # cross-platform launcher (references/hooks/run-hook.cmd)
    ├── t4-session-start
    ├── t4-prompt-reminder
    ├── t4-gate
    ├── t4-opencode-gate              # opt-in OpenCode merge gate (#441)
    └── using-t4.snapshot.md          # a copy of the current using-t4 SKILL.md (see below)
```

The scripts are the canonical hook scripts, kept byte-identical to the plugin's `hooks/` copies (a repo test enforces the sync). Copy them verbatim from `references/hooks/`.

## Install steps

1. Copy `references/hooks/{run-hook.cmd, t4-session-start, t4-prompt-reminder, t4-gate, t4-opencode-gate}` → `<repo>/.claude/hooks/` and mark the scripts executable (`chmod +x`).
2. Copy `references/hooks/t4.json` → `<repo>/.claude/t4.json` (the guard marker).
3. Merge `references/hooks/settings.json` into `<repo>/.claude/settings.json`. If the repo already has a `settings.json`, **merge the `hooks` keys** — don't clobber existing permissions/env. The commands use `${CLAUDE_PROJECT_DIR}` so they resolve without the plugin.
4. Write `<repo>/.claude/hooks/using-t4.snapshot.md` = the **current** `using-t4` SKILL.md body. Without the plugin, `t4-session-start` has no `${CLAUDE_PLUGIN_ROOT}` to read from, so it falls back to this snapshot for full-content injection (else it injects only a short "invoke using-t4" directive). Refresh the snapshot when `using-t4` changes.
5. Tell the user the hooks are in and what the `t4-gate` will block, so a denied `gh pr create` / `git reset --hard` isn't a surprise.

## Notes

- **Marker-guarded:** every hook exits silently unless `<cwd>/.claude/t4.json` exists, so a copy leaking into a non-T4 checkout does nothing.
- **Fail-safe:** no bash on the machine → `run-hook.cmd` exits 0 and the hooks become no-ops (a missing reminder, never a broken session).
- **The gate never auto-approves** — silence means "no opinion, normal permission flow"; it only ever adds a `deny` or an `ask`.
- **Quote every path in a `command`, always.** An unquoted path containing a space makes the hook **never run, silently** — no session error, no transcript record, nothing from `claude doctor`. On Windows a path with a space is the normal case (`C:\Program Files`, a user directory with a space), so a repo wired by hand this way has **no gate at all and no way to tell** — the same end state as a missing `t4.json`. Write `"<path>" <arg>`, never `<path> <arg>`. `tests/hooks/test-command-quoting.sh` checks the wiring this bootstrap ships and carries a positive control, because a checker nobody has seen fail has not been shown to detect anything.

## Ship gate: verify + CI — the layer that actually holds

Injected reminders are soft and PreToolUse denies only cover *agent-run* commands. The genuinely un-bypassable enforcement is verification the machine runs itself:

1. **Local ship gate (opt-in).** Set `.claude/t4.json` `"verify"` to the repo's test command. `t4-gate` **runs it itself** before `gh pr merge` and blocks on failure — real, un-forgeable, because the hook runs the tests rather than trusting a claim. Empty = off. It runs on **merge only** (not the iterative `create`), so keep `"verify"` a **fast** suite (unit + build + lint) and leave slow e2e to the CI layer below. `gh pr merge` also `ask`s the human to confirm `/scrutinize` + `/code-review` ran — **skipped when `.claude/t4.json` sets `"autoMerge": true` or `"afk": true`** (an unattended/AFK run under standing authorization; the `verify` deny still holds).
2. **Server-side gate (the real guarantee).** Install the workflows from `references/ci/` and make `lint`/`typecheck`/`test`/`build` **required status checks** on `main`, with **direct pushes to `main` disallowed** — the full procedure, ruleset commands, and CD gating are in **`ci-cd-layer.md`**. This is the only layer that also catches a human merging on the web and that `--no-hooks` can't skip. Keep its fast subset in sync with `.claude/t4.json` `"verify"`.
3. **CI check from the local side (opt-in fallback).** Where a ruleset isn't available, `.claude/t4.json` `"requireGreenCI": true` makes `t4-gate` run `gh pr checks` before `gh pr merge` and **deny while any check is failing or still pending** — including under `"autoMerge"`/`"afk"`. Weaker than a ruleset (it binds only agent-run commands), so use it as a stopgap and say so.

Honest scope: the local gate raises the floor for agent-run merges; the CI required-check is what makes "no merge without a green verify" actually true.

**AFK note.** Under `.claude/t4.json` `"afk": true` the gate permits `git reset --hard` / `git clean` so an unattended run can revert a parked item to green (`t4-afk`); force-push and `branch -D` stay blocked. When `verify` fails, the deny reason includes the last lines of the command's output, so an unattended agent can diagnose it and write a park note.

## Troubleshooting

| Symptom | Likely cause → fix |
|---|---|
| **The layer was never installed at all** | Check this **before** the marker row below: the two look identical from outside and the fixes differ. `.claude/hooks/` is absent or empty, so **there is no .claude/hooks/ for a marker to point at** and adding `.claude/t4.json` changes nothing. A repo whose docs are present *looks* bootstrapped, so nobody checks — `pal-mcp-server` ran this way while its own `CLAUDE.md` described gates that did not exist. → Retrofit: `SKILL.md` step 11 to confirm, then steps 6–8. |
| **No hook fires, but `.claude/hooks/` is populated** | The repo has no `.claude/t4.json` marker (every hook exits silently without it) → add it. Or the plugin isn't installed / `.claude/settings.json` doesn't register the hooks → check the install path (plugin vs bootstrap). |
| **Hooks silent on Windows only** | `run-hook.cmd` found no `bash` → install Git for Windows (it looks in `C:\Program Files\Git\bin\bash.exe` then `PATH`). By design it exits 0 (no-op) rather than erroring. |
| **`using-t4` not re-injected after a compaction** | The session-start dedup lock must be the **time-window** form (`hooks/t4-session-start`); a permanent per-session lock suppresses the `compact` re-inject. Confirm `hooks.json` matcher is `startup\|clear\|compact`. |
| **`using-t4` injection rejected as too large** | The dispatcher content exceeds the token budget (`tests/hooks/test-dispatcher-content.sh`, ≤ 9000 B) → trim it; keep leaf detail in the target skill, not the injected map. |
| **The gate denies a legitimate command** | Detection is anchored to a **command position** and the git/`gh` **subcommand**, so the pattern inside a quoted message (`git commit -m "reset --hard"`) doesn't trip it — but a genuine invocation reached another way (a script, an alias) can still be caught → run it yourself, or rephrase. |
| **`gh pr create` / `gh pr merge` blocked with "verify failed"** | `.claude/t4.json` `"verify"` command is failing (or timing out at 600 s) → fix the tests, or set `"verify": ""` to disarm the local ship gate. |
| **`gh pr merge` blocked with "checks are not green"** | `"requireGreenCI": true` and a check is failing **or still pending** (`gh pr checks` exits 8 while pending) → wait for CI, or fix the red check. In a repo with no CI at all the same call reports non-zero → drop the flag. See `ci-cd-layer.md`. |
| **Injected twice / duplicate reminder** | Both delivery paths (plugin B + bootstrap A) are active and their per-`session_id` locks don't share a `$TMPDIR` → they should resolve to the same lock dir; verify `T4_HOOK_LOCK_DIR` isn't overridden differently per path. |
| **A non-T4 repo is affected** | Shouldn't happen (marker-guarded) — a stray `.claude/t4.json` leaked into that checkout → remove it. |
