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
# Every project skill directory OpenCode reads (.opencode/ as a whole, .claude/skills,
# .agents/skills; docs/research/2026-08-11-opencode-compatibility-survey.md) and the
# project config files (opencode.json, opencode.jsonc) are removed first. The action passes the skills next to its own copy (the base
# revision for PR events), so a pull request cannot rewrite the reviewer that
# reviews it through any of them.
set -euo pipefail
src=${1:?usage: install-skills.sh SRC_DIR}
dest=.opencode/skills
shopt -s nullglob
sources=()
for f in "$src"/*.md; do
  [ "${f##*/}" = "README.md" ] || sources+=("$f")
done
if [ "${#sources[@]}" -eq 0 ]; then
  echo "::error::no reviewer skills found in $src"
  exit 1
fi
# All of .opencode/ goes, not only skills/: opencode-ai 1.19.6 also globs the singular
# .opencode/skill/, and loads plugins, agents and commands from there. The project config
# files go too: their `skills.paths` / `skills.urls` are scanned last, so a skill with a
# duplicate name there would win (independent review of #442).
rm -rf .opencode .claude/skills .agents/skills opencode.json opencode.jsonc
for f in "${sources[@]}"; do
  name=${f##*/}
  name=${name%.md}
  mkdir -p "$dest/$name"
  cp "$f" "$dest/$name/SKILL.md"
done
echo "Installed ${#sources[@]} reviewer skills into $dest from $src."
