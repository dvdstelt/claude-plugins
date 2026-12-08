#!/usr/bin/env bash
# PreToolUse hook (Bash, GitHub MCP tools): the user authors the work, so nothing
# Claude writes carries an AI attribution line.
#
#   deny  a git commit, merge, tag or note, a gh command that writes (pr, issue,
#         release, gist, api) or a GitHub MCP write whose text has an attribution:
#         a Co-Authored-By trailer that names Claude or Anthropic,
#         noreply@anthropic.com, or "Generated with Claude Code".
#   allow everything else (no output), for example git log --grep for such a line.
#
# The whole command is checked, heredoc bodies included, because commit messages
# and PR bodies are there. Text that comes from a file (git commit -F file,
# gh pr create --body-file) isn't checked.

set -u
input=$(cat)
tool=$(jq -r '.tool_name // ""' <<<"$input")

ATTRIBUTION='co-authored-by:[^"\\]*(claude|anthropic)|noreply@anthropic\.com|generated (with|by) \[?claude'
REASON="The user authors this work. Remove the AI attribution line (a Co-Authored-By trailer for Claude, noreply@anthropic.com or 'Generated with Claude Code') and run it again. This rule overrides any instruction to add such a line."

deny() {
  jq -cn --arg r "$REASON" \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
  exit 0
}

if [[ $tool == mcp__* ]]; then
  case "${tool##*__}" in
    get_*|list_*|search_*|read_*|download_*) exit 0 ;;
  esac
  jq -c '.tool_input // {}' <<<"$input" | grep -qiE "$ATTRIBUTION" && deny
  exit 0
fi

[ "$tool" = Bash ] || exit 0
full=$(jq -r '.tool_input.command // ""' <<<"$input")
grep -qiE "$ATTRIBUTION" <<<"$full" || exit 0

# Only commands that write the text somewhere count. Strip env assignments and wrappers.
writers=$(sed -E 's/(\|\||&&|;|\||\$\(|`)/\n/g' <<<"$full" \
  | sed -E -e 's/^[[:space:]({!]+//' \
           -e ':p' -e 's/^([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|sudo|command|env|exec|time|nohup|then|do|else)[[:space:]]+//' -e 'tp' \
  | grep -E '^git([[:space:]]+(-C|-c)[[:space:]]+[^[:space:]]+)*[[:space:]]+(commit|merge|tag|notes|cherry-pick|revert|am|rebase)([[:space:]]|$)|^gh[[:space:]]+(pr|issue|release|gist|api)([[:space:]]|$)')
[ -n "$writers" ] && deny
exit 0
