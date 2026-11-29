#!/usr/bin/env bash
# The bootstrap's OpenCode bundle (#440 slice 2): t4-project-bootstrap ->
# references/opencode/, installed into a new repo by setup-opencode.sh in one pass.
#
# Two things must hold, and both are derived, never listed:
#   1. The shared tooling this repo runs (.github/actions/opencode-run/*, the files in
#      .github/opencode/ except config.json, .github/workflows/opencode-*.yml) is in the
#      bundle byte for byte, and the bundle carries nothing else outside its skills/.
#      What differs per repo lives in config.json, written once from config.template.json.
#   2. setup-opencode.sh installs it, is idempotent, never overwrites an edited file
#      without --force, sets the two repo variables, and reports what it cannot see.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
B="$ROOT/skills/t4/t4-project-bootstrap/references/opencode"
pass=0 fail=0
ok()  { echo "  PASS: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }
same() { cmp -s <(tr -d '\r' < "$1") <(tr -d '\r' < "$2"); }   # a Windows checkout may hold CRLF

echo "the shared tooling is in the bundle, byte for byte:"
shared=$(cd "$ROOT" && { find .github/actions/opencode-run -maxdepth 1 -type f; find .github/opencode -maxdepth 1 -type f ! -name config.json; ls .github/workflows/opencode-*.yml; } | grep -v __pycache__ | sed 's#^\./##' | sort)
[ -n "$shared" ] && ok "the shared set is not empty ($(printf '%s\n' "$shared" | wc -l | tr -d ' ') files)" || bad "no shared tooling found"
for f in $shared; do
  if [ ! -f "$B/files/$f" ]; then bad "$f is missing from the bundle"
  elif same "$ROOT/$f" "$B/files/$f"; then ok "$f"
  else bad "$f has drifted from the bundle (copy it over)"; fi
done
extra=$(cd "$B/files" && find . -type f ! -path './.github/opencode/skills/*' ! -path '*/__pycache__/*' | sed 's#^\./##' | sort | while read -r f; do printf '%s\n' "$shared" | grep -qx "$f" || echo "$f"; done)
[ -z "$extra" ] && ok "the bundle carries nothing outside the shared set and its skills" || bad "bundle files with no source here: $extra"

echo ""
echo "the bundle ships no SKILL.md (npx skills would install it into every user's agent):"
found=$(find "$B" -name SKILL.md)
[ -z "$found" ] && ok "no SKILL.md under references/opencode" || bad "SKILL.md in the bundle: $found"
same "$ROOT/skills/karpathy-guidelines/SKILL.md" "$B/files/.github/opencode/skills/karpathy-guidelines.md" \
  && ok "the bundled karpathy-guidelines is this repo's copy" || bad "the bundled karpathy-guidelines has drifted"

echo ""
echo "the template config is valid, and every skill it can select is in the bundle:"
PY=""; for c in python3 python; do command -v "$c" >/dev/null 2>&1 && "$c" -c 'import json' >/dev/null 2>&1 && { PY=$c; break; }; done
if [ -z "$PY" ]; then bad "no python"; else
  if out=$(cd "$B/files/.github/opencode" && cp "$B/config.template.json" config.json && "$PY" -I -B -c '
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("p", "post.py"); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
run, skipped = m.select_skills(["x"])
names = set(run) | {s.split(" — ")[0] for s in skipped} | {"architecture-audit", "karpathy-guidelines"}
print(" ".join(sorted(names)))' 2>&1); then
    ok "post.py loads config.template.json"
    have=$(cd "$B/files/.github/opencode/skills" && ls *.md | grep -v '^README.md$' | sed 's/\.md$//' | sort | tr '\n' ' ' | sed 's/ $//')
    [ "$out" = "$have" ] && ok "selectable skills = bundled skills ($have)" || bad "selectable [$out] vs bundled [$have]"
  else bad "post.py refused the template: $out"; fi
  rm -f "$B/files/.github/opencode/config.json"
fi

echo ""
echo "setup-opencode.sh, in a fresh repo with a fake gh:"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/repo/.claude" "$T/repo/docs/agents"
cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
case "$1 $2" in
  "repo view") echo "acme/widget" ;;
  "api repos/acme/widget") echo 4242 ;;
  "variable set") echo "$3" >> "$GH_VARS" ;;
  "variable list") cat "$GH_VARS" 2>/dev/null ;;
  *) echo "fake gh: $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$T/bin/gh"
