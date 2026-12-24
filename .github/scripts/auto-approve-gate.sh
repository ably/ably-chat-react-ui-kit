#!/usr/bin/env bash
# Decide whether a PR may be assessed for auto-approval and, if so, write its
# diff to <out-dir>/diff.txt. Sets the `eligible` step output.
#
# Usage: auto-approve-gate.sh <pr-number> <out-dir>
# Requires: GH_TOKEN, GITHUB_REPOSITORY and GITHUB_OUTPUT in the environment.

set -euo pipefail

pr_number=$1
out_dir=$2
max_lines=8000

needs_human() {
  echo "::notice::Human review required: $1"
  echo "eligible=false" >> "$GITHUB_OUTPUT"
  exit 0
}

# previous_filename catches files moved out of a protected path.
files=$(gh api --paginate "repos/$GITHUB_REPOSITORY/pulls/$pr_number/files?per_page=100" \
  --jq '.[] | .filename, (.previous_filename // empty)')
[ -n "$files" ] || needs_human "no changed files listed"

protected='^(src/|\.github/|\.claude/|(.*/)?(CLAUDE|AGENTS)\.md$)'
if matches=$(grep -E "$protected" <<<"$files"); then
  needs_human "touches protected path ${matches%%$'\n'*}"
fi

mkdir -p "$out_dir"
# GitHub refuses to serve very large diffs.
gh pr diff "$pr_number" --repo "$GITHUB_REPOSITORY" > "$out_dir/diff.txt" \
  || needs_human "diff could not be fetched"

# A truncated diff could hide the risky part, so never assess one.
lines=$(wc -l < "$out_dir/diff.txt")
[ "$lines" -le "$max_lines" ] || needs_human "diff is over $max_lines lines"

echo "eligible=true" >> "$GITHUB_OUTPUT"
