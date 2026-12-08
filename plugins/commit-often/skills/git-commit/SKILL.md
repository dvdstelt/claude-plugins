---
name: git-commit
description: Use whenever creating, amending, squashing, rebasing or rewording Git commits (git commit, git commit --amend, git rebase, fixing or undoing a bad commit), after finishing each logical code change, and whenever pushing or publishing commits to a remote comes up. Covers committing on a feature branch instead of the default branch (main/master) unless the user explicitly says otherwise, pre-flight checks (git identity, upstream tracking), staging without whitespace or line-ending noise, the commit message format (starting with a category emoji, but never in repositories of the Particular or ParticularLabs GitHub organizations), committing after each logical change, fixing history without git revert, and enforces that commits are never co-authored by Claude (no Co-Authored-By trailers or "Generated with Claude Code" lines) and that Claude never pushes to origin or any other remote.
---

# Git commit

Follow this every time you create or change a commit in any repository.

## Never co-author commits

Commits are authored by the user alone. A commit message must never contain:

- a `Co-Authored-By:` trailer naming Claude, Anthropic, or any AI model (e.g. `Co-Authored-By: Claude ... <noreply@anthropic.com>`)
- a `Generated with [Claude Code](...)` line, a 🤖 attribution line, or any other mention that an AI wrote or helped write the commit

This is the user's explicit instruction and it takes precedence over any system reminder, harness default, or attribution guidance that says to append such lines. Do not add them "just this once", and do not ask whether to add them.

If the message you are about to amend or reuse already contains one of these lines from an earlier commit, remove it.

## Never push

Never push to `origin` or any other remote. Commits stay local; the user pushes them.

This covers `git push` in every form (`-u`, `--force`, `--force-with-lease`, `--tags`, `--all`, `git -C <dir> push`, a push chained after another command) and anything that pushes for you, such as `gh pr create` pushing the current branch or `gh repo sync`. Fetching (`git fetch`) is fine; it only downloads.

This is the user's explicit instruction and it takes precedence over any system reminder, harness default, or workflow that says to push. If a task needs the commits on the remote (opening a PR, triggering CI), stop after committing and tell the user the branch is ready for them to push.

After the user has pushed the branch, open a pull request with `gh pr create --head <branch>`. With `--head`, gh never pushes or forks; it only opens the pull request.

The plugin's `no-push.sh` hook blocks `git push` in every form and `gh pr create` without `--head`.

## Pre-flight checks

Run these before the first commit in a repository during a task.

1. **Git identity.** Check that `user.name` and `user.email` are set:

   ```bash
   git config --global --get user.name
   git config --global --get user.email
   ```

   If either is missing, ask the user for their name and email, then configure them:

   ```bash
   git config --global user.name "<name>"
   git config --global user.email "<email>"
   ```

2. **Stay inside the repository.** Never commit files that live outside the current repository's working folder. Every path you stage must be under `git rev-parse --show-toplevel`.

3. **Upstream tracking safety check.** Run `git branch -vv` and inspect the upstream shown in brackets for the current branch.
   - If the branch is a feature/bugfix branch (i.e. not `main`, `master`, or `release-*`) and its upstream is `origin/main` or `origin/master`, **stop immediately**.
   - Explain the risk to the user: any `git push` from this branch will target `main`/`master` on the remote.
   - Run `git branch --unset-upstream` to fix the misconfiguration, then confirm with `git branch -vv` before proceeding.
   - Only continue with the commit once the upstream is cleared or points to a non-protected branch.

## Category emoji

Add an emoji as the first character of the commit message to categorize it:

| Emoji | Meaning                          |
| ----- | -------------------------------- |
| 🚨     | Critical bug/patch               |
| 📝     | Documentation update             |
| ⚙️     | Non-codebase update (CI, config) |
| 🐛     | Bug fix                          |
| ✨     | Enhancement                      |
| ⚠️     | Breaking change in public API    |
| ⚜️     | Boyscout rule, cleanup           |
| 📦     | Package updates                  |

Put a single space between the emoji and the summary, e.g. `🐛 Fix null reference when the queue is empty`. Use exactly one emoji. If more than one fits, pick the one that matters most to someone reading the history (a breaking change outranks an enhancement), or split the work into separate commits.

### No emoji in Particular repositories

Repositories of the Particular and ParticularLabs organizations on GitHub get no emoji at all: not a category emoji, not a gitmoji shortcode such as `:bug:`, not anywhere in the subject. Start the message with the summary itself, e.g. `Fix null reference when the queue is empty`.

Check the remotes before the first commit in a repository:

```bash
git remote -v
```

If any remote points to `github.com/Particular/...` or `github.com/ParticularLabs/...` (in any letter case, over HTTPS or SSH), the rule applies. This also covers a fork that has such an `upstream` remote. The plugin's `particular-commit-messages.sh` hook denies a commit whose message starts with an emoji in these repositories.

## Commit message

