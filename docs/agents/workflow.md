<!-- lang:en -->
# Agent Workflow

How agents plan and implement in this repo, and which skills to invoke automatically.

## Development workflow

When planning or implementing a feature, follow this order:

1. **`/grill-me`** — stress-test the concept first (interview-style)
2. **`/grill-with-docs`** — challenge the plan against existing ADRs in `docs/adr/`
3. **Survey the change sites** — enumerate every place the change touches, before the plan exists (see the skill)
4. **`/to-prd`** — create a PRD from the grilled plan (one PRD per epic), carrying the survey as its change inventory
5. **`/to-issues`** — break the PRD into GitHub issues on `xenodeve/xeno-skills` with triage labels (one issue per deliverable)
6. **`/tdd`** — implement test-first, then make the tests pass

Hard ordering: **PRD → issues → PR**. Never open a PR without a referenced issue.

## Auto-triggered skills

| Trigger | Skill | Condition |
|---|---|---|
| Bug / error / stack trace | `/debug-mantra` | Start a debug session every time |
| After fixing a bug | `/post-mortem` | Record root cause + fix + validation |
| After writing or changing code | `/simplify` | Before committing — check over-engineering |
| Editing UI / frontend | `/impeccable` | Every time a component or CSS is touched |
| Before merge / ship | `/code-review` + `/scrutinize` | Correctness + outsider perspective. When `requireOpenCodeReview` is on, the OpenCode review takes their place: see [Review gates](#review-gates--opencode-merge-gate-441) |
| Touching a security boundary | `/security-review` | Every time code crosses auth/secret/token |
| After implementation | `/verify` | Confirm the feature works in the app |

## Verification mandate

Run `bash tests/hooks/run-all.sh` to verify every change — the bash contract suite is the
repo's test suite (hooks + gate + guards + skills) and its CI `tests` job. This repo has no
frontend; the closest to an end-to-end check is the CI `skill-discovery` job, which runs the
real installer (`npx skills@1 add . --list`) and asserts every `SKILL.md` is discoverable — run
it locally when a skill's directory structure changes, since the installer stops descending at
the first `SKILL.md` in a directory (see #45).

## OpenCode (read-only reviewer)

OpenCode is a second-model **reviewer and assistant** on this repo (#440). It **never changes
code**: no job has `contents: write`, and none commits, pushes, opens PRs or edits files. Claude
is the developer. Its PR review is a **merge gate** when `requireOpenCodeReview` is on: see
[Review gates](#review-gates--opencode-merge-gate-441). The design and most of the code come from `Slow-Inc/OrionFX` (PRs #144, #148,
#163); setup steps are in `docs/agents/opencode-setup.md`.

Every job runs the shared action `.github/actions/opencode-run`:

1. **Install** the pinned CLI (`opencode-ai@1.19.6`) before any key exists in the job.
2. **Install the reviewer skills** from `.github/opencode/skills/<name>.md` into
   `.opencode/skills/<name>/SKILL.md` (`install-skills.sh`). They are not stored as `SKILL.md`
   because the `npx skills` installer scans the whole tree and would ship them to every user
   (measured: 74 → 82 skills). The copy next to the action is used, so on PR events the skills
   come from the **base** revision. Before installing, it deletes everything a PR could use to
   reach the reviewer through OpenCode's own loading: all of `.opencode/` (skills, the singular
   `skill/` that opencode-ai 1.19.6 also reads, plugins, agents, commands), `.claude/skills`,
   `.agents/skills`, and `opencode.json` / `opencode.jsonc`, whose `skills.paths` are scanned
   last and would win on a duplicate name.
3. **Sign in and run in one step.** The job's GitHub OIDC token is exchanged for a 1-hour
   OpenCode key (no repo secret); the key lives only in that step's process env. The CLI runs
   with a deny-by-default tool policy: `read`, `glob`, `grep`, `list` in the checkout plus the
   `skill` tool. No bash, edit, web, or reads outside the checkout, and no GitHub token. A
   liveness watchdog (`watchdog.py`) replaces a fixed timeout.
4. **Post** as the OpenCode GitHub App (`opencode-agent[bot]`). A trusted step mints an App
   installation token through a second OIDC exchange (`with-app-token.sh`: mint, mask, run,
   revoke; exit 3 = token not scoped to exactly this repo, 4 = no token). The job's own
   `GITHUB_TOKEN` is read-only except `pull-requests: write` on the review job, used only for
   the "OpenCode unavailable" notice.

**Trusted tooling runs from the base revision.** The repo is public, so on PR events every
script that holds a token (the action, `app-token.sh`, `with-app-token.sh`, `post.py`,
`install-skills.sh`) runs from a fresh `_trusted/` checkout of the PR's base. The one exception
is the bootstrap PR that introduces the tooling, while `main` has none. The workflow file itself
still comes from the PR head on `pull_request`; the trust boundary is write access to the repo.

| Workflow | Trigger | Can | Cannot |
|---|---|---|---|
| `opencode-review.yml` | `pull_request` from same-repo branches, collaborator authors, non-draft, non-bot | Run the review skills (always `code-review`, `scrutinize`, `simplify`, `t4-gates`; `security-review`, `test-quality`, `skill-contract` when their path trigger holds, see `.github/opencode/skills/README.md`) and submit ONE review (`event: COMMENT`, `commit_id` = head) with inline comments on diff lines (at most 15) | Approve, request changes, push, merge |
| `opencode-ask.yml` | A comment starting `/oc ` or `/opencode ` by OWNER/MEMBER/COLLABORATOR | Read the repo and reply once | Change code |
| `opencode-audit.yml` | `schedule` (Mon 02:00 UTC) + `workflow_dispatch` | Review the last week of `main` and check the ledger against the code; open ONE bilingual issue labelled `needs-triage` + `ci`, or comment on the open one | Close or edit issues |
| `opencode-triage.yml` | `issues: opened` by a trusted author | Add one Component label and one triage role when the issue has none (never `wontfix`); ask for a missing EN/TH part | Close issues, edit the body |
| `opencode-dispatch.yml` | `workflow_dispatch` with `prompt` | Answer to the job summary or as an issue comment | Change code |

**Service accounts** (OpenCode Console, created 2026-11-29). Both are OIDC, pinned to repo ID
1286536411, Models: Request only, any IP:

- **"xeno-skills PR Review"**, client ID in repo variable `OPENCODE_PR_CLIENT_ID`: runs from
  pull requests (`opencode-review`, and `/oc` on PR review comments).
- **"xeno-skills Automation"**, client ID in repo variable `OPENCODE_AUTOMATION_CLIENT_ID`: runs
  from branch `main` only (`/oc` on issue comments, audit, triage, dispatch).

The client IDs are credential IDs, not secrets: each works only with an OIDC token from this
repo on the allowed ref. They live in repo variables because secret scanning misreads their
prefix as a payment key. To revoke access, disable the account in the Console.

**What the reviewer can use.** The same as in OrionFX: the review skills above through the
`skill` tool, and `read`, `glob`, `grep`, `list` over the whole checkout of the PR head. One
difference: the skills come from the base revision, not from the PR.

The summary ends with **`Verdict: <n> blocker, <n> major`**, computed by `post.py` (it counts
every `[blocker]`/`[major]` tag in the summary and inline bodies, overcounting rather than
undercounting). A review missing a section for a skill that ran, or the `Skipped:` line, is not
posted. The merge gate parses this line: do not change the format without changing
`hooks/t4-opencode-gate`. The review → fix loop before `gh pr merge` is in
[Review gates](#review-gates--opencode-merge-gate-441).

### When OpenCode is unavailable

Infrastructure failures (model 429, sign-in or App-token failure, stall, hard cap, malformed
review, empty answer) do **not** turn the `review` check red. A final step posts
`OpenCode unavailable: <cause>` as an issue comment (never a review) and exits 0. The check is
red only on config or security causes: an empty client-id variable, a missing `id-token`
permission, a tool-policy breach, an App token not scoped to exactly this repo, or GitHub
refusing the notice itself. Record the gate as `not-run` with that cause.

### Run budgets and limits

| Workflow | idle (min) | hard cap (min) | job `timeout-minutes` |
|---|---|---|---|
| `opencode-review.yml` | 4 | 20 | 30 |
| `opencode-ask.yml` | 4 | 9 | 14 |
| `opencode-audit.yml` | 4 | 15 | 20 |
| `opencode-dispatch.yml` | 4 | 12 | 17 |
| `opencode-triage.yml` | 4 | 7 | 12 |

The idle budget is a margin over one silent model turn, carried over from OrionFX, not
measured here; tune it from each run's job-summary **longest silence**. Free models are refused
from CI (`429 FreeUsageLimitError`); the model is set once, in the action's `model` default
(`opencode-go/deepseek-v4.1-flash`). Fork PRs get no review. Workflows on `issue_comment`,
`issues`, `schedule` and `workflow_dispatch` run from `main`, so they work only after merge.

## Review gates — OpenCode merge gate (#441)

This section is the before-merge review policy, ported from `Slow-Inc/OrionFX` (#149, PR #150 at
`116845f`, owner decision 2026-11-28). It applies when `"requireOpenCodeReview": true`, and the
"Before merge / ship" row above points here. It supersedes any wording that calls the OpenCode
review advisory only.

**The hook is the real gate.** `t4-opencode-gate` (canonical `hooks/t4-opencode-gate`, shipped by
the plugin and copied by the bootstrap) runs on Bash, PowerShell and Monitor commands and on
GitHub MCP merge tools. It is on when `"requireOpenCodeReview": true` is set in the working-tree
`.claude/t4.json` **or** in the default branch's copy, which it reads with `gh api`. When the
default branch has it on, that copy's settings win (bot login, `riskPaths`, cap), so an
uncommitted edit or an old worktree cannot switch it off. The config is read from the repo the
merge **targets** (`--repo`, `-R`, a PR URL), not only from the one the project directory
resolves to. Deviations from OrionFX, because this copy runs in every repo: without a local
`.claude/t4.json`, a command that does not say "merge" gets no opinion, and a merge is judged by
the target repo's default-branch config alone; an HTTP 404 for that config means the gate is off
there (no T4 config, or a new repo's first PR). Every other read error denies.

### Who reviews

| Case | Review | Record the gate checks |
|---|---|---|
| Every PR | OpenCode: the `review` check, posted by `opencodeBotLogin` (`opencode-agent[bot]`) | The latest review at the head SHA ends with `Verdict: 0 blocker, 0 major`. Every thread the bot opened on the PR, in any round, is resolved and either answered by you or outdated. |
| A changed file (or a rename's old path) matches `riskPaths` | OpenCode **plus** one independent subagent review | PR comment whose first line is `<!-- t4:independent-review head=<sha> -->`, followed by the findings and how each was handled |
| OpenCode is down: model 429, App token failure, timeout, or the `review` check finished without a review for an infra reason | Fallback self-review with subagents: `code-review`, `scrutinize`, `simplify`, plus `security-review` when relevant | PR comment whose first line is `<!-- t4:opencode-fallback head=<sha> reason="<cause>" -->`, **and** the independent-review comment, both at the head SHA. A **completed** `review` check run at the head is also required, so the fallback cannot be used while OpenCode is still running |

With the gate on, the OpenCode review **is** the `code-review` + `scrutinize` gate, and outside
these cases the agent does not spawn subagents to review its own work. TDD, `verify`, and the
in-session `simplify` / `security-review` triggers stay the agent's own work. With the gate off,
the table at the top of this file applies unchanged.

### The only merge command that passes

```
gh pr merge <number|PR URL> --squash --match-head-commit <head sha>
```

Run it as **the only command in the tool call**, with plain `gh` (no path, no call operator):
another statement in the same call could change which `gh` runs (`export PATH=…`, `hash -p`,
`alias`, `cd`). A trailing `# comment` is allowed. `--squash` is this repo's ruleset rule; the
hook itself accepts any strategy flag. The gate refuses, fail-closed, any other text that looks
like a merge: `pr merge`, `/pulls/<n>/merge`, `mergePullRequest` or `enablePullRequestAutoMerge`,
counted in the raw text, with quotes and escapes stripped, and in the lexed words. That covers:

- wrappers and prefixes: `bash -c`, `eval`, `xargs`, `{ …; }`, `if …; then`, `time`, `env`,
  `command`, `VAR=x`;
- other routes: aliases, `gh -R x pr merge`, `gh api … merge`, two merges in one command;
- anything but a plain word after `gh [-R <repo>] pr` (`gh pr $'…'`, `gh pr -R x merge`,
  `gh pr $SUB`), and any unquoted `$NAME`, `${…}`, `$(…)` or backtick in merge-like text
  (`gh${IFS}pr${IFS}merge`). `git merge $BRANCH` is not merge-like and is not touched.

It also refuses a missing or branch selector, a missing or stale `--match-head-commit`, `--auto`
in any spelling, `--admin`, unknown flags, and shell expansion in the merge arguments (`$`, a
backtick, `{ }`, `* ? [ ]`, `( )`, PowerShell `@splat`, a word-changing line continuation). Put a
subject with parentheses in quotes.

**A non-merge command that merely mentions a merge is refused too** (`rg 'pr merge' docs/`,
`git commit -m '… pr merge …'`): telling a mention from a disguised merge needs the full shell
grammar, so the gate fails closed on purpose. Put such text in a file (`--body-file`, `-F`) or a
heredoc. A heredoc body is data only when every command in the call is a known data sink
(`cat`, `tee`, `git`, `echo`, `printf`, `gh` except `gh api`, `Set-Content`, `Add-Content`,
`Out-File`, `Write-Output`, an assignment) and no word names an interpreter; otherwise it is
scanned as code (`bash <<X`, `cat <<X | sh`, `@'…'@ | iex`, `gh api --input - <<X`).

### The review → fix loop

1. **Push.** OpenCode reviews the new head. Wait for it: `gh pr checks <n> --watch`.
2. **Read the latest review at the current head:** `gh api repos/<owner>/<repo>/pulls/<n>/reviews`,
   author `opencode-agent[bot]`, `commit_id` = head SHA. Read its summary, its last line
   `Verdict: <n> blocker, <n> major`, and its inline threads. A finding can live only in the
   summary, because inline comments are capped at 15.
3. **Handle every finding.** Fix it if it is valid; otherwise reply on its thread with the reason.
   Then **resolve the thread**. A resolved thread passes only with your reply, or when it is
   outdated because the fix changed its line. Thread ids: `pullRequest.reviewThreads { id
   isResolved }` in GraphQL; resolve with `gh api graphql -f query='mutation{resolveReviewThread(input:{threadId:"<id>"}){thread{isResolved}}}'`.
4. **If you pushed a fix, go back to step 1.** The new head needs its own review with
   `Verdict: 0 blocker, 0 major`. Threads from older rounds still count.
5. **Merge only when the gate passes**, with the command above. On a risk-path PR, re-post the
   independent-review comment after each push, naming the new head.
6. **Round cap.** `opencodeMaxRounds` (default 5) caps the loop, counted as OpenCode reviews on
   distinct commits. Above the cap a failing gate says **stop and ask the owner**: do not push
   another round; report the open findings and wait.
7. **Repeat rule.** If the same finding comes back a third time, stop and ask the owner, even
   below the cap. The hook does not detect repeats; this is the agent's own procedure.

### Markers

Post each marker as the **first line** of its own comment, from your own account
(`gh pr comment <n> --body-file <file>`). The gate ignores a marker in a code fence, a
blockquote or a later line, and accepts it only when the author is not a bot and is `OWNER`,
`MEMBER` or `COLLABORATOR`, the SHA is the full 40-character head, the fallback `reason` is a
real cause (not empty, not `...`), and the independent-review comment has text below the marker.
The block message prints markers with placeholders only, so pasting it satisfies nothing.

```
<!-- t4:independent-review head=<40-char head sha> -->
Independent review (subagent: code-review + scrutinize) of <sha>:
1. <finding> — fixed in <commit>
2. <finding> — not fixed: <reason>
```

```
<!-- t4:opencode-fallback head=<40-char head sha> reason="model 429 FreeUsageLimitError on run <id>" -->
```

### Switching it on

`.claude/t4.json` carries `requireOpenCodeReview`, `opencodeBotLogin`, `opencodeMaxRounds` and
`riskPaths` (globs: `**` spans directories, `*` stays within one). Ship the gate with the switch
off, merge, then set it to `true` in a follow-up PR, the OrionFX sequence. The bootstrap's
OpenCode step sets it in a new repo once the first review has posted.

### `T4-Gates` trailer

With the gate on, `code-review=ran` and `scrutinize=ran` mean OpenCode reviewed the work, or the
fallback subagent review ran. The trailer is written when you commit, usually before OpenCode
has run, so `not-run` is the honest value then. The merge gate enforces the review; the trailer
does not.

### Limits

- **It binds Claude only.** In this repo the ruleset `T4 main gate` (active, no bypass actors)
  requires a PR, squash merges and **resolved review threads**, and blocks deletion and
  force-push, so an unresolved OpenCode thread also stops a web merge. It has no required
  status check, so a web merge does not see the verdict line (server-side check: OrionFX #166).
- **How it blocks.** A PreToolUse `deny` JSON on stdout with exit 0, like `t4-gate`, never an exit
  code: on Windows `run-hook.cmd` runs `exit /b %ERRORLEVEL%` inside a `( … )` block, which
  expands to 0 at parse time. Allow = exit 0 with empty stdout.
- **Fail closed:** a `gh` or API error, GraphQL `errors`, a checker crash, output that is not one
  deny object, an unexpected exit or signal, perl missing while the switch is on locally, the
  100 s `gh` budget, and a hook timeout (`timeout: 150`, `onFailure: "block"`; OrionFX records
  that `onFailure` needs Claude Code ≥ 2.1.295).
- **"Trusted" is identity-based.** The agent posts as the OWNER account too, so a trusted reply
  does not prove a human wrote it.
- **A text hook cannot see indirect forms:** `$(…)`, a variable holding the command, encoded
  commands, a script written in one call and run in another. The ruleset is the backstop.
- `run-hook.cmd` exits 0 when bash is missing (fail-open), one more reason the gate relies on the
  deny JSON plus the ruleset.
- More than 100 review threads on a PR is blocked: the gate does not page them.
- The hook registration is working-tree; reading the default branch closes the invisible-disable
  case, not a determined local edit.
- Dependabot PRs get no OpenCode review (bot authors are skipped): use the fallback.
<!-- lang:end -->

<!-- lang:th -->

# Workflow ของ Agent

วิธีที่ agent วางแผนและ implement ใน repo นี้ และ skill ใดที่ควร invoke อัตโนมัติ

## Development workflow

เมื่อวางแผนหรือ implement feature ให้ทำตามลำดับนี้:

1. **`/grill-me`** — ทดสอบแนวคิดก่อน (แบบ interview)
2. **`/grill-with-docs`** — ท้าทายแผนกับ ADR ที่มีใน `docs/adr/`
3. **Survey change sites** — ระบุทุกจุดที่การเปลี่ยนแปลงแตะถึง ก่อนที่จะมีแผน (ดูใน skill)
4. **`/to-prd`** — สร้าง PRD จากแผนที่ grill แล้ว (หนึ่ง PRD ต่อหนึ่ง epic) พร้อม change inventory
5. **`/to-issues`** — แตก PRD เป็น GitHub issues บน `xenodeve/xeno-skills` พร้อม triage labels (หนึ่ง issue ต่อหนึ่ง deliverable)
6. **`/tdd`** — implement แบบ test-first แล้วทำให้เทสต์ผ่าน

ลำดับบังคับ: **PRD → issues → PR** ห้ามเปิด PR โดยไม่มี issue อ้างอิง

## Auto-triggered skills

| Trigger | Skill | เงื่อนไข |
|---|---|---|
| Bug / error / stack trace | `/debug-mantra` | เริ่ม debug session ทุกครั้ง |
| หลังแก้ bug | `/post-mortem` | บันทึก root cause + fix + validation |
| หลังเขียน/เปลี่ยนโค้ด | `/simplify` | ก่อน commit — เช็ค over-engineering |
| แก้ UI / frontend | `/impeccable` | ทุกครั้งที่แตะ component หรือ CSS |
| ก่อน merge / ship | `/code-review` + `/scrutinize` | correctness + มุมมองคนนอก เมื่อเปิด `requireOpenCodeReview` review ของ OpenCode จะทำหน้าที่แทนสองตัวนี้ ดู [Review gates](#review-gates--opencode-merge-gate-441-1) |
| แตะ security boundary | `/security-review` | ทุกครั้งที่โค้ดข้าม auth/secret/token |
| หลัง implementation | `/verify` | ยืนยันว่า feature ทำงานจริงในแอป |

## Verification mandate

รัน `bash tests/hooks/run-all.sh` เพื่อ verify ทุกการเปลี่ยนแปลง — bash contract suite คือ
ชุดเทสต์ของ repo (hooks + gate + guards + skills) และตรงกับ CI job `tests` repo นี้ไม่มี
frontend; สิ่งที่ใกล้เคียง E2E มากที่สุดคือ CI job `skill-discovery` ซึ่งรัน installer จริง
(`npx skills@1 add . --list`) และยืนยันว่าทุก `SKILL.md` ถูกค้นพบ — รันเองเมื่อโครงสร้าง
directory ของ skill เปลี่ยน เพราะ installer หยุดไล่ลงที่ `SKILL.md` แรกของ directory (ดู #45)

## OpenCode (reviewer แบบอ่านอย่างเดียว)

OpenCode เป็น **reviewer และผู้ช่วย** จาก model ตัวที่สองของ repo นี้ (#440) และ **ไม่เปลี่ยนโค้ดเลย**
ไม่มี job ไหนมี `contents: write` และไม่มี job ไหน commit, push, เปิด PR หรือแก้ไฟล์ Claude คือผู้พัฒนา
review ของ PR เป็น **ด่านก่อน merge** เมื่อเปิด `requireOpenCodeReview` ดู
[Review gates](#review-gates--opencode-merge-gate-441-1)
การออกแบบและโค้ดส่วนใหญ่มาจาก `Slow-Inc/OrionFX` (PR #144, #148, #163) ขั้นตอนการตั้งค่าอยู่ใน
`docs/agents/opencode-setup.md`

ทุก job รัน action ร่วม `.github/actions/opencode-run`:

1. **ติดตั้ง** CLI ที่ pin เวอร์ชันไว้ (`opencode-ai@1.19.6`) ก่อนที่ job จะมี key ใดๆ
2. **ติดตั้ง skill ของ reviewer** จาก `.github/opencode/skills/<name>.md` ไปไว้ที่
   `.opencode/skills/<name>/SKILL.md` (`install-skills.sh`) ไม่เก็บเป็น `SKILL.md` ตั้งแต่แรก
   เพราะ installer ของ `npx skills` ไล่ทั้ง tree และจะติดตั้งไปให้ผู้ใช้ทุกคน (วัดได้: 74 → 82 skill)
   ใช้สำเนาที่อยู่ข้าง action ดังนั้นบน event ของ PR skill จะมาจาก revision **base** ก่อนติดตั้งจะลบ
   ทุกอย่างที่ PR ใช้เข้าถึง reviewer ผ่านการโหลดของ OpenCode เองได้ ได้แก่ `.opencode/` ทั้งหมด (skills,
   `skill/` แบบเอกพจน์ที่ opencode-ai 1.19.6 ก็อ่านด้วย, plugin, agent, command), `.claude/skills`,
   `.agents/skills` และ `opencode.json` / `opencode.jsonc` ซึ่ง `skills.paths` ในนั้นถูกอ่านเป็นลำดับ
   สุดท้ายและจะชนะเมื่อชื่อซ้ำ
3. **Sign in และรันใน step เดียว** แลก OIDC token ของ GitHub job เป็น key ของ OpenCode อายุ 1
   ชั่วโมง (ไม่มี repo secret) key อยู่แค่ใน process env ของ step นั้น CLI รันด้วย tool policy แบบ
   ปฏิเสธเป็นค่าเริ่มต้น: `read`, `glob`, `grep`, `list` ใน checkout บวก tool `skill` ไม่มี bash,
   edit, web หรือการอ่านนอก checkout และไม่มี GitHub token มี liveness watchdog (`watchdog.py`)
   แทน timeout ตายตัว
4. **โพสต์** ในชื่อ OpenCode GitHub App (`opencode-agent[bot]`) step ที่ไว้ใจได้ออก installation
   token ของ App ผ่านการแลก OIDC รอบที่สอง (`with-app-token.sh`: ออก, mask, รัน, revoke; exit 3 =
   token ไม่ได้จำกัดอยู่ที่ repo นี้พอดี, 4 = ไม่ได้ token) `GITHUB_TOKEN` ของ job เป็นแบบอ่าน
   อย่างเดียว ยกเว้น `pull-requests: write` บน review job ซึ่งใช้แค่โพสต์ประกาศ "OpenCode unavailable"

**tooling ที่ไว้ใจได้รันจาก revision base** repo นี้เป็น public ดังนั้นบน event ของ PR ทุก script
ที่ถือ token (action, `app-token.sh`, `with-app-token.sh`, `post.py`, `install-skills.sh`) รันจาก
`_trusted/` ที่ checkout base ของ PR ใหม่ทุกครั้ง ข้อยกเว้นเดียวคือ PR แรกที่นำ tooling เข้ามา
ตอนที่ `main` ยังไม่มี ตัวไฟล์ workflow บน `pull_request` ยังมาจาก head ของ PR อยู่ ขอบเขตความ
ไว้ใจจึงอยู่ที่สิทธิ์เขียน repo

| Workflow | Trigger | ทำได้ | ทำไม่ได้ |
|---|---|---|---|
| `opencode-review.yml` | `pull_request` จาก branch ใน repo เดียวกัน, ผู้เขียนเป็น collaborator, ไม่ใช่ draft, ไม่ใช่ bot | รัน skill ของ review (รันเสมอ: `code-review`, `scrutinize`, `simplify`, `t4-gates`; รัน `security-review`, `test-quality`, `skill-contract` เมื่อ path ตรงเงื่อนไข ดู `.github/opencode/skills/README.md`) และส่ง review หนึ่งครั้ง (`event: COMMENT`, `commit_id` = head) พร้อม comment แบบ inline บนบรรทัดของ diff (ไม่เกิน 15) | approve, request changes, push, merge |
| `opencode-ask.yml` | comment ที่ขึ้นต้นด้วย `/oc ` หรือ `/opencode ` โดย OWNER/MEMBER/COLLABORATOR | อ่าน repo และตอบหนึ่งครั้ง | เปลี่ยนโค้ด |
| `opencode-audit.yml` | `schedule` (จันทร์ 02:00 UTC) + `workflow_dispatch` | review งานหนึ่งสัปดาห์ล่าสุดของ `main` และตรวจ ledger เทียบกับโค้ด; เปิด issue สองภาษาหนึ่งตัวที่ติด label `needs-triage` + `ci` หรือ comment บนตัวที่เปิดอยู่ | ปิดหรือแก้ issue |
| `opencode-triage.yml` | `issues: opened` โดยผู้เขียนที่ไว้ใจได้ | ใส่ Component label หนึ่งตัวและ triage role หนึ่งตัวเมื่อ issue ยังไม่มี (ไม่ใส่ `wontfix`); ขอส่วน EN/TH ที่ขาด | ปิด issue, แก้ body |
| `opencode-dispatch.yml` | `workflow_dispatch` พร้อม `prompt` | ตอบลง job summary หรือเป็น comment บน issue | เปลี่ยนโค้ด |

**Service account** (OpenCode Console สร้างเมื่อ 2026-11-29) ทั้งสองตัวเป็น OIDC, pin กับ repo ID
1286536411, ได้สิทธิ์ Models: Request อย่างเดียว, ใช้ได้จากทุก IP:

- **"xeno-skills PR Review"** client ID อยู่ใน repo variable `OPENCODE_PR_CLIENT_ID`: รันจาก pull
  request (`opencode-review` และ `/oc` บน review comment ของ PR)
- **"xeno-skills Automation"** client ID อยู่ใน repo variable `OPENCODE_AUTOMATION_CLIENT_ID`: รันจาก
  branch `main` เท่านั้น (`/oc` บน issue comment, audit, triage, dispatch)

client ID เป็น ID ของ credential ไม่ใช่ secret แต่ละตัวใช้ได้คู่กับ OIDC token จาก repo นี้บน ref ที่
อนุญาตเท่านั้น เก็บไว้ใน repo variable เพราะ secret scanning อ่าน prefix ผิดว่าเป็น payment key
ถ้าต้องการถอนสิทธิ์ ให้ปิด account ใน Console

**สิ่งที่ reviewer ใช้ได้** เหมือน OrionFX: review skills ข้างบนผ่าน tool `skill` และ `read`, `glob`,
`grep`, `list` ทั่วทั้ง checkout ของ PR head ต่างกันข้อเดียวคือ skills มาจาก base revision ไม่ได้มา
จาก PR

summary จบด้วย **`Verdict: <n> blocker, <n> major`** ซึ่ง `post.py` คำนวณ (นับทุก tag
`[blocker]`/`[major]` ใน summary และ body ของ inline นับเกินดีกว่านับขาด) review ที่ขาด section ของ
skill ที่รัน หรือขาดบรรทัด `Skipped:` จะไม่ถูกโพสต์ merge gate อ่านบรรทัดนี้ อย่าเปลี่ยนรูปแบบโดยไม่แก้
`hooks/t4-opencode-gate` ด้วย loop review → แก้ ก่อน `gh pr merge` อยู่ใน
[Review gates](#review-gates--opencode-merge-gate-441-1)

### เมื่อ OpenCode ใช้งานไม่ได้

ความล้มเหลวของโครงสร้างพื้นฐาน (model ตอบ 429, sign in หรือ App token ล้ม, ค้าง, ชน hard cap,
review ผิดรูปแบบ, คำตอบว่าง) **ไม่** ทำให้ check `review` แดง step สุดท้ายจะโพสต์
`OpenCode unavailable: <cause>` เป็น issue comment (ไม่ใช่ review) แล้ว exit 0 check จะแดงเฉพาะ
สาเหตุจาก config หรือความปลอดภัย: repo variable ของ client-id ว่าง, ไม่มีสิทธิ์ `id-token`,
tool policy ถูกละเมิด, App token ไม่ได้จำกัดอยู่ที่ repo นี้พอดี หรือ GitHub ปฏิเสธประกาศนั้นเอง ให้
บันทึก gate เป็น `not-run` พร้อมสาเหตุนั้น

### งบเวลาและข้อจำกัด

| Workflow | idle (นาที) | hard cap (นาที) | `timeout-minutes` ของ job |
|---|---|---|---|
| `opencode-review.yml` | 4 | 20 | 30 |
| `opencode-ask.yml` | 4 | 9 | 14 |
| `opencode-audit.yml` | 4 | 15 | 20 |
| `opencode-dispatch.yml` | 4 | 12 | 17 |
| `opencode-triage.yml` | 4 | 7 | 12 |

งบ idle เป็นระยะเผื่อเหนือ model turn หนึ่ง turn ที่เงียบ ยกมาจาก OrionFX ไม่ได้วัดที่นี่ ให้ปรับจาก
**longest silence** ใน job summary ของแต่ละรอบ CI ใช้ model ฟรีไม่ได้ (`429 FreeUsageLimitError`)
model ตั้งไว้ที่เดียวคือค่าเริ่มต้น `model` ของ action (`opencode-go/deepseek-v4.1-flash`) PR จาก fork
ไม่ได้รับ review workflow ที่ทำงานบน `issue_comment`, `issues`, `schedule` และ `workflow_dispatch`
รันจาก `main` จึงใช้ได้หลัง merge แล้วเท่านั้น

## Review gates — OpenCode merge gate (#441)

หัวข้อนี้คือ policy การ review ก่อน merge ที่ port มาจาก `Slow-Inc/OrionFX` (#149, PR #150 ที่
`116845f`, owner ตัดสินใจเมื่อ 2026-11-28) ใช้เมื่อ `"requireOpenCodeReview": true` และแถว "ก่อน merge /
ship" ข้างบนชี้มาที่นี่ หัวข้อนี้มีผลเหนือข้อความใดก็ตามที่บอกว่า review ของ OpenCode เป็นแค่คำแนะนำ

**ด่านจริงคือ hook** `t4-opencode-gate` (ต้นฉบับอยู่ที่ `hooks/t4-opencode-gate` plugin เป็นตัวแจก และ
bootstrap คัดลอกไปให้) ทำงานกับคำสั่งของ Bash, PowerShell และ Monitor และกับ tool merge ของ GitHub MCP
มันเปิดเมื่อ `"requireOpenCodeReview": true` อยู่ใน `.claude/t4.json` ของ working tree **หรือ** ในสำเนาของ
default branch ซึ่ง hook อ่านด้วย `gh api` ถ้า default branch เปิดไว้ ค่าในสำเนานั้นชนะ (bot login,
`riskPaths`, เพดานรอบ) การแก้ที่ยังไม่ commit หรือ worktree เก่าจึงปิดมันไม่ได้ config อ่านจาก repo ที่
merge **เข้าไป** (`--repo`, `-R`, URL ของ PR) ไม่ใช่แค่ repo ที่ project directory ชี้อยู่ ต่างจาก OrionFX
เพราะสำเนานี้ทำงานในทุก repo: ถ้าไม่มี `.claude/t4.json` ในเครื่อง คำสั่งที่ไม่มีคำว่า "merge" จะไม่ถูก
แตะ และ merge จะตัดสินจาก config บน default branch ของ repo ปลายทางอย่างเดียว HTTP 404 ตอนอ่าน config
นั้นแปลว่า gate ปิดอยู่ที่ repo นั้น (ไม่มี config ของ T4 หรือเป็น PR แรกของ repo ใหม่) error ตอนอ่านแบบอื่น
ทั้งหมดจะปฏิเสธ

### ใคร review

| กรณี | Review | หลักฐานที่ gate ตรวจ |
|---|---|---|
| ทุก PR | OpenCode: check `review` ที่โพสต์โดย `opencodeBotLogin` (`opencode-agent[bot]`) | review ล่าสุดที่ head SHA จบด้วย `Verdict: 0 blocker, 0 major` และทุก thread ที่ bot เปิดใน PR ไม่ว่ารอบไหน ถูก resolve แล้ว และมีคำตอบจากเรา หรือเป็น outdated |
| ไฟล์ที่เปลี่ยน (หรือ path เดิมของไฟล์ที่ rename) ตรงกับ `riskPaths` | OpenCode **บวก** review อิสระจาก subagent อีกหนึ่งครั้ง | comment ใน PR ที่บรรทัดแรกคือ `<!-- t4:independent-review head=<sha> -->` ตามด้วยสิ่งที่พบและวิธีจัดการแต่ละข้อ |
| OpenCode ใช้ไม่ได้: model ตอบ 429, App token ล้ม, timeout หรือ check `review` จบโดยไม่มี review เพราะเหตุด้าน infra | review ตัวเองแบบสำรองด้วย subagent: `code-review`, `scrutinize`, `simplify` บวก `security-review` เมื่อเกี่ยวข้อง | comment ใน PR ที่บรรทัดแรกคือ `<!-- t4:opencode-fallback head=<sha> reason="<cause>" -->` **และ** comment independent-review ทั้งคู่ที่ head SHA ต้องมี check run `review` ที่ head ซึ่ง **จบแล้ว** ด้วย จึงใช้ทางสำรองระหว่างที่ OpenCode ยังทำงานอยู่ไม่ได้ |

เมื่อเปิด gate review ของ OpenCode **คือ** ด่าน `code-review` + `scrutinize` และนอกจากกรณีข้างบน agent
จะไม่ spawn subagent มา review งานของตัวเอง TDD, `verify` และ trigger `simplify` / `security-review`
ระหว่าง session ยังเป็นงานของ agent เอง ถ้าปิด gate ตารางที่หัวไฟล์นี้ใช้ตามเดิม

### คำสั่ง merge แบบเดียวที่ผ่าน

```
gh pr merge <number|PR URL> --squash --match-head-commit <head sha>
```

รันเป็น **คำสั่งเดียวใน tool call นั้น** ด้วย `gh` เปล่าๆ (ไม่ใส่ path ไม่ใช้ call operator) เพราะคำสั่งอื่น
ใน call เดียวกันเปลี่ยนได้ว่า `gh` ตัวไหนจะรัน (`export PATH=…`, `hash -p`, `alias`, `cd`) ใส่
`# comment` ต่อท้ายได้ `--squash` เป็นกฎของ ruleset ใน repo นี้ ตัว hook ยอมรับ flag กลยุทธ์ทุกแบบ gate จะ
ปฏิเสธแบบ fail-closed กับข้อความอื่นที่ดูเหมือน merge ได้แก่ `pr merge`, `/pulls/<n>/merge`,
`mergePullRequest` หรือ `enablePullRequestAutoMerge` โดยนับทั้งในข้อความดิบ ในสำเนาที่ตัด quote และ
escape ออก และในคำที่ lex แล้ว ซึ่งครอบคลุม:

- ตัวห่อและ prefix: `bash -c`, `eval`, `xargs`, `{ …; }`, `if …; then`, `time`, `env`, `command`,
  `VAR=x`
- ทางอื่น: alias, `gh -R x pr merge`, `gh api … merge`, merge สองครั้งในคำสั่งเดียว
- อะไรก็ตามที่ไม่ใช่คำธรรมดาหลัง `gh [-R <repo>] pr` (`gh pr $'…'`, `gh pr -R x merge`, `gh pr $SUB`)
  และ `$NAME`, `${…}`, `$(…)` หรือ backtick ที่ไม่ได้อยู่ใน quote ในข้อความที่ดูเหมือน merge
  (`gh${IFS}pr${IFS}merge`) ส่วน `git merge $BRANCH` ไม่ดูเหมือน merge PR จึงไม่ถูกแตะ

นอกจากนี้ยังปฏิเสธเมื่อไม่ระบุ PR หรือระบุเป็นชื่อ branch, ไม่มีหรือใช้ `--match-head-commit` ที่เก่าแล้ว,
`--auto` ทุกรูปแบบ, `--admin`, flag ที่ไม่รู้จัก และ shell expansion ใน argument ของ merge (`$`, backtick,
`{ }`, `* ? [ ]`, `( )`, `@splat` ของ PowerShell, line continuation ที่เปลี่ยนคำ) subject ที่มีวงเล็บให้
ใส่ quote

**คำสั่งที่ไม่ใช่ merge แต่แค่เอ่ยถึง merge ก็ถูกปฏิเสธด้วย** (`rg 'pr merge' docs/`,
`git commit -m '… pr merge …'`) การแยกการเอ่ยถึงออกจาก merge ที่ปลอมตัวมาต้องใช้ grammar ของ shell ทั้ง
หมด gate จึงตั้งใจ fail closed ให้ย้ายข้อความแบบนั้นไปไว้ในไฟล์ (`--body-file`, `-F`) หรือ heredoc
body ของ heredoc นับเป็นข้อมูลเฉพาะเมื่อทุกคำสั่งใน call เป็นตัวรับข้อมูลที่รู้จัก (`cat`, `tee`, `git`,
`echo`, `printf`, `gh` ยกเว้น `gh api`, `Set-Content`, `Add-Content`, `Out-File`, `Write-Output`,
การกำหนดตัวแปร) และไม่มีคำไหนเป็นชื่อ interpreter ไม่อย่างนั้นจะถูกสแกนเป็นโค้ด (`bash <<X`,
`cat <<X | sh`, `@'…'@ | iex`, `gh api --input - <<X`)

### Loop review → แก้

1. **Push** แล้ว OpenCode จะ review head ใหม่ รอด้วย `gh pr checks <n> --watch`
2. **อ่าน review ล่าสุดที่ head ปัจจุบัน:** `gh api repos/<owner>/<repo>/pulls/<n>/reviews` ผู้เขียน
   `opencode-agent[bot]` และ `commit_id` = head SHA อ่าน summary บรรทัดสุดท้าย
   `Verdict: <n> blocker, <n> major` และ inline thread ทั้งหมด ข้อที่พบอาจอยู่แค่ใน summary เพราะ
   inline comment มีเพดาน 15 ข้อ
3. **จัดการทุกข้อ** ถ้าถูกต้องให้แก้ ถ้าไม่แก้ให้ตอบใน thread พร้อมเหตุผล แล้ว **resolve thread**
   thread ที่ resolve แล้วจะผ่านก็ต่อเมื่อมีคำตอบของเรา หรือเป็น outdated เพราะการแก้เปลี่ยนบรรทัดนั้น
   id ของ thread ได้จาก `pullRequest.reviewThreads { id isResolved }` ใน GraphQL และ resolve ด้วย
   `gh api graphql -f query='mutation{resolveReviewThread(input:{threadId:"<id>"}){thread{isResolved}}}'`
4. **ถ้า push การแก้ ให้กลับไปข้อ 1** head ใหม่ต้องมี review ของตัวเองที่ได้
   `Verdict: 0 blocker, 0 major` และ thread จากรอบก่อนยังนับอยู่
5. **merge เมื่อ gate ผ่านเท่านั้น** ด้วยคำสั่งข้างบน ถ้า PR แตะ risk path ให้โพสต์ comment
   independent-review ใหม่หลังทุกครั้งที่ push โดยระบุ head ใหม่
6. **เพดานรอบ** `opencodeMaxRounds` (ค่าเริ่มต้น 5) จำกัด loop โดยนับจากจำนวน review ของ OpenCode บน
   commit ที่ต่างกัน ถ้าเกินเพดานแล้ว gate ยังไม่ผ่าน มันจะบอกให้ **หยุดและถาม owner** ห้าม push รอบใหม่
   ให้รายงานข้อที่ยังค้างแล้วรอ
7. **กฎข้อซ้ำ** ถ้าข้อเดิมกลับมาเป็นครั้งที่สาม ให้หยุดและถาม owner แม้ยังไม่ถึงเพดาน hook ไม่ได้ตรวจ
   ข้อซ้ำ ข้อนี้เป็นขั้นตอนที่ agent ต้องทำเอง

### Marker

โพสต์ marker แต่ละตัวเป็น **บรรทัดแรก** ของ comment ของมันเอง จากบัญชีของเรา
(`gh pr comment <n> --body-file <file>`) gate ไม่สนใจ marker ที่อยู่ใน code fence, blockquote หรือ
บรรทัดหลังๆ และยอมรับเมื่อผู้เขียนไม่ใช่ bot และเป็น `OWNER`, `MEMBER` หรือ `COLLABORATOR`, SHA เป็น
head ครบ 40 ตัวอักษร, `reason` ของทางสำรองเป็นสาเหตุจริง (ไม่ว่าง ไม่ใช่ `...`) และ comment
independent-review มีข้อความอยู่ใต้บรรทัด marker ข้อความ block ของ gate แสดง marker เป็น placeholder
เท่านั้น การแปะข้อความนั้นจึงไม่ช่วยให้ผ่าน

```
<!-- t4:independent-review head=<40-char head sha> -->
Independent review (subagent: code-review + scrutinize) of <sha>:
1. <finding> — fixed in <commit>
2. <finding> — not fixed: <reason>
```

```
<!-- t4:opencode-fallback head=<40-char head sha> reason="model 429 FreeUsageLimitError on run <id>" -->
```

### การเปิดใช้

`.claude/t4.json` มี `requireOpenCodeReview`, `opencodeBotLogin`, `opencodeMaxRounds` และ
`riskPaths` (glob: `**` ข้ามหลาย directory, `*` อยู่ใน directory เดียว) ให้ ship gate โดยปิดสวิตช์ไว้
merge แล้วค่อยตั้งเป็น `true` ใน PR ถัดไป ตามลำดับเดียวกับ OrionFX ขั้น OpenCode ของ bootstrap จะตั้งค่า
นี้ใน repo ใหม่เมื่อ review แรกโพสต์แล้ว

### Trailer `T4-Gates`

เมื่อเปิด gate `code-review=ran` และ `scrutinize=ran` แปลว่า OpenCode review งานแล้ว หรือ review สำรอง
ด้วย subagent ได้รันแล้ว trailer ถูกเขียนตอน commit ซึ่งมักเกิดก่อน OpenCode รัน ค่าที่ซื่อตรงตอนนั้นจึง
เป็น `not-run` สิ่งที่บังคับ review คือ merge gate ไม่ใช่ trailer

### ข้อจำกัด

- **ผูกได้แค่ Claude** ใน repo นี้ ruleset `T4 main gate` (active ไม่มี bypass actor) บังคับให้มี PR,
  merge แบบ squash และ **resolve review thread ให้ครบ** และห้ามลบ branch กับ force-push thread ของ
  OpenCode ที่ยังไม่ resolve จึงหยุดการ merge บนเว็บได้ด้วย แต่ ruleset ไม่มี required status check
  การ merge บนเว็บจึงไม่เห็นบรรทัด verdict (check ฝั่ง server: OrionFX #166)
- **วิธี block** คือ JSON `deny` ของ PreToolUse บน stdout แล้ว exit 0 เหมือน `t4-gate` ไม่ใช้ exit code
  เพราะบน Windows `run-hook.cmd` รัน `exit /b %ERRORLEVEL%` อยู่ใน block `( … )` ซึ่งถูกขยายเป็น 0 ตั้งแต่
  ตอน parse การอนุญาต = exit 0 และ stdout ว่าง
- **Fail closed:** `gh` หรือ API error, GraphQL `errors`, ตัวตรวจ crash, output ที่ไม่ใช่ deny object
  ตัวเดียว, exit หรือ signal ที่ไม่คาดคิด, ไม่มี perl ขณะที่สวิตช์ในเครื่องเปิดอยู่, งบเวลา `gh` 100 วินาที
  และ hook timeout (`timeout: 150`, `onFailure: "block"`; OrionFX บันทึกไว้ว่า `onFailure` ต้องใช้
  Claude Code ≥ 2.1.295)
- **"เชื่อถือได้" ดูจากตัวตน** agent ก็โพสต์ในชื่อบัญชี OWNER คำตอบที่เชื่อถือได้จึงไม่ได้พิสูจน์ว่าคน
  เป็นคนเขียน
- **hook ที่อ่านข้อความมองไม่เห็นรูปแบบทางอ้อม:** `$(…)`, ตัวแปรที่เก็บคำสั่ง, คำสั่งที่ encode ไว้,
  script ที่เขียนใน call หนึ่งแล้วรันในอีก call ruleset เป็นด่านสำรอง
- `run-hook.cmd` exit 0 เมื่อไม่มี bash (fail-open) อีกเหตุผลที่ gate พึ่ง deny JSON บวก ruleset
- PR ที่มี review thread เกิน 100 ถูก block เพราะ gate ไม่ได้อ่านหลายหน้า
- การลงทะเบียน hook อยู่ใน working tree การอ่าน default branch ปิดกรณีถูกปิดแบบมองไม่เห็นได้ แต่
  ไม่ใช่การแก้ในเครื่องโดยตั้งใจ
- PR จาก Dependabot ไม่ได้รับ review ของ OpenCode (ผู้เขียนที่เป็น bot ถูกข้าม) ให้ใช้ทางสำรอง
<!-- lang:end -->
