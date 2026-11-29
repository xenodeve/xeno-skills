#!/usr/bin/env bash
# The OpenCode merge gate is a T4 rule (#441), ported from Slow-Inc/OrionFX #149 / PR #150.
#
# hooks/t4-opencode-gate enforces it (tests/hooks/test-opencode-gate.sh). This suite guards
# the WRITTEN side: every place an agent learns the before-merge procedure must state the
# loop the hook enforces, or the agent meets the hook as a surprise deny instead of a step
# it planned. A documentation-integrity suite: it detects a deleted or softened rule, not
# an agent ignoring it -- the hook covers that.
set -uo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WF="$REPO_ROOT/skills/t4/t4-dev-workflow/SKILL.md"
DOC="$REPO_ROOT/docs/agents/workflow.md"
LAYER="$REPO_ROOT/skills/t4/t4-project-bootstrap/references/hooks-layer.md"
TPL="$REPO_ROOT/skills/t4/t4-project-bootstrap/references/hooks/t4.json"
CLAUDE="$REPO_ROOT/CLAUDE.md"

pass=0 fail=0
ok()  { echo "  PASS: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }
has() { case "$(cat "$1")" in *"$2"*) ok "$3";; *) bad "$3 (missing: $2)";; esac; }
hasnt() { case "$(cat "$1")" in *"$2"*) bad "$3 (still says: $2)";; *) ok "$3";; esac; }
count() { local n; n="$(grep -cF -- "$2" "$1")"; [ "$n" -ge "$3" ] && ok "$4" || bad "$4 (found $n of $3: $2)"; }

echo "t4-dev-workflow states the gate and the loop:"
has "$WF" "t4-opencode-gate" "names the hook"
has "$WF" "requireOpenCodeReview" "names the switch"
has "$WF" "Verdict: 0 blocker, 0 major" "states the passing verdict"
has "$WF" "--match-head-commit" "states the only merge form"
has "$WF" "t4:independent-review" "names the risk-path record"
has "$WF" "t4:opencode-fallback" "names the fallback record"
has "$WF" "opencodeMaxRounds" "states the round cap"
has "$WF" "third time" "states the repeat rule"
has "$WF" "is the \`code-review\` + \`scrutinize\` gate" "says the review takes the place of the self-review"

echo ""
echo "docs/agents/workflow.md carries the policy in both languages:"
count "$DOC" "## Review gates — OpenCode merge gate (#441)" 2 "the section exists in EN and TH"
count "$DOC" "--match-head-commit <head sha>" 2 "the merge form is in both"
count "$DOC" "opencodeMaxRounds" 2 "the cap is in both"

echo ""
echo "the wording the gate REPLACED is gone (slice 1 called the review advisory):"
hasnt "$DOC" "## OpenCode (advisory, read-only)" "EN no longer titles OpenCode advisory"
hasnt "$DOC" "the review is **advisory evidence**" "EN no longer says the review is only advisory evidence"
hasnt "$DOC" "## OpenCode (เป็นคำแนะนำ อ่านอย่างเดียว)" "TH no longer titles OpenCode advisory"
hasnt "$DOC" "เป็น **หลักฐานประกอบการตัดสินใจ**" "TH no longer says the review is only advisory evidence"

echo ""
echo "CLAUDE.md routes before-merge to the gate in both languages:"
count "$CLAUDE" "requireOpenCodeReview" 2 "EN and TH name the switch"

echo ""
echo "the bootstrap ships it:"
has "$LAYER" "t4-opencode-gate" "hooks-layer.md documents the hook"
has "$TPL" "\"requireOpenCodeReview\": false" "the template t4.json carries the switch, off"
has "$TPL" "\"opencodeBotLogin\": \"opencode-agent[bot]\"" "and the bot login"
has "$TPL" "\"riskPaths\"" "and the risk paths"

echo ""
echo "opencode-gate-rule: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
