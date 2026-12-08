#!/usr/bin/env bash
# PreToolUse hook (Bash): commits belong on a feature branch.
#
# When git commit, cherry-pick, am or merge would add commits to the repository's
# default branch (origin/HEAD, or main/master), the user gets a permission prompt.
# The user approves only when they asked for a commit on the default branch;
# otherwise Claude creates a feature branch (see the git-commit skill).
#
# Not gated: the first commit in an empty repository, detached HEAD,
# merge --ff-only / --abort / --quit, and anything that isn't one of the commands above.

set -u
input=$(cat)
[ "$(jq -r '.tool_name // ""' <<<"$input")" = Bash ] || exit 0
full=$(jq -r '.tool_input.command // ""' <<<"$input")
grep -qE '(^|[^[:alnum:]_-])git[[:space:]]' <<<"$full" || exit 0
dir=$(jq -r '.cwd // ""' <<<"$input")
[ -n "$dir" ] || dir=$PWD

ask() {
  jq -cn --arg r "$1" \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"ask",permissionDecisionReason:$r}}'
  exit 0
}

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

# Join backslash continuations and drop heredoc bodies (commit messages can mention git).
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

declare -A switched   # repository top level -> branch switched to earlier in this command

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
  args=" ${words[*]:$((i + 1))} "

  # A branch switch earlier in the same command ("git switch -c fix-x && git commit")
  # decides which branch the commit lands on.
  if [ "$sub" = switch ] || [ "$sub" = checkout ]; then
    top=$(git -C "$repo" rev-parse --show-toplevel 2>/dev/null) || continue
    rest=("${words[@]:$((i + 1))}") target=""
    for ((j = 0; j < ${#rest[@]}; j++)); do
      case "${rest[$j]}" in
        -c|-C|--create|--force-create|-b|-B|--orphan) target=${rest[$((j + 1))]:-}; break ;;
        -d|--detach) target="(detached)"; break ;;
        --) break ;;
        -*) ;;
        *)
          if [ "$sub" = switch ] || git -C "$repo" show-ref --verify --quiet "refs/heads/${rest[$j]}"; then
            target=${rest[$j]}
          fi
          break ;;
      esac
    done
    [ -n "$target" ] && switched[$top]=${target//[\"\']/}
    continue
  fi

  case "$sub" in
    commit|cherry-pick|am) ;;
    merge) [[ $args =~ [[:space:]]--(ff-only|abort|quit)[[:space:]] ]] && continue ;;
    *) continue ;;
  esac
  [[ $args =~ [[:space:]](-h|--help|--dry-run)[[:space:]] ]] && continue

  [ -d "$repo" ] || continue
  git -C "$repo" rev-parse --verify --quiet HEAD >/dev/null 2>&1 || continue            # first commit
  top=$(git -C "$repo" rev-parse --show-toplevel 2>/dev/null) || continue
  if [ -n "${switched[$top]:-}" ]; then
    branch=${switched[$top]}
    [ "$branch" = "(detached)" ] && continue
  else
    branch=$(git -C "$repo" symbolic-ref --quiet --short HEAD 2>/dev/null) || continue # detached HEAD
  fi
  default=$(git -C "$repo" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
  default=${default#origin/}

  if [ "$branch" = "$default" ] || [ "$branch" = main ] || [ "$branch" = master ]; then
    ask "This adds a commit to '$branch', the default branch of $(basename "$(git -C "$repo" rev-parse --show-toplevel 2>/dev/null || echo "$repo")"). Approve only if you asked for a commit on '$branch'. If you deny, Claude creates a feature branch instead."
  fi
done <<<"$segments"

exit 0
