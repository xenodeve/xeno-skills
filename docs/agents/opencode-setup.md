# OpenCode Go automation: setup guide

Status: **LIVING** (2026-11-28). This is the checklist for wiring OpenCode into a T4 repo (issue #143), in the order the owner and the agent do it. It covers only the steps that live outside the repo, plus the files to copy.

**How it works lives in one place:** `docs/agents/workflow.md` → **OpenCode**. That section covers the jobs, the read-only tool policy, the sign-in, the App-token posting, trusted tooling from the base revision, run budgets, the unavailable notice, the merge rule and the honest limits. Do not restate it here; when a step changes, change `workflow.md` and the files it names.

## 0. Prerequisites (owner)

- An **OpenCode Go** subscription on the owner's OpenCode Console workspace. Free models are refused from CI (`429 FreeUsageLimitError`; see `workflow.md` → Honest limits).
- Admin rights on the GitHub repo or org, and `gh` authenticated for it.

## 1. Install the OpenCode GitHub App (owner)

1. Open https://github.com/apps/opencode-agent, then **Install** or **Configure**, and grant the target repo.
2. Granting a third-party app access to a repo is an owner decision. An agent must not do it unasked.
3. Prefer **Only select repositories** over "All repositories". The publisher sets the App's permissions (they include `contents: write`), so the repository selection is the only part an installer can narrow.

The App is what posts reviews and comments as `opencode-agent[bot]`. A trusted step gets its installation token through a second OIDC exchange (audience `opencode-github-action`), separate from the Console model sign-in in step 2.

## 2. Create two Console service accounts (owner, or the agent in the browser with the owner's approval)

Model access uses GitHub Actions OIDC: no API key is stored anywhere. In **opencode.ai/console → Settings → Service accounts → Add**:

| Name (example) | Where will it run? | Repository | Runs from | Permissions | Allowed IPs |
|---|---|---|---|---|---|
| `<Repo> PR Review` | GitHub Actions | `owner/repo` | **Pull requests** | Models · Request | blank (runner IPs vary) |
| `<Repo> Automation` | GitHub Actions | `owner/repo` | **Branch** `main` | Models · Request | blank |

Why two: PR events (`pull_request`, and `pull_request_review_comment` for `/oc` on an inline review comment) present the OIDC subject `repo:owner/repo:pull_request`, while `schedule`, `issue_comment` (including a comment in a PR's conversation), `issues` and `workflow_dispatch` run from the default branch and present `ref:refs/heads/main`. One account cannot match both. Which workflow uses which account: `workflow.md` → OpenCode.

The Console then shows each account's **client ID** (`sk_…`). It is a credential ID, not a secret: it works only with an OIDC token from that repo on the allowed ref. Even so, **never put it in a workflow file**, because secret scanning misreads the prefix as a payment key. Store both as repo variables:

```sh
gh variable set OPENCODE_PR_CLIENT_ID --repo owner/repo --body "<PR Review client ID>"
gh variable set OPENCODE_AUTOMATION_CLIENT_ID --repo owner/repo --body "<Automation client ID>"
```

## 3. Copy the files (agent)

Copy these from OrionFX and adapt the repo-specific parts. Each file's header comment says what it does and why.

| Path | What | Adapt |
|---|---|---|
| `.github/actions/opencode-run/` | The shared action: pinned CLI install, then OIDC sign-in and run in one step (the key never reaches `GITHUB_ENV`), a deny-by-default tool policy and the liveness watchdog. The model is set once, in its `model` input default. | The model id, if the Go plan enables a different one |
| `.github/opencode/` | `app-token.sh` and `with-app-token.sh` (mint, mask, run, revoke the App token), and `post.py` (posts the review and computes the `Verdict:` line) | `post.py`: the triage label sets (`COMPONENTS`, `ROLES`) and the path patterns that pick the review skills (`SECURITY_PATHS`, `CODE_PATHS`) are OrionFX's |
| `.github/workflows/opencode-*.yml` | review, ask (`/oc`), audit, triage, dispatch. The job `GITHUB_TOKEN` is read-only except `pull-requests: write` on review, used only for the unavailable notice; all other posting uses the App token. | The repo ID in the header comments, the audit schedule |
| `.opencode/skills/`, `.opencode/README.md` | The review skills and where each came from | Repo-specific skills. Check the licence of any third-party skill, and never copy Claude Code's bundled skills verbatim |
| `tests/unit/ci/test_opencode_scripts.py` | Tests of the watchdog, the poster and the budgets | Paths |

Then add the OpenCode block to `CLAUDE.md` → Enforcement and the `workflow.md` → OpenCode section, adapted to the repo. Add a ledger row for any owner step still open.

## 4. Verify

| What | How | When |
|---|---|---|
| PR review | Open the setup PR itself. Then check `gh pr checks <n> --watch` and `gh api repos/<o>/<r>/pulls/<n>/reviews`. The author must be `opencode-agent[bot]`, the `commit_id` must be the head SHA, and the summary must include the `Skipped:` list and end with `Verdict: <n> blocker, <n> major`. | Before merge |
| No secret leaks | The job log shows the OIDC token, the Console key and the App installation token only as `***`: each is registered with `::add-mask::` before use. | Before merge |
| `/oc`, audit, triage, dispatch | These run only from the default branch. After merge: comment `/oc what does <file> do?`, open a test issue, and run the audit with `workflow_dispatch`. | After merge |
| Budgets | Read each run's job-summary line (duration, longest silence) and tune per `workflow.md` → Run budgets. | First runs |
| Cost | Console → Go: usage per run. The job summary also logs each attempt's token usage. | First week |

Report honestly what was verified **before** merge and what is still pending **after** merge.

## 5. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `429 FreeUsageLimitError … Free models work in OpenCode` | A free model was set | Use an `opencode-go/…` model; the watchdog stops the run |
| `OpenCode App token exchange failed (HTTP 404): …` | The App is not installed on the repo | Step 1 |
| `Model access is disabled` | The model is not enabled for the workspace or plan | Pick a model enabled on the Console → Go page |
| The Console sign-in returns no token | The service account's "Runs from" does not match the event, or the variable holds the other account's ID | Step 2: the PR account for `pull_request`, the Automation account for everything on `main` |
| The check is red with a `config:` cause in the summary | An empty client-id variable, or a missing `id-token: write` | Step 2, and the workflow's `permissions` |
| An `OpenCode unavailable: …` comment instead of a review | An infrastructure failure (429, sign-in, stall, hard cap, malformed review) | See `workflow.md` → When OpenCode is unavailable; record the gate as `not-run` |
| `/oc` in a PR's conversation does nothing before merge | `issue_comment` runs from the default branch only; `/oc` on an inline review comment is a PR event and does run | Expected: test the conversation path after merge |

## 6. Pause and revoke

- To pause everything, disable the workflows: `gh workflow disable <name>`.
- To revoke model access, disable or delete the service accounts in the Console. The OIDC exchange then fails and the jobs stop early.
- To revoke posting, uninstall the App or remove the repo from its selection.