export GH_LOG="$T/gh.log" GH_VARS="$T/vars"
( cd "$T/repo" && git init -q && echo '{"t4": true}' > .claude/t4.json \
  && printf '%s\n' '- **Component** — one per issue: `api`, `web`, `ci` (which part owns it).' > docs/agents/triage-labels.md )
run() { ( cd "$T/repo" && PATH="$T/bin:$PATH" bash "$B/setup-opencode.sh" "$@" ) > "$T/out" 2>&1; echo $?; }

rc=$(run --check)
[ "$rc" = 1 ] && grep -q "is not installed" "$T/out" && ok "--check on an empty repo reports, exit 1" || bad "--check: rc=$rc"
[ ! -e "$T/repo/.github" ] && ok "--check changes nothing" || bad "--check wrote files"

rc=$(run)
[ "$rc" = 1 ] && grep -q "OPENCODE_PR_CLIENT_ID is not set" "$T/out" && ok "without client IDs: installed, variables reported missing" || bad "no IDs: rc=$rc"
# A repo bootstrapped before #441 has a t4.json without the gate keys: setup adds them
# (switch off), keeping every key the repo already has.
grep -q '"requireOpenCodeReview": false' "$T/repo/.claude/t4.json" && grep -q '"opencodeBotLogin": "opencode-agent\[bot\]"' "$T/repo/.claude/t4.json"   && grep -q '"riskPaths"' "$T/repo/.claude/t4.json" && grep -q '"t4": true' "$T/repo/.claude/t4.json"   && ok "the gate keys are added to .claude/t4.json, switch off, existing keys kept" || bad "t4.json: $(cat "$T/repo/.claude/t4.json")"
grep -q "t4-opencode-gate hook is not installed" "$T/out" && ok "a repo without the gate hook is told so" || bad "missing hook not reported"
for f in $shared; do same "$B/files/$f" "$T/repo/$f" || { bad "not installed: $f"; break; }; done && ok "every shared file installed"
[ -f "$T/repo/.opencode/skills/code-review/SKILL.md" ] && bad "skills materialised at setup (they belong to the run)" || ok "skills stay as .github/opencode/skills/<name>.md"
grep -q '"api"' "$T/repo/.github/opencode/config.json" && grep -q '"auditLabel": "ci"' "$T/repo/.github/opencode/config.json" \
  && ok "components taken from triage-labels.md" || bad "config components: $(cat "$T/repo/.github/opencode/config.json")"

rc=$(run --pr-client-id sk_pr --automation-client-id sk_auto)
[ "$rc" = 1 ] && grep -q "t4-opencode-gate hook is not installed" "$T/out" && ok "variables set, but no gate hook: still exit 1" || bad "no hook: rc=$rc"
# Either delivery path counts: the plugin (enabledPlugins) or the bootstrap copy + wiring.
mkdir -p "$T/repo/.claude/hooks" && : > "$T/repo/.claude/hooks/t4-opencode-gate"
printf '%s' '{"hooks": {"PreToolUse": [{"hooks": [{"command": "run-hook.cmd t4-opencode-gate"}]}]}}' > "$T/repo/.claude/settings.json"
rc=$(run --pr-client-id sk_pr --automation-client-id sk_auto)
[ "$rc" = 0 ] && ok "with both client IDs: exit 0" || { bad "with IDs: rc=$rc"; sed 's/^/    /' "$T/out"; }
grep -q "^variable set OPENCODE_PR_CLIENT_ID --repo acme/widget --body sk_pr$" "$GH_LOG" && ok "sets OPENCODE_PR_CLIENT_ID on the resolved repo" || bad "PR variable not set"
grep -q "^variable set OPENCODE_AUTOMATION_CLIENT_ID --repo acme/widget --body sk_auto$" "$GH_LOG" && ok "sets OPENCODE_AUTOMATION_CLIENT_ID" || bad "automation variable not set"
grep -q "repo id 4242" "$T/out" && grep -q "apps/opencode-agent" "$T/out" && ok "names what it cannot see (the App, the Console accounts)" || bad "no manual-step report"

