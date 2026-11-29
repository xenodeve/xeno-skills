#!/usr/bin/env bash
# Install the OpenCode reviewer skills into the checkout, from a trusted tree.
#
#   install-skills.sh SRC_DIR      (run with the workspace as the current directory)
#
# The skills are stored as SRC_DIR/<name>.md, not as <name>/SKILL.md, because
# this repo ships a skill library: the `npx skills` installer scans the whole
# tree, and a SKILL.md anywhere would be installed into every user's agent.
# OpenCode reads project skills from .opencode/skills/<name>/SKILL.md, so they
# are materialised there just before a run.
#
# Whatever .opencode/skills the checkout brought is removed first. The action
# passes the skills next to its own copy (the base revision for PR events), so
# a pull request cannot rewrite the reviewer that reviews it.
set -euo pipefail
src=${1:?usage: install-skills.sh SRC_DIR}
dest=.opencode/skills
shopt -s nullglob
sources=()
for f in "$src"/*.md; do
  [ "$(basename "$f")" = "README.md" ] || sources+=("$f")
done
if [ "${#sources[@]}" -eq 0 ]; then
  echo "::error::no reviewer skills found in $src"
  exit 1
fi
rm -rf "$dest"
for f in "${sources[@]}"; do
  name=$(basename "$f" .md)
  mkdir -p "$dest/$name"
  cp "$f" "$dest/$name/SKILL.md"
done
echo "Installed ${#sources[@]} reviewer skills into $dest from $src."
