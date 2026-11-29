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
| Before merge / ship | `/code-review` + `/scrutinize` | Correctness + outsider perspective |
| Touching a security boundary | `/security-review` | Every time code crosses auth/secret/token |
| After implementation | `/verify` | Confirm the feature works in the app |

## Verification mandate

Run `bash tests/hooks/run-all.sh` to verify every change — the bash contract suite is the
repo's test suite (hooks + gate + guards + skills) and its CI `tests` job. This repo has no
frontend; the closest to an end-to-end check is the CI `skill-discovery` job, which runs the
real installer (`npx skills@1 add . --list`) and asserts every `SKILL.md` is discoverable — run
it locally when a skill's directory structure changes, since the installer stops descending at
the first `SKILL.md` in a directory (see #45).

## OpenCode (advisory, read-only)

OpenCode is a second-model **reviewer and assistant** on this repo (#440). It **never changes
code**: no job has `contents: write`, and none commits, pushes, opens PRs or edits files. Claude
is the developer. The design and most of the code come from `Slow-Inc/OrionFX` (PRs #144, #148,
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

### Before `gh pr merge`

1. Wait for the `review` check (`gh pr checks <n> --watch`).
2. Read the review (`gh api repos/xenodeve/xeno-skills/pulls/<n>/reviews`, author
   `opencode-agent[bot]`, body starting `OpenCode review of <sha>`) and its inline comments. Its
   `commit_id` must be the current head; after a push, wait for the new review.
3. For each finding: fix it if valid, or reply in the thread saying why not. Each push starts a
   new review; repeat until the latest review at the head has no open blocker or major. Stop
   and ask the owner if the same finding returns after 3 rounds.

The summary ends with **`Verdict: <n> blocker, <n> major`**, computed by `post.py` (it counts
every `[blocker]`/`[major]` tag in the summary and inline bodies, overcounting rather than
undercounting). A review missing a section for a skill that ran, or the `Skipped:` line, is not
posted. Do not change the format without changing the merge gate (#441), which will parse it.
Until #441 lands the review is **advisory evidence**: it does not replace `/code-review`,
`/scrutinize`, `/security-review` or `/verify`.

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
| ก่อน merge / ship | `/code-review` + `/scrutinize` | correctness + มุมมองคนนอก |
| แตะ security boundary | `/security-review` | ทุกครั้งที่โค้ดข้าม auth/secret/token |
| หลัง implementation | `/verify` | ยืนยันว่า feature ทำงานจริงในแอป |

## Verification mandate

รัน `bash tests/hooks/run-all.sh` เพื่อ verify ทุกการเปลี่ยนแปลง — bash contract suite คือ
ชุดเทสต์ของ repo (hooks + gate + guards + skills) และตรงกับ CI job `tests` repo นี้ไม่มี
frontend; สิ่งที่ใกล้เคียง E2E มากที่สุดคือ CI job `skill-discovery` ซึ่งรัน installer จริง
(`npx skills@1 add . --list`) และยืนยันว่าทุก `SKILL.md` ถูกค้นพบ — รันเองเมื่อโครงสร้าง
directory ของ skill เปลี่ยน เพราะ installer หยุดไล่ลงที่ `SKILL.md` แรกของ directory (ดู #45)

## OpenCode (เป็นคำแนะนำ อ่านอย่างเดียว)

OpenCode เป็น **reviewer และผู้ช่วย** จาก model ตัวที่สองของ repo นี้ (#440) และ **ไม่เปลี่ยนโค้ดเลย**
ไม่มี job ไหนมี `contents: write` และไม่มี job ไหน commit, push, เปิด PR หรือแก้ไฟล์ Claude คือผู้พัฒนา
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

### ก่อน `gh pr merge`

1. รอ check `review` (`gh pr checks <n> --watch`)
2. อ่าน review (`gh api repos/xenodeve/xeno-skills/pulls/<n>/reviews` ผู้เขียน
   `opencode-agent[bot]` body ขึ้นต้นด้วย `OpenCode review of <sha>`) และ comment แบบ inline ของมัน
   `commit_id` ต้องเป็น head ปัจจุบัน หลัง push ให้รอ review ใหม่
3. ทุกข้อที่พบ: แก้ถ้าถูกต้อง หรือตอบใน thread ว่าทำไมไม่แก้ ทุกครั้งที่ push จะเริ่ม review ใหม่
   ทำซ้ำจนกว่า review ล่าสุดที่ head ไม่มี blocker หรือ major ค้าง ถ้าข้อเดิมกลับมาหลัง 3 รอบ
   ให้หยุดแล้วถาม owner

summary จบด้วย **`Verdict: <n> blocker, <n> major`** ซึ่ง `post.py` คำนวณ (นับทุก tag
`[blocker]`/`[major]` ใน summary และ body ของ inline นับเกินดีกว่านับขาด) review ที่ขาด section ของ
skill ที่รัน หรือขาดบรรทัด `Skipped:` จะไม่ถูกโพสต์ อย่าเปลี่ยนรูปแบบโดยไม่แก้ merge gate (#441)
ที่จะอ่านบรรทัดนี้ จนกว่า #441 จะลง review นี้เป็น **หลักฐานประกอบการตัดสินใจ** ไม่ได้แทน
`/code-review`, `/scrutinize`, `/security-review` หรือ `/verify`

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

<!-- lang:end -->
