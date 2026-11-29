<!-- lang:en -->
# OpenCode Go automation: setup guide

Status: **LIVING** (2026-11-29). The checklist for wiring OpenCode into this repo (#440), in the order the owner and the agent do it. It covers only the steps that live outside the repo, plus the files involved. It is adapted from `Slow-Inc/OrionFX` `docs/agents/opencode-setup.md` (PR #148 there).

**How it works lives in one place:** `docs/agents/workflow.md` → **OpenCode**. Do not restate it here; when a step changes, change `workflow.md` and the files it names.

## 0. Prerequisites (owner)

- An **OpenCode Go** subscription on the owner's OpenCode Console workspace. Free models are refused from CI (`429 FreeUsageLimitError`).
- Admin rights on the GitHub repo, and `gh` authenticated for it.

## 1. Install the OpenCode GitHub App (owner)

1. Open https://github.com/apps/opencode-agent, then **Install** or **Configure**, and grant this repo.
2. Granting a third-party app access to a repo is an owner decision. An agent must not do it unasked.
3. Prefer **Only select repositories**. The publisher sets the App's permissions (they include `contents: write`), so the repository selection is the only part an installer can narrow.

The App posts reviews and comments as `opencode-agent[bot]`. A trusted step gets its installation token through a second OIDC exchange (audience `opencode-github-action`), separate from the Console model sign-in in step 2.

## 2. Create two Console service accounts (owner, or the agent in the browser with the owner's approval)

In **opencode.ai/console → Settings → Service accounts → Add**, choose **GitHub Actions**:

| Name | Repository | Runs from | Permissions | Allowed IPs |
|---|---|---|---|---|
| `xeno-skills PR Review` | `xenodeve/xeno-skills` | **Pull requests** | Models · Request | blank (runner IPs vary) |
| `xeno-skills Automation` | `xenodeve/xeno-skills` | **Branch** `main` | Models · Request | blank |

The Console pins each account to the repository ID (1286536411) and owner ID it shows. Two accounts are needed because PR events present the OIDC subject `repo:xenodeve/xeno-skills:pull_request`, while `schedule`, `issue_comment`, `issues` and `workflow_dispatch` present `ref:refs/heads/main`.

The Console then shows each account's **client ID** (`sk_…`). It is a credential ID, not a secret, but **never put it in a workflow file**: secret scanning misreads the prefix as a payment key. Store both as repo variables:

```sh
gh variable set OPENCODE_PR_CLIENT_ID --repo xenodeve/xeno-skills --body "<PR Review client ID>"
gh variable set OPENCODE_AUTOMATION_CLIENT_ID --repo xenodeve/xeno-skills --body "<Automation client ID>"
```

**Done on 2026-11-29:** both accounts created by the agent in the owner's browser with the owner's approval, and both variables set (`gh variable list --repo xenodeve/xeno-skills`).

## 3. The files (agent)

| Path | What |
|---|---|
| `.github/actions/opencode-run/` | The shared action: pinned CLI install, reviewer-skill install, OIDC sign-in and run in one step, deny-by-default tool policy, liveness watchdog. The model is set once, in its `model` default. |
| `.github/opencode/` | `app-token.sh` and `with-app-token.sh` (mint, mask, run, revoke the App token), `post.py` (posts the review, computes the `Verdict:` line, triage), `install-skills.sh` |
| `.github/opencode/config.json` | The only per-repo file: component labels, the audit label, and the path patterns that trigger `security-review`, `test-quality` and `skill-contract`. Everything else is shared with the bootstrap bundle (`t4-project-bootstrap` → `references/opencode/`, byte-identical, `tests/skills/test-opencode-bundle.sh`); a new repo gets it all from `setup-opencode.sh` |
| `.github/opencode/skills/` | The reviewer skills as `<name>.md`, and their README (provenance, triggers) |
| `.github/workflows/opencode-*.yml` | review, ask (`/oc`), audit, triage, dispatch |
| `tests/ci/` | `test_opencode_scripts.py` (pytest) and `test-opencode-scripts.sh`, which runs it inside `bash tests/hooks/run-all.sh` |

## 4. Verify

| What | How | When |
|---|---|---|
| PR review | Open the setup PR itself. Then `gh pr checks <n> --watch` and `gh api repos/xenodeve/xeno-skills/pulls/<n>/reviews`. The author must be `opencode-agent[bot]`, the `commit_id` the head SHA, and the summary must include the `Skipped:` list and end with `Verdict: <n> blocker, <n> major`. | Before merge |
| No secret leaks | The job log shows the OIDC token, the Console key and the App token only as `***`. | Before merge |
| Not shipped | CI job `skill-discovery` still finds exactly the `SKILL.md` count under `skills/`. | Before merge |
| `/oc`, audit, triage, dispatch | These run only from `main`. After merge: comment `/oc what does hooks/t4-gate do?`, open a test issue, and run the audit with `workflow_dispatch`. | After merge |
| Budgets and cost | Each run's job-summary line (duration, longest silence); Console → Go usage per run. | First week |

Report honestly what was verified **before** merge and what is still pending **after** merge.

## 5. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `429 FreeUsageLimitError` | A free model was set | Use an `opencode-go/…` model |
| `OpenCode App token exchange failed (HTTP 404)` | The App is not installed on the repo | Step 1 |
| `Model access is disabled` | The model is not enabled for the workspace | Pick a model enabled on the Console → Go page |
| The Console sign-in returns no token | The account's "Runs from" does not match the event, or the variable holds the other account's ID | Step 2 |
| The check is red with a `config:` cause | An empty client-id variable, a missing `id-token: write`, or the reviewer skills could not be installed | Step 2, the workflow's `permissions`, `.github/opencode/skills/` |
| An `OpenCode unavailable: …` comment instead of a review | An infrastructure failure | `workflow.md` → When OpenCode is unavailable; record the gate as `not-run` |

## 6. Pause and revoke

- To pause everything, disable the workflows: `gh workflow disable <name>`.
- To revoke model access, disable or delete the service accounts in the Console.
- To revoke posting, uninstall the App or remove the repo from its selection.
<!-- lang:end -->

<!-- lang:th -->
# ระบบอัตโนมัติ OpenCode Go: คู่มือการตั้งค่า

สถานะ: **LIVING** (2026-11-29) checklist สำหรับต่อ OpenCode เข้ากับ repo นี้ (#440) เรียงตามลำดับที่ owner และ agent ทำ ครอบคลุมเฉพาะขั้นตอนที่อยู่นอก repo และไฟล์ที่เกี่ยวข้อง ดัดแปลงจาก `docs/agents/opencode-setup.md` ของ `Slow-Inc/OrionFX` (PR #148 ที่นั่น)

**วิธีการทำงานอยู่ที่เดียว:** `docs/agents/workflow.md` → **OpenCode** อย่าเขียนซ้ำที่นี่ เมื่อขั้นตอนเปลี่ยน ให้แก้ `workflow.md` และไฟล์ที่มันอ้างถึง

## 0. สิ่งที่ต้องมีก่อน (owner)

- subscription **OpenCode Go** บน workspace ของ OpenCode Console ของ owner CI ใช้ model ฟรีไม่ได้ (`429 FreeUsageLimitError`)
- สิทธิ์ admin บน GitHub repo และ `gh` ที่ล็อกอินกับ repo นั้นแล้ว

## 1. ติดตั้ง OpenCode GitHub App (owner)

1. เปิด https://github.com/apps/opencode-agent แล้วกด **Install** หรือ **Configure** และให้สิทธิ์ repo นี้
2. การให้ app ภายนอกเข้าถึง repo เป็นการตัดสินใจของ owner agent ต้องไม่ทำเองโดยไม่มีคนสั่ง
3. ควรเลือก **Only select repositories** ผู้เผยแพร่เป็นคนกำหนดสิทธิ์ของ App (รวม `contents: write`) ดังนั้นการเลือก repository จึงเป็นส่วนเดียวที่ผู้ติดตั้งจำกัดให้แคบลงได้

App โพสต์ review และ comment ในชื่อ `opencode-agent[bot]` step ที่ไว้ใจได้จะได้ installation token ผ่านการแลก OIDC รอบที่สอง (audience `opencode-github-action`) ซึ่งแยกจากการ sign in ของ model ใน Console ในขั้นที่ 2

## 2. สร้าง service account ใน Console สองตัว (owner หรือ agent ผ่าน browser โดย owner อนุมัติ)

ใน **opencode.ai/console → Settings → Service accounts → Add** เลือก **GitHub Actions**:

| ชื่อ | Repository | Runs from | Permissions | Allowed IPs |
|---|---|---|---|---|
| `xeno-skills PR Review` | `xenodeve/xeno-skills` | **Pull requests** | Models · Request | เว้นว่าง (IP ของ runner เปลี่ยนไปเรื่อยๆ) |
| `xeno-skills Automation` | `xenodeve/xeno-skills` | **Branch** `main` | Models · Request | เว้นว่าง |

Console จะ pin แต่ละ account กับ repository ID (1286536411) และ owner ID ที่แสดง ต้องมีสอง account เพราะ event ของ PR ส่ง OIDC subject เป็น `repo:xenodeve/xeno-skills:pull_request` ส่วน `schedule`, `issue_comment`, `issues` และ `workflow_dispatch` ส่งเป็น `ref:refs/heads/main`

จากนั้น Console จะแสดง **client ID** (`sk_…`) ของแต่ละ account มันเป็น ID ของ credential ไม่ใช่ secret แต่ **ห้ามใส่ในไฟล์ workflow** เพราะ secret scanning อ่าน prefix ผิดว่าเป็น payment key ให้เก็บทั้งสองตัวเป็น repo variable:

```sh
gh variable set OPENCODE_PR_CLIENT_ID --repo xenodeve/xeno-skills --body "<PR Review client ID>"
gh variable set OPENCODE_AUTOMATION_CLIENT_ID --repo xenodeve/xeno-skills --body "<Automation client ID>"
```

**ทำแล้วเมื่อ 2026-11-29:** agent สร้างทั้งสอง account ใน browser ของ owner โดย owner อนุมัติ และตั้ง variable ทั้งสองตัวแล้ว (`gh variable list --repo xenodeve/xeno-skills`)

## 3. ไฟล์ (agent)

| Path | คืออะไร |
|---|---|
| `.github/actions/opencode-run/` | action ร่วม: ติดตั้ง CLI ที่ pin ไว้, ติดตั้ง skill ของ reviewer, sign in ด้วย OIDC และรันใน step เดียว, tool policy แบบปฏิเสธเป็นค่าเริ่มต้น, liveness watchdog ตั้ง model ไว้ที่เดียวคือค่าเริ่มต้น `model` |
| `.github/opencode/` | `app-token.sh` และ `with-app-token.sh` (ออก, mask, รัน, revoke App token), `post.py` (โพสต์ review, คำนวณบรรทัด `Verdict:`, triage), `install-skills.sh` |
| `.github/opencode/config.json` | ไฟล์เดียวที่ต่างกันในแต่ละ repo: label ของ component, label ของ audit และ pattern ของ path ที่ทำให้ `security-review`, `test-quality` และ `skill-contract` รัน ไฟล์อื่นทั้งหมดใช้ร่วมกับ bundle ของ bootstrap (`t4-project-bootstrap` → `references/opencode/` ตรงกันทุก byte ตรวจโดย `tests/skills/test-opencode-bundle.sh`) repo ใหม่ได้ทั้งหมดจาก `setup-opencode.sh` |
| `.github/opencode/skills/` | skill ของ reviewer ในรูป `<name>.md` และ README ของมัน (ที่มา, เงื่อนไขการรัน) |
| `.github/workflows/opencode-*.yml` | review, ask (`/oc`), audit, triage, dispatch |
| `tests/ci/` | `test_opencode_scripts.py` (pytest) และ `test-opencode-scripts.sh` ที่รันมันภายใน `bash tests/hooks/run-all.sh` |

## 4. ตรวจสอบ

| อะไร | วิธี | เมื่อไร |
|---|---|---|
| PR review | เปิด PR ที่ตั้งค่าเองนี้ แล้วรัน `gh pr checks <n> --watch` และ `gh api repos/xenodeve/xeno-skills/pulls/<n>/reviews` ผู้เขียนต้องเป็น `opencode-agent[bot]`, `commit_id` ต้องเป็น head SHA และ summary ต้องมีรายการ `Skipped:` และจบด้วย `Verdict: <n> blocker, <n> major` | ก่อน merge |
| ไม่มี secret รั่ว | log ของ job แสดง OIDC token, key ของ Console และ App token เป็น `***` เท่านั้น | ก่อน merge |
| ไม่ถูก ship | CI job `skill-discovery` ยังเจอ `SKILL.md` เท่ากับจำนวนใต้ `skills/` พอดี | ก่อน merge |
| `/oc`, audit, triage, dispatch | รันจาก `main` เท่านั้น หลัง merge: comment `/oc what does hooks/t4-gate do?`, เปิด issue ทดสอบ และรัน audit ด้วย `workflow_dispatch` | หลัง merge |
| งบเวลาและค่าใช้จ่าย | บรรทัดใน job summary ของแต่ละรอบ (ระยะเวลา, longest silence); Console → Go usage ต่อรอบ | สัปดาห์แรก |

รายงานตามจริงว่าอะไรตรวจแล้ว **ก่อน** merge และอะไรยังค้าง **หลัง** merge

## 5. แก้ปัญหา

| อาการ | สาเหตุ | วิธีแก้ |
|---|---|---|
| `429 FreeUsageLimitError` | ตั้ง model ฟรีไว้ | ใช้ model `opencode-go/…` |
| `OpenCode App token exchange failed (HTTP 404)` | ยังไม่ได้ติดตั้ง App บน repo | ขั้นที่ 1 |
| `Model access is disabled` | model ยังไม่ได้เปิดใช้ใน workspace | เลือก model ที่เปิดไว้ในหน้า Console → Go |
| sign in กับ Console แล้วไม่ได้ token | "Runs from" ของ account ไม่ตรงกับ event หรือ variable เก็บ ID ของอีก account | ขั้นที่ 2 |
| check แดงพร้อมสาเหตุ `config:` | variable ของ client-id ว่าง, ไม่มี `id-token: write` หรือติดตั้ง skill ของ reviewer ไม่ได้ | ขั้นที่ 2, `permissions` ของ workflow, `.github/opencode/skills/` |
| ได้ comment `OpenCode unavailable: …` แทน review | โครงสร้างพื้นฐานล้มเหลว | `workflow.md` → When OpenCode is unavailable; บันทึก gate เป็น `not-run` |

## 6. หยุดชั่วคราวและถอนสิทธิ์

- หยุดทั้งหมดชั่วคราว: ปิด workflow ด้วย `gh workflow disable <name>`
- ถอนสิทธิ์เข้าถึง model: ปิดหรือลบ service account ใน Console
- ถอนสิทธิ์การโพสต์: ถอนการติดตั้ง App หรือเอา repo ออกจากรายการที่เลือก
<!-- lang:end -->
