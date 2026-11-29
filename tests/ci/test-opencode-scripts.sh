#!/usr/bin/env bash
# Runs the pytest suite for the OpenCode CI helpers (.github/opencode/post.py,
# .github/actions/opencode-run/*) inside the bash contract suite, so `verify`
# and CI job `tests` cover them. pytest is required: a missing runner is a
# failure, never a skip, or the helpers would ship untested and look green.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# The first interpreter that has pytest wins (on Windows `python3` is often the
# Store stub while `python` is the real one).
PY=""
for cand in python3 python; do
  if command -v "$cand" >/dev/null 2>&1 && "$cand" -m pytest --version >/dev/null 2>&1; then
    PY="$cand"; break
  fi
done
if [ -z "$PY" ]; then
  echo "  FAIL: no python with pytest on PATH (pip install pytest)"
  exit 1
fi
cd "$HERE" && "$PY" -m pytest -q -p no:cacheprovider test_opencode_scripts.py
