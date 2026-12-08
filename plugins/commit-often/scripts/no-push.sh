#!/usr/bin/env bash
# PreToolUse hook (Bash, GitHub MCP tools): Claude never pushes; the user does.
#
#   deny  git push in any form (git -C <dir> push, a push after && or ;, and so on)
#   deny  gh pr create without --head, because gh can then push the branch or fork
#         the repository
#   deny  GitHub MCP tools that commit straight to GitHub (push_files,
#         create_or_update_file, delete_file)
#   allow gh pr create --head <branch>: with --head, gh never pushes or forks
#   allow everything else (no output), for example git fetch
#
# Text in heredoc bodies (commit messages, PR bodies) is not taken for a command.

set -u
input=$(cat)
tool=$(jq -r '.tool_name // ""' <<<"$input")

NO_PUSH="Claude never pushes. Commits stay local and the user pushes them (see the git-commit skill)."

deny() { # $1 = reason
  jq -cn --arg r "$1" \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
  exit 0
}

# ---- GitHub MCP servers (matched in hooks.json with mcp__.*[Gg]it[Hh]ub.*)
if [[ $tool == mcp__* ]]; then
  case "${tool##*__}" in
    *push*|create_or_update_file|delete_file) deny "$NO_PUSH" ;;
  esac
  exit 0
fi

[ "$tool" = Bash ] || exit 0
full=$(jq -r '.tool_input.command // ""' <<<"$input")

# Join backslash continuations, then drop heredoc bodies.
read -r -d '' STRIP_HEREDOCS <<'AWK'
skip { line = $0; sub(/^\t+/, "", line); if (line == delim) skip = 0; next }
{ print }
match($0, /(^|[^<])<<-?[ \t]*['"]?[A-Za-z_][A-Za-z0-9_]*['"]?/) {
  d = substr($0, RSTART, RLENGTH)
  sub(/^[^<]?<<-?[ \t]*['"]?/, "", d); sub(/['"]$/, "", d)
  delim = d; skip = 1
}
AWK
code=$(sed -e ':a' -e '/\\$/{N;s/\\\n/ /;ba' -e '}' <<<"$full" | awk "$STRIP_HEREDOCS")

# Split into simple commands and strip leading env assignments and wrappers.
segments=$(sed -E 's/(\|\||&&|;|\||\$\(|`)/\n/g' <<<"$code" \
  | sed -E -e 's/^[[:space:]({!]+//' \
           -e ':p' -e 's/^([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|sudo|command|env|exec|time|nohup|xargs|then|do|else)[[:space:]]+//' -e 'tp')

while IFS= read -r seg; do
  # git push, including git -C <dir> push and git -c x=y push
  if grep -qE '^git([[:space:]]+(-C|-c|--git-dir|--work-tree|--namespace)[[:space:]]+[^[:space:]]+|[[:space:]]+-[^[:space:]]+)*[[:space:]]+push([[:space:]]|$)' <<<"$seg"; then
    deny "$NO_PUSH"
  fi

  if [[ $seg =~ ^gh[[:space:]]+(.*)$ ]]; then
    rest=${BASH_REMATCH[1]}
    if grep -qE '^pr[[:space:]]+create([[:space:]]|$)' <<<"$rest"; then
      # Look for --head only outside quotes, so a title or body that mentions
      # it does not count.
      flags=$(sed -E "s/'[^']*'//g; s/\"[^\"]*\"//g" <<<"$rest")
      if ! grep -qE '(^|[[:space:]])(-H|--head)([[:space:]=]|$)|(^|[[:space:]])-H[^[:space:]]' <<<"$flags"; then
        deny "gh pr create without --head can push the branch or fork the repository. $NO_PUSH When the user has pushed, run gh pr create --head <branch>."
      fi
    fi
  fi
done <<<"$segments"

exit 0
