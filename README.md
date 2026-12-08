# Claude Code plugins

Plugins for Claude Code. This repository is also a plugin marketplace, named `dvdstelt`.

## commit-often

Claude commits early and often, on a feature branch. You decide what goes online.

### What it does

- **Rules in every session.** At the start of a session, and again after a compaction, a hook gives Claude the rules in [`rules.md`](plugins/commit-often/rules.md):
  - Commit after each logical change, without being asked.
  - Commit on a feature branch, never on the default branch unless you say so.
  - Never push.
  - Never add an AI attribution.
- **The `git-commit` skill.** It tells Claude how to commit: the branch and upstream checks, staging without whitespace or line-ending noise, a commit message that starts with a category emoji and says why, and how to fix history. Claude loads it when it commits. You can also run it as `/commit-often:git-commit`.
- **Hooks** that enforce the rules:

| Hook | What it does |
| --- | --- |
| `default-branch-commits.sh` | Asks you before a commit, cherry-pick, `git am` or merge lands on the default branch (`main` or `master`) |
| `no-push.sh` | Blocks `git push` in every form, `gh pr create` without `--head`, and GitHub MCP tools that commit straight to GitHub |
| `no-attribution.sh` | Blocks a commit, pull request or other GitHub write with an AI attribution line |
| `particular-commit-messages.sh` | In repositories of the Particular and ParticularLabs GitHub organizations, blocks a commit message that starts with an emoji |

When you have pushed a branch, Claude can open its pull request with `gh pr create --head <branch>`. With `--head`, gh never pushes or forks.

### Install

```bash
claude plugin marketplace add dvdstelt/claude-plugins
```

```bash
claude plugin install commit-often@dvdstelt
```

In a Claude Code session, `/plugin marketplace add dvdstelt/claude-plugins` and `/plugin install commit-often@dvdstelt` do the same. Start a new session after the install.

Also add this to `~/.claude/settings.json`, so Claude Code does not add its own attribution line to commits and pull requests:

```json
"attribution": {
  "commit": "",
  "pr": ""
}
```

A plugin can't change this setting. Without it, the `no-attribution.sh` hook blocks the commit and Claude has to try again.

### Check the hooks on your machine

The hooks need bash 4 or later, GNU sed, jq and git. They are tested on Linux (Fedora). macOS ships bash 3.2 and BSD sed, so on a Mac, run the check before you rely on the hooks:

```bash
~/.claude/plugins/marketplaces/dvdstelt/test.sh
```

The check runs each hook the same way Claude Code does. A hook that fails lets every command through, so do not skip it.

### Update

Claude Code does not update plugins from this marketplace automatically. To get the latest version:

```bash
claude plugin marketplace update dvdstelt
```

```bash
claude plugin update commit-often@dvdstelt
```

You can also turn on auto-update for the `dvdstelt` marketplace in `/plugin`. The plugin has no version number, so each commit in this repository is a new version.

### Change it

Fork this repository, change the plugin, and run `./test.sh`. Then add your fork as the marketplace instead of `dvdstelt/claude-plugins`.
