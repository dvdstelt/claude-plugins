#!/usr/bin/env bash
# Checks that the commit-often hooks work on this machine. The versions of bash,
# sed and jq differ between machines, and a hook that fails lets every command through.
#
# Each hook runs through its command in hooks/hooks.json, the same way Claude Code
# runs it, with made-up tool calls in two scratch repositories.

set -uo pipefail
plugin=$(cd "$(dirname "$0")" && pwd -P)/plugins/commit-often
hooks=$plugin/hooks/hooks.json
problems=0

for tool in git jq; do
  command -v "$tool" >/dev/null || { echo "✗ $tool is missing. The hooks need it."; problems=1; }
done
[ "$problems" = 0 ] || exit 1

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
git init --quiet -b main "$scratch/repo"
git -C "$scratch/repo" -c user.name=test -c user.email=test@example.com commit --quiet --allow-empty -m init
git init --quiet -b main "$scratch/particular"
git -C "$scratch/particular" remote add origin https://github.com/Particular/example.git

run_hook() { # $1 = script, $2 = tool name, $3 = tool input (JSON); prints the output and exit code
  local cmd out code=0
  cmd=$(jq -r --arg s "/scripts/$1\"" '.hooks.PreToolUse[].hooks[].command | select(endswith($s))' "$hooks")
  [ -n "$cmd" ] || { printf 'not in hooks.json'; return; }
  out=$(jq -cn --arg t "$2" --argjson i "$3" --arg d "$scratch/repo" '{tool_name:$t,tool_input:$i,cwd:$d}' \
        | CLAUDE_PLUGIN_ROOT=$plugin bash -c "$cmd" 2>/dev/null) || code=$?
  printf '%s exit=%s' "$out" "$code"
}
check() { # $1 = description, $2 = result, $3 = pattern the result must match
  if [[ $2 =~ $3 ]]; then echo "✓ $1"; else echo "✗ $1 (got: $2)"; problems=1; fi
}
bash_hook() { # $1 = description, $2 = script, $3 = command, $4 = pattern
  check "$1" "$(run_hook "$2" Bash "$(jq -cn --arg c "$3" '{command:$c}')")" "$4"
}
ALLOW='^ exit=0$'

rules=$(CLAUDE_PLUGIN_ROOT=$plugin bash -c "$(jq -r '.hooks.SessionStart[0].hooks[0].command' "$hooks")" 2>/dev/null)
check "adds the commit rules at the start of a session" "$rules" 'Commit after each logical code change'

bash_hook "asks before a commit on main"            default-branch-commits.sh "git commit -m x" '"ask"'
bash_hook "lets a commit on a new branch through"   default-branch-commits.sh "git switch -c fix-x && git commit -m x" "$ALLOW"

bash_hook "blocks git push"                         no-push.sh "git push" '"deny"'
bash_hook "blocks git -C <dir> push"                no-push.sh "git -C . push -u origin fix-x" '"deny"'
bash_hook "blocks a push after another command"     no-push.sh "git fetch && git push" '"deny"'
bash_hook "blocks gh pr create without --head"      no-push.sh "gh pr create --fill" '"deny"'
bash_hook "lets gh pr create --head through"        no-push.sh "gh pr create --head fix-x --fill" "$ALLOW"
bash_hook "lets git fetch through"                  no-push.sh "git fetch origin" "$ALLOW"
bash_hook "ignores 'git push' in a commit message"  no-push.sh 'git commit -m "Explain why we never git push"' "$ALLOW"
check "blocks a GitHub MCP push" \
  "$(run_hook no-push.sh mcp__github__push_files '{"owner":"o","repo":"r","branch":"b","files":[]}')" '"deny"'
check "lets a GitHub MCP read through" \
  "$(run_hook no-push.sh mcp__github__get_file_contents '{"owner":"o","repo":"r","path":"README.md"}')" "$ALLOW"

bash_hook "blocks an AI co-author in a commit"      no-attribution.sh "git commit -m x -m 'Co-Authored-By: Claude <noreply@anthropic.com>'" '"deny"'
bash_hook "lets a plain commit through"             no-attribution.sh "git commit -m 'Fix the queue'" "$ALLOW"

bash_hook "blocks a gitmoji in a Particular commit" particular-commit-messages.sh "cd $scratch/particular && git commit -m '✨ Add x'" '"deny"'
bash_hook "lets a Particular commit without emoji through" particular-commit-messages.sh "cd $scratch/particular && git commit -m 'Add x'" "$ALLOW"
bash_hook "lets a gitmoji through in other repos"   particular-commit-messages.sh "git commit -m '✨ Add x'" "$ALLOW"

echo
if [ "$problems" = 0 ]; then
  echo "All hooks work on this machine."
else
  echo "Fix the problems above (the hooks need bash 4 or later, GNU sed and jq). Until then the failing hooks let everything through."
  exit 1
fi
