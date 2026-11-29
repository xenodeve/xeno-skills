# The OpenCode layer — a second-model reviewer and a merge gate, in one pass

Optional. Ask the developer once, as one choice of the tier question, never per step: *"Install
the OpenCode reviewer? Every PR gets a review from a second model (OpenCode Go), and merges wait
for it."* It needs an **OpenCode Go** subscription on the developer's OpenCode Console workspace
(free models are refused from CI with `429 FreeUsageLimitError`) and admin rights on the GitHub
repo. The design is `Slow-Inc/OrionFX`'s (PRs #144, #148, #150, #163), carried by xeno-skills
#440 and #441.

## What it installs

| Where | What |
|---|---|
| `.github/actions/opencode-run/` | Pinned CLI install, OIDC sign-in to the Console (no repo secret), a deny-by-default tool policy (`read`, `glob`, `grep`, `list`, `skill`), a liveness watchdog |
| `.github/opencode/` | `post.py` (posts ONE `COMMENT` review at the head SHA ending `Verdict: <n> blocker, <n> major`; triage), the App-token scripts, `install-skills.sh` |
| `.github/opencode/config.json` | **The only per-repo file**: component labels, the audit label, the paths that trigger `security-review` and `test-quality` |
| `.github/opencode/skills/*.md` | The reviewer skills: `code-review`, `scrutinize`, `simplify`, `security-review`, `test-quality`, `t4-gates`, `architecture-audit`, `karpathy-guidelines`. Stored as `<name>.md` and installed into `.opencode/skills/` at run time **from the base revision**, so a PR cannot rewrite its own reviewer |
| `.github/workflows/opencode-*.yml` | review (every same-repo collaborator PR), ask (`/oc`), audit (weekly), triage (new issues), dispatch |
| `.claude/t4.json` | `requireOpenCodeReview`, `opencodeBotLogin`, `opencodeMaxRounds`, `riskPaths`: the switch for `t4-opencode-gate` (hooks layer), which makes the review a merge gate |

Everything except `config.json` is byte-identical to xeno-skills' own copy (a repo test enforces
it), so a fix upstream reaches every repo by re-running the setup script.

## The one pass

Run the steps in order, in one session. Steps 1 and 2 are outside the repo; the agent does them
in the developer's browser through **claude-in-chrome** when the developer says yes, and the
developer does them by hand otherwise.

### 0. Preconditions the agent checks (no asking)

- The hooks layer is installed: `.claude/t4.json` exists, and `t4-opencode-gate` is installed,
  through the xeno-skills plugin or as the bootstrap copy wired in `.claude/settings.json`
  (`references/hooks-layer.md`). A repo bootstrapped before the gate existed lacks the hook; the
  setup script in step 3 says so and adds the gate keys to `.claude/t4.json` (switch off).
- `gh auth status` passes and `gh repo view --json nameWithOwner,id` resolves the repo. Note
  the repo **ID**: the Console pins each service account to it.

### 1. Install the OpenCode GitHub App on the repo (developer's decision)

Granting a third-party App access to a repo is the developer's decision; ask before doing it, in
the same message as step 2. Open https://github.com/apps/opencode-agent → **Install** /
**Configure** → **Only select repositories** → add this repo. The publisher sets the App's
permissions; the repository selection is the only part an installer can narrow. `gh` cannot
check an installation (it has no App token), so the first review in step 5 is the proof.

### 2. Create two Console service accounts (claude-in-chrome, with the developer's yes)

Creating an access identity needs the developer's explicit yes in chat, for this repo, in this
session; an earlier approval for another repo does not carry over. Never type a password or a
one-time code: if the Console asks the developer to sign in, stop and let them. The client IDs
the Console shows are credential IDs that work only with this repo's OIDC token, not secrets.

With claude-in-chrome (load the browser tools first; `tabs_context_mcp`, then a new tab):

1. Open https://opencode.ai/console → **Settings** → **Service accounts** → **Add**, and choose
   **GitHub Actions**.