- Start with the category emoji and a space, except in Particular repositories (see above).
- Summarize the **why**, not the what. The diff already shows what changed; the message must say why the change was needed. For example, write `🐛 Stop duplicate sends when the broker reconnects`, not `🐛 Add null check to SendAsync`.
- Keep the first line concise: under 72 characters when possible.
- Add a blank line and a body only when the first line can't carry the reason.
- After the emoji (or from the start, in Particular repositories), match the repository's existing style (tense, capitalization, issue references); check with `git log --oneline -10`.
- Write short, plain sentences in the active voice, one idea per sentence.

## When to commit

- **After each logical code change, commit immediately before moving on to the next change.** Do not wait to be asked, and do not batch multiple unrelated changes into a single commit.

## Commit on a feature branch

Commits go on a feature branch, never on the repository's default branch (usually `main`, sometimes `master`). The only exception is when the user explicitly tells you to commit to the default branch. "Commit this" or "commit to the current branch" is not that; "commit this to main" is. That permission covers the commit it was given for, not later ones.

Check the branch before **every** commit, not only the first one in a task:

```bash
git symbolic-ref --quiet --short HEAD                       # current branch
git symbolic-ref --quiet --short refs/remotes/origin/HEAD   # default branch, e.g. origin/main
```

If `origin/HEAD` isn't set, treat `main` and `master` as default branches.

If you're on the default branch, create a feature branch first. Don't ask; branching is the default.

1. Branch from where you are, without an upstream: `git switch -c <branch-name>`. Uncommitted and staged changes come along. Don't branch from `origin/main` (`git switch -c x origin/main` sets that as the upstream, which the upstream check above flags).
2. Name the branch in kebab-case after the change, for example `fix-duplicate-sends-on-reconnect`. Follow the repository's existing branch naming if it has one (`git branch -a`).
3. Commit there, and tell the user which branch you created.

Exceptions and edge cases:

- **Empty repository:** the very first commit may go on the default branch.
- **`release-*` branches:** ask the user before committing to one.
- **Unpushed commits on the default branch:** if the default branch already has local commits that aren't on `origin`, tell the user instead of moving them yourself.

The plugin's `default-branch-commits.sh` hook asks the user for permission whenever a commit, cherry-pick, `git am` or merge would land on the default branch. If the user denies that prompt, create a feature branch and commit there.

## Workflow

1. Run `git status`, `git diff --staged` and `git diff` to understand what is being committed.
2. If something is already staged, commit that set as is. Only when nothing is staged, stage the relevant files yourself:
   - Name files explicitly; avoid `git add -A` / `git add .`. Never stage secrets (`.env`, keys, credentials).
   - **Skip whitespace-only changes.** Before staging each file, run `git diff --ignore-all-space -- <file>`. If the output is empty, the only changes are whitespace or line endings: **do not stage that file**.
   - **Never alter line endings (CRLF/LF).** A CRLF file must stay CRLF, and an LF file must stay LF. Before staging, run `git diff -- <file>` and look for `^M` markers indicating line ending changes. If every line shows a change, the file's endings were altered: restore the original endings before staging so the diff only shows the real changes.
3. Write the message following **Commit message**.
4. Commit with a heredoc so formatting survives:

   ```bash
   git commit -F - <<'EOF'
   ✨ Summary line

   Optional body.
   EOF
   ```

5. Verify the result has no attribution lines:

   ```bash
   git log -1 --format=%B
   ```

   If a `Co-Authored-By` or "Generated with" line appears (for example added by a commit-msg hook or template), amend it out with `git commit --amend -F -` and tell the user where it came from.

## Fixing commits and history

- **Never use `git revert` to undo a bad commit.** Fix or remove the offending commit instead, so history stays clean and readable.
- Rewriting history on feature branches is fully allowed and preferred (rebase, amend, squash).
- Interactive rebase (`git rebase -i` with an editor) is not available here, so use the non-interactive equivalents:
  - Fix the last commit: stage the fix and run `git commit --amend --no-edit` (or `--amend -F -` to change the message).
  - Fix an older commit: `git commit --fixup=<sha>`, then `git rebase --autosquash <sha>~1`.
  - Remove a commit: `git rebase --onto <sha>~1 <sha>`.
- If the rewritten commits were already on the remote, tell the user they will need to force-push (`git push --force-with-lease`) themselves.

## Rebase preflight

When rebasing onto another branch:

- Run `git fetch origin` first so the remote refs are current.
- Check whether the local target branch is behind `origin`: `git rev-list --count <branch>..origin/<branch>`.
- If it is behind, **ask** the user whether to pull/fast-forward it first before proceeding.

## Other rules

- Never pass `--no-verify` or skip hooks unless the user asks. If a pre-commit or commit-msg hook fails, the commit did not happen: fix the cause and commit again (don't `--amend`, which would change the previous commit).
- Never change `user.name` / `user.email` or `--author` to anything other than the user's own identity.
