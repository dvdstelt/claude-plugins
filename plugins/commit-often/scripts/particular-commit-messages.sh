#!/usr/bin/env bash
# PreToolUse hook (Bash): commit messages in Particular repositories start without an emoji.
#
# A repository counts when any of its remotes points to github.com/Particular/... or
# github.com/ParticularLabs/... (any letter case, HTTPS or SSH), so a fork with such an
# upstream remote counts too.
#
#   deny  git commit there when the subject starts with an emoji or a gitmoji shortcode
#         such as :bug:. The subject is the first -m / --message value, or the first line
#         of a heredoc that starts on the git commit line (-F - <<EOF, -m "$(cat <<EOF").
#   allow everything else (no output)
#
# A message from a file (git commit -F file) or a reused message (--amend --no-edit)
# isn't checked.

set -u
input=$(cat)
[ "$(jq -r '.tool_name // ""' <<<"$input")" = Bash ] || exit 0
full=$(jq -r '.tool_input.command // ""' <<<"$input")
grep -qE '(^|[^[:alnum:]_-])git[[:space:]].*commit' <<<"$full" || exit 0
dir=$(jq -r '.cwd // ""' <<<"$input")
[ -n "$dir" ] || dir=$PWD

REASON="This repository belongs to the Particular or ParticularLabs organization on GitHub. Commit messages there start without an emoji or gitmoji shortcode: write 'Fix null reference when the queue is empty', not '🐛 Fix null reference when the queue is empty' (see the git-commit skill)."

resolve() { # $1 = path, $2 = base directory
  local p=${1//[\"\']/}
  case "$p" in
    "~") p=$HOME ;;
    "~/"*) p="$HOME/${p#\~/}" ;;
    /*) ;;
    *) p="$2/$p" ;;
  esac
  printf '%s' "$p"
}

# Join backslash continuations and drop heredoc bodies, then split into simple commands.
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
segments=$(sed -E 's/(\|\||&&|;|\||\$\(|`)/\n/g' <<<"$code" \
  | sed -E -e 's/^[[:space:]({!]+//' \
           -e ':p' -e 's/^([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|sudo|command|env|exec|time|nohup|then|do|else)[[:space:]]+//' -e 'tp')

subjects=()
particular=""
while IFS= read -r seg; do
  # Follow cd so "cd repo && git commit" checks the right repository.
  if [[ $seg =~ ^(cd|pushd)[[:space:]]+([^[:space:]]+) ]]; then
    dir=$(resolve "${BASH_REMATCH[2]}" "$dir")
    continue
  fi
  [[ $seg =~ ^git[[:space:]] ]] || continue

  # git [global options] <subcommand> [args]
  read -ra words <<<"${seg#git}"
  repo=$dir sub="" i=0
  while [ $i -lt ${#words[@]} ]; do
    case "${words[$i]}" in
      -C) i=$((i + 1)); repo=$(resolve "${words[$i]:-.}" "$repo") ;;
      -c|--git-dir|--work-tree|--namespace) i=$((i + 1)) ;;
      -*) ;;
      *) sub=${words[$i]}; break ;;
    esac
    i=$((i + 1))
  done
  [ "$sub" = commit ] || continue
  [ -d "$repo" ] || continue
  git -C "$repo" remote -v 2>/dev/null | grep -qiE 'github\.com[:/]+(particular|particularlabs)/' || continue
  particular=1

  # The first -m / -am / --message value is the subject.
  args=" ${seg#*commit}"
  if [[ $args =~ [[:space:]](-[a-zA-Z]*m|--message)(=|[[:space:]]+)(.*) ]]; then
    subjects+=("${BASH_REMATCH[3]}")
  fi
done <<<"$segments"

[ -n "$particular" ] || exit 0

# The first line of a heredoc that starts on a git commit line is the subject too.
while IFS= read -r line; do
  subjects+=("$line")
done < <(awk '
  take { print; take = 0; next }
  /commit/ && /(^|[^<])<<-?[ \t]*['"'"'"]?[A-Za-z_][A-Za-z0-9_]*['"'"'"]?/ { take = 1 }' <<<"$full")

for s in "${subjects[@]}"; do
  if jq -en --arg s "$s" '$s | test("^[\\s\"'"'"'$]*(\\p{Extended_Pictographic}|:[a-z0-9_+-]+:)")' >/dev/null; then
    jq -cn --arg r "$REASON" \
      '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
    exit 0
  fi
done
exit 0
