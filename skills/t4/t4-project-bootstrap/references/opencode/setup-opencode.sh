#!/usr/bin/env bash
# Install the OpenCode reviewer into the repo in the current directory, in one pass.
#
#   bash <bootstrap>/references/opencode/setup-opencode.sh [--pr-client-id ID]
#        [--automation-client-id ID] [--force] [--check]
#
# Run it from the target repo's root. It copies the bundle next to this script into the
# repo, writes .github/opencode/config.json once (never over an edited one), adds the
# merge-gate keys to .claude/t4.json with the switch OFF (keeping every existing key),
# sets the two repo variables when their client IDs are given, and then checks every
# precondition it can see. It never commits, pushes or opens a PR: the agent does that,
# so the first PR is the proof (t4-project-bootstrap -> references/opencode-layer.md).
#
# --check   only report what is missing; change nothing.
# --force   overwrite bundle files that differ from the bundle (default: report them).
#
# Exit 0 = installed and every checkable precondition holds; 1 = something is missing
# (each one is printed with its fix); 2 = usage error.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
pr_id="" auto_id="" force=0 check=0
while [ $# -gt 0 ]; do
  case "$1" in
    --pr-client-id|--automation-client-id)
      [ $# -ge 2 ] && [ -n "$2" ] || { echo "setup-opencode: $1 needs a value" >&2; exit 2; }
      if [ "$1" = --pr-client-id ]; then pr_id="$2"; else auto_id="$2"; fi
      shift 2 ;;
    --force) force=1; shift ;;
    --check) check=1; shift ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) echo "setup-opencode: unknown argument $1" >&2; exit 2 ;;
  esac
done

missing=0
need() { echo "  MISSING: $1"; echo "           fix: $2"; missing=$((missing + 1)); }
okay() { echo "  ok: $1"; }
# The first python that really runs (on Windows `python3` can be the Store stub).
PY=""
for cand in python3 python; do
  command -v "$cand" >/dev/null 2>&1 && "$cand" -c 'import json' >/dev/null 2>&1 && { PY="$cand"; break; }
done

echo "== preflight"
root="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "setup-opencode: not inside a git repo" >&2; exit 2; }
cd "$root" || exit 2
command -v gh >/dev/null 2>&1 || { echo "setup-opencode: gh (GitHub CLI) is not on PATH" >&2; exit 2; }
[ -n "$PY" ] || { echo "setup-opencode: no working python (python3 or python) on PATH" >&2; exit 2; }
repo="$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null)" \
  || { echo "setup-opencode: gh cannot resolve this repo (gh auth status, git remote -v)" >&2; exit 2; }
repo_id="$(gh api "repos/$repo" -q .id 2>/dev/null)"
okay "repo $repo (id $repo_id)"