echo '# local edit' >> "$T/repo/.github/opencode/post.py"
echo '{"edited": true}' > "$T/repo/.github/opencode/config.json"
rc=$(run)
[ "$rc" = 1 ] && grep -q "post.py differs from the bundle" "$T/out" && ok "an edited file is reported, not overwritten" || bad "edited file: rc=$rc"
grep -q "local edit" "$T/repo/.github/opencode/post.py" && ok "the edit survives" || bad "the edit was overwritten"
grep -q edited "$T/repo/.github/opencode/config.json" && ok "an existing config.json is never rewritten" || bad "config.json was rewritten"
rc=$(run --force)
same "$B/files/.github/opencode/post.py" "$T/repo/.github/opencode/post.py" && ok "--force takes the bundle's copy" || bad "--force: rc=$rc"

rc=$( ( cd "$T/repo" && PATH="$T/bin:$PATH" timeout 20 bash "$B/setup-opencode.sh" --check --pr-client-id ) > "$T/out" 2>&1; echo $? )
[ "$rc" = 2 ] && grep -q "needs a value" "$T/out" && ok "a flag with no value is a usage error, not a hang" || bad "flag without value: rc=$rc"

mkdir -p "$T/repo2/.claude" "$T/repo2/docs/agents"
( cd "$T/repo2" && git init -q && echo '{"t4": true}' > .claude/t4.json && echo '# no component line' > docs/agents/triage-labels.md )
rc=$( ( cd "$T/repo2" && PATH="$T/bin:$PATH" bash "$B/setup-opencode.sh" ) > "$T/out" 2>&1; echo $? )
[ "$rc" = 1 ] && grep -q "component labels could not be read" "$T/out" && ok "unreadable component labels are reported, not left as template defaults" || bad "component labels: rc=$rc"

rm "$T/repo/.claude/t4.json"; rc=$(run)
[ "$rc" = 1 ] && grep -q "t4.json is missing" "$T/out" && ok "a repo without the T4 hooks is told to run that step first" || bad "no t4.json: rc=$rc"

echo ""
echo "the one-pass procedure is written where the bootstrap reads it:"
LAYER="$ROOT/skills/t4/t4-project-bootstrap/references/opencode-layer.md"
SK="$ROOT/skills/t4/t4-project-bootstrap/SKILL.md"
has() { case "$(cat "$1")" in *"$2"*) ok "$3";; *) bad "$3 (missing: $2)";; esac; }
has "$SK" "references/opencode-layer.md" "the bootstrap procedure routes to the layer"
has "$SK" "setup-opencode.sh" "and names the one command"
has "$SK" "claude-in-chrome" "and says the Console steps run in the browser"
has "$LAYER" "claude-in-chrome" "the layer drives the Console through claude-in-chrome"
has "$LAYER" "explicit yes in chat" "creating the service accounts needs the developer's yes"
has "$LAYER" "Never type a password" "and the agent never types a password"
has "$LAYER" "Runs from | **Pull requests**" "the PR account runs from pull requests"
has "$LAYER" "Runs from **Branch**" "the automation account runs from main"
has "$LAYER" "Models · Request" "with the one permission"
has "$LAYER" "commit_id\` = the head SHA" "the proof is the review at the head SHA"
has "$LAYER" "\"requireOpenCodeReview\": true" "then the gate is switched on"

echo ""
echo "opencode-bundle: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
