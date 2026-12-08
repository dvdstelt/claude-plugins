# Commit rules (commit-often plugin)

- Commit after each logical code change, without being asked, using the `commit-often:git-commit` skill. Don't save commits up for the end of a task.
- Commit on a feature branch, never on the default branch (`main`, sometimes `master`). Check the branch before every commit; on the default branch, create a feature branch first. Only commit to the default branch when the user explicitly says so, and only for that commit.
- Never push. Commits stay local; the user pushes them. After the user has pushed a branch, open its pull request with `gh pr create --head <branch>`.
- A commit or pull request never carries an AI attribution: no `Co-Authored-By` trailer for an AI and no "Generated with" line.