2. Create the PR account:

   | Field | Value |
   |---|---|
   | Name | `<repo> PR Review` |
   | Repository | `<owner>/<repo>` (the Console shows the repo ID; it must match step 0) |
   | Runs from | **Pull requests** |
   | Permissions | **Models · Request** only |
   | Allowed IPs | blank (runner IPs vary) |

   **A private repo is not visible to the Console:** it shows *"Private or not found; pinned to
   owner ID …"* and offers **Pin repository ID**. Check the owner ID (`gh api users/<owner> -q
   .id`), click **Pin repository ID** and enter the repo ID from step 0; otherwise the account is
   pinned to the owner only, and any repo of that owner could use it.
3. Create the automation account the same way: Name `<repo> Automation`, Runs from **Branch**
   `main`.
4. Check that the repo ID each account shows equals the one from step 0, then read each
   account's **client ID** (`sk_…`) from the page. Two accounts are needed because PR
   events present the OIDC subject `repo:<owner>/<repo>:pull_request`, while `schedule`,
   `issue_comment`, `issues` and `workflow_dispatch` present `ref:refs/heads/main`.

Proven on 2026-11-30 on a private scratch repo (`xenodeve/opencode-setup-test`): both accounts created this way, then step 3 exited 0. The Console's layout is what it was then; if a label has moved, find it by its meaning
and say so in the report. If the browser tools fail twice, hand the table above to the developer.

### 3. Install the files and set the variables (one command)

From the repo root:

```sh
bash <path-to-t4-project-bootstrap>/references/opencode/setup-opencode.sh \
  --pr-client-id <PR client ID> --automation-client-id <Automation client ID>
```

It copies the bundle, writes `.github/opencode/config.json` once (component labels taken from
`docs/agents/triage-labels.md`), adds the gate keys to `.claude/t4.json` when they are missing
(switch off, existing keys untouched), checks that `t4-opencode-gate` is installed, sets the repo
variables `OPENCODE_PR_CLIENT_ID` and
`OPENCODE_AUTOMATION_CLIENT_ID` (variables, not secrets: secret scanning misreads the `sk_`
prefix as a payment key), and lists what it cannot see. Exit 0 means every checkable precondition
holds. `--check` reports without changing anything; a file that differs from the bundle is
reported, never overwritten without `--force`. Then read `config.json`: add the repo's own
security paths (auth, payments, secrets code) to the `security-review` pattern.

### 4. Add the policy to the repo's docs

Copy the **OpenCode** and **Review gates** sections of xeno-skills' `docs/agents/workflow.md`
into the repo's `docs/agents/workflow.md`, in both language blocks, with the repo's names. Point
the "Before merge / ship" row at Review gates. Add the repo's money, auth and secrets code to
`riskPaths` in `.claude/t4.json` (the script wrote the defaults).

### 5. Prove it on the setup PR, then switch the gate on

1. Commit on a branch, open the PR (it needs its issue), and wait: `gh pr checks <n> --watch`.
   This PR is the bootstrap run: `main` has no tooling yet, so the PR's own copy reviews it.
2. The proof is a review by `opencode-agent[bot]` with `commit_id` = the head SHA, a `Skipped:`
   line, and a last line `Verdict: <n> blocker, <n> major`
   (`gh api repos/<owner>/<repo>/pulls/<n>/reviews`). Anything else is not a working setup;
   `docs/agents/opencode-setup.md` in xeno-skills has the troubleshooting table.
3. Handle the findings with the review → fix loop (Review gates), merge, then set
   `"requireOpenCodeReview": true` in a follow-up PR. From then on `t4-opencode-gate` refuses a
   merge until the review at the head passes.
4. After the merge: comment `/oc <question>` on an issue, and run the audit with
   `gh workflow run opencode-audit.yml`, since those run only from `main`.

Report what was verified before the merge and what is pending after it, in those words.

## When Actions cannot run

A locked billing account or disabled Actions means no review can ever post: the jobs fail at
start. Do not switch the gate on; with the gate on, use the fallback (Review gates → Markers) and
say why on the PR.