echo "== files"
# The bundle mirrors the repo layout: every file under $HERE/files/ lands at the same path.
while IFS= read -r -d '' src; do
  rel="${src#"$HERE/files/"}"
  case "$rel" in */__pycache__/*) continue ;; esac
  if [ ! -e "$rel" ]; then
    if [ "$check" = 1 ]; then need "$rel is not installed" "run without --check"; continue; fi
    if mkdir -p "$(dirname "$rel")" && cp "$src" "$rel"; then okay "installed $rel"
    else need "could not write $rel" "check the directory's permissions, then rerun"; fi
  elif cmp -s "$src" "$rel"; then
    okay "$rel is current"
  elif [ "$force" = 1 ] && [ "$check" = 0 ]; then
    if cp "$src" "$rel"; then okay "replaced $rel (--force)"; else need "could not write $rel" "check permissions"; fi
  else
    need "$rel differs from the bundle" "keep a deliberate edit, or rerun with --force to take the bundle's copy"
  fi
done < <(find "$HERE/files" -type f -print0 | sort -z)

# Per-repo settings: written once from the template, then the repo's own file.
if [ -f .github/opencode/config.json ]; then
  okay ".github/opencode/config.json exists (kept as is)"
elif [ "$check" = 1 ]; then
  need ".github/opencode/config.json is missing" "run without --check"
elif ! cp "$HERE/config.template.json" .github/opencode/config.json 2>/dev/null; then
  need "could not write .github/opencode/config.json" "check permissions"
else
  okay "wrote .github/opencode/config.json"
  # Triage may only apply the component labels the repo documents: take them from the
  # "- **Component** -- ...: `a`, `b`" line of docs/agents/triage-labels.md.
  if "$PY" - docs/agents/triage-labels.md .github/opencode/config.json <<'PY'
import json, re, sys
doc, cfg_path = sys.argv[1], sys.argv[2]
try:
    line = next((l for l in open(doc, encoding="utf-8") if l.startswith("- **Component**")), None)
except OSError:
    sys.exit(1)
if line is None or ":" not in line:
    sys.exit(1)
labels = re.findall(r"`([^`]+)`", line.split(":", 1)[1].split("(", 1)[0])
if not labels:
    sys.exit(1)
cfg = json.load(open(cfg_path, encoding="utf-8"))
cfg["components"] = labels
if cfg["auditLabel"] not in labels:
    cfg["auditLabel"] = "ci" if "ci" in labels else labels[0]
open(cfg_path, "w", encoding="utf-8", newline="\n").write(json.dumps(cfg, indent=2) + "\n")
PY
  then okay "component labels taken from docs/agents/triage-labels.md"
  else need "the component labels could not be read from docs/agents/triage-labels.md (its '- **Component**' line)" \
            "set \"components\" and \"auditLabel\" in .github/opencode/config.json to this repo's labels"
  fi
  echo "  note: review .github/opencode/config.json: add this repo's auth, payment and secrets paths to the security-review pattern"
fi

echo "== merge gate (t4-opencode-gate)"
if [ ! -f .claude/t4.json ]; then
  need ".claude/t4.json is missing, so the merge gate has nothing to read" "run the t4-project-bootstrap hooks step first"
else
  # Add the gate keys a repo bootstrapped before #441 lacks; never change a key it has.
  added="$("$PY" - .claude/t4.json "$check" <<'PY'
import json, sys
path, check = sys.argv[1], sys.argv[2] == "1"
cfg = json.load(open(path, encoding="utf-8"))
defaults = {
    "requireOpenCodeReview": False,
    "opencodeBotLogin": "opencode-agent[bot]",
    "opencodeMaxRounds": 5,
    "riskPaths": [".github/workflows/**", ".github/actions/**", ".github/opencode/**", ".opencode/**",
                  ".claude/**", ".githooks/**", "**/.env*"],
}
new = [k for k in defaults if k not in cfg]
if new and not check:
    cfg.update({k: defaults[k] for k in new})
    open(path, "w", encoding="utf-8", newline="\n").write(json.dumps(cfg, indent=2, ensure_ascii=False) + "\n")
print(" ".join(new))
PY
)" || need ".claude/t4.json is not valid JSON" "fix it, then rerun"
  if [ -n "$added" ] && [ "$check" = 1 ]; then need ".claude/t4.json lacks the gate keys: $added" "run without --check"
  elif [ -n "$added" ]; then okay "added to .claude/t4.json: $added (switch off; turn it on after the first review)"
  else okay ".claude/t4.json has the gate keys"; fi
  # Either delivery path: the xeno-skills plugin, or the bootstrap copy wired in settings.json.
  if grep -qs '"xeno-skills@' .claude/settings.json \
     || { [ -f .claude/hooks/t4-opencode-gate ] && grep -qs 't4-opencode-gate' .claude/settings.json; }; then
    okay "the t4-opencode-gate hook is installed"
  else
    need "the t4-opencode-gate hook is not installed" \
         "copy references/hooks/t4-opencode-gate into .claude/hooks/ and merge its entry from references/hooks/settings.json (hooks-layer.md)"
  fi
fi

echo "== repo variables (Console service-account client IDs; IDs, not secrets)"
setvar() {  # $1 = name, $2 = value
  if [ -n "$2" ] && [ "$check" = 0 ]; then
    if gh variable set "$1" --repo "$repo" --body "$2" >/dev/null; then okay "set $1"
    else need "could not set $1" "gh auth status; you need admin on $repo"; fi
  fi
}
setvar OPENCODE_PR_CLIENT_ID "$pr_id"
setvar OPENCODE_AUTOMATION_CLIENT_ID "$auto_id"
vars="$(gh variable list --repo "$repo" --json name -q '.[].name' 2>/dev/null)"
for v in OPENCODE_PR_CLIENT_ID OPENCODE_AUTOMATION_CLIENT_ID; do
  printf '%s\n' "$vars" | grep -qx "$v" && okay "$v is set" \
    || need "$v is not set" "create the Console service account (opencode-layer.md step 2), then rerun with its client ID"
done

echo "== what this script cannot see"
echo "  - the OpenCode GitHub App on $repo: https://github.com/apps/opencode-agent (owner grants it)"
echo "  - the two Console service accounts, pinned to repo id $repo_id (opencode-layer.md step 2)"
echo "  - the first review: open the setup PR, then gh pr checks <n> --watch"

echo
if [ "$missing" -gt 0 ]; then echo "setup-opencode: $missing item(s) missing"; exit 1; fi
echo "setup-opencode: installed; open the setup PR to prove it"
