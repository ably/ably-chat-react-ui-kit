#!/usr/bin/env bash
# Post the auto-approve verdict as a PR review. The review type is chosen here,
# not by the model, and anything unexpected falls back to not approving.
#
# Usage: auto-approve-post-verdict.sh <pr-number> <assessed-sha>
# Requires: GH_TOKEN, GITHUB_REPOSITORY, DRY_RUN and STRUCTURED_OUTPUT in the
# environment.

set -euo pipefail

pr_number=$1
assessed_sha=$2

verdict=$(jq -er .verdict <<<"${STRUCTURED_OUTPUT:-null}") || {
  echo "::error::Claude returned no verdict" >&2
  exit 1
}
rationale=$(jq -er .rationale <<<"$STRUCTURED_OUTPUT")

head_sha=$(gh api "repos/$GITHUB_REPOSITORY/pulls/$pr_number" --jq .head.sha)
if [ "$head_sha" != "$assessed_sha" ]; then
  echo "::notice::PR head moved during assessment, not posting a verdict"
  exit 0
fi

event=COMMENT
case "$verdict" in
  low-risk)
    if [ "${DRY_RUN:-}" = false ]; then
      event=APPROVE
      verdict_line='**Verdict: low-risk**, approving.'
    else
      verdict_line='**Verdict: low-risk**, would approve (dry run).'
    fi
    ;;
  needs-human)
    verdict_line='**Verdict: human review needed.**'
    ;;
  *)
    echo "::error::Unknown verdict '$verdict'" >&2
    exit 1
    ;;
esac

gh api --method POST "repos/$GITHUB_REPOSITORY/pulls/$pr_number/reviews" \
  -f commit_id="$assessed_sha" \
  -f event="$event" \
  -f body="$(printf '%s\n\n%s\n' "$rationale" "$verdict_line")" --silent
echo "Posted $event review for verdict $verdict"
