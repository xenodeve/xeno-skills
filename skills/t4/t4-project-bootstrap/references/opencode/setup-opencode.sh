#!/usr/bin/env bash
# Install the OpenCode reviewer into the repo in the current directory, in one pass.
#
#   bash <bootstrap>/references/opencode/setup-opencode.sh [--pr-client-id ID]
#        [--automation-client-id ID] [--force] [--check]
#
# Run it from the target repo's root. It copies the bundle next to this script into the
# repo, writes .github/opencode/config.json once (never over an edited one), sets the two
# repo variables when their client IDs are given, and then checks every precondition it
# can see. It never commits, pushes or opens a PR: the agent does that, so the first PR
# is the proof that the setup works (t4-project-bootstrap -> references/opencode-layer.md).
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
    --pr-client-id) pr_id="${2:-}"; shift 2 ;;
    --automation-client-id) auto_id="${2:-}"; shift 2 ;;
    --force) force=1; shift ;;
    --check) check=1; shift ;;
    -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
    *) echo "setup-opencode: unknown argument $1" >&2; exit 2 ;;
  esac
done

missing=0
# The first python that really runs (on Windows `python3` can be the Store stub).
PY=""
for cand in python3 python; do
  command -v "$cand" >/dev/null 2>&1 && "$cand" -c 'import json' >/dev/null 2>&1 && { PY="$cand"; break; }
done
need() { echo "  MISSING: $1"; echo "           fix: $2"; missing=$((missing + 1)); }
okay() { echo "  ok: $1"; }

echo "== preflight"
root="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "setup-opencode: not inside a git repo" >&2; exit 2; }
cd "$root" || exit 2
command -v gh >/dev/null 2>&1 || { echo "setup-opencode: gh (GitHub CLI) is not on PATH" >&2; exit 2; }
repo="$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null)" \
  || { echo "setup-opencode: gh cannot resolve this repo (gh auth status, git remote -v)" >&2; exit 2; }
repo_id="$(gh api "repos/$repo" -q .id 2>/dev/null)"
okay "repo $repo (id $repo_id)"
[ -f .claude/t4.json ] && okay ".claude/t4.json present (T4 repo)" \
  || need ".claude/t4.json is missing, so the merge gate has nothing to read" "run the t4-project-bootstrap hooks step first"

echo "== files"
# The bundle mirrors the repo layout: every file under $HERE/files/ lands at the same path.
while IFS= read -r -d '' src; do
  rel="${src#"$HERE/files/"}"
  if [ ! -e "$rel" ]; then
    if [ "$check" = 1 ]; then need "$rel is not installed" "run without --check"; continue; fi
    mkdir -p "$(dirname "$rel")" && cp "$src" "$rel" && okay "installed $rel"
  elif cmp -s "$src" "$rel"; then
    okay "$rel is current"
  elif [ "$force" = 1 ] && [ "$check" = 0 ]; then
    cp "$src" "$rel" && okay "replaced $rel (--force)"
  else
    need "$rel differs from the bundle" "keep a deliberate edit, or rerun with --force to take the bundle's copy"
  fi
done < <(find "$HERE/files" -type f -print0 | sort -z)

# Per-repo settings: written once from the template, then the repo's own file.
if [ ! -f .github/opencode/config.json ]; then
  if [ "$check" = 1 ]; then need ".github/opencode/config.json is missing" "run without --check"
  else
    cp "$HERE/config.template.json" .github/opencode/config.json && okay "wrote .github/opencode/config.json"
    # Triage may only apply the component labels the repo documents: take them from the
    # "- **Component** — ...: `a`, `b`" line of docs/agents/triage-labels.md when it exists.
    if [ -f docs/agents/triage-labels.md ]; then
      [ -n "$PY" ] && "$PY" - docs/agents/triage-labels.md .github/opencode/config.json <<'PY' && okay "components taken from docs/agents/triage-labels.md"
import json, re, sys
doc, cfg_path = sys.argv[1], sys.argv[2]
line = next((l for l in open(doc, encoding="utf-8") if l.startswith("- **Component**")), None)
if line is None:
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
    fi
    echo "  note: review .github/opencode/config.json: component labels, audit label, and the paths that trigger security-review and test-quality"
  fi
else
  okay ".github/opencode/config.json exists (kept as is)"
fi

echo "== repo variables (Console service-account client IDs; IDs, not secrets)"
setvar() {  # $1 = name, $2 = value
  if [ -n "$2" ] && [ "$check" = 0 ]; then
    gh variable set "$1" --repo "$repo" --body "$2" >/dev/null && okay "set $1"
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
echo "  - the two Console service accounts pinned to repo id $repo_id (opencode-layer.md step 2)"
echo "  - the first review: open the setup PR, then gh pr checks <n> --watch"

echo
if [ "$missing" -gt 0 ]; then echo "setup-opencode: $missing item(s) missing"; exit 1; fi
echo "setup-opencode: installed; open the setup PR to prove it"
