# worktree-status

See how every task is going from Rex's sidebar, without opening each one.

With a few agents running, the sidebar is a list of tabs that all say `claude`. This renames each one after its branch's
PR, CI and diff size, and keeps it up to date:

```
fix-login      🟢 #412 · +120 −34
faster-search  🔴 #415 · +65 −3
new-api        ⚪ +188 −7
```

| | |
| --- | --- |
| 🟢 🔴 🟡 | CI is passing, failing or still running |
| 🟣 | The PR is merged, so you can clean up |
| ⚪ | No PR yet, or a PR with no checks |

It covers sessions on your own machine and on every host you've added to Rex. It doesn't matter how you opened them, or
whether you use worktrees: any git branch will do.

## Setup

Copy this folder to `~/.config/rex/worktree-status`, then add to `~/.config/rex/init.lua`:

```lua
require("worktree-status")
```

It needs Rex Server 1.1, currently a preview (Settings > Server > Server Version), and `git` on each host. For PRs and CI,
[`gh`](https://cli.github.com) must be logged in on the machine with this config. Other hosts don't need a GitHub login.

## Which tabs it renames

- Tabs named after an agent (`claude`, `opencode`, `codex`, `pi`, `agy`) or `shell`, like the ones
  [remote-worktree](../remote-worktree) opens. Agents other than Claude stay in the name: `🟢 #412 · +120 −34 · codex`.
- Tabs you haven't named, if an agent in them reports its status to Rex.

Tabs with any other name are left alone, so rename a tab to opt it out. So are tabs on the default branch.

## How it works

Rex's config can't run things on a schedule, so loading it starts a small process in the background. Once a minute, that
asks each host for its branches and diffs, then asks GitHub about all of a host's PRs in one request. Reloading the config
replaces it.

The diff is everything since the default branch, including uncommitted changes. New files don't count until you `git add`
them.

If something looks wrong, errors go to `~/.cache/rex-worktree-status/log`. To stop it, remove the line from `init.lua`,
then run `echo stop > ~/.cache/rex-worktree-status/owner`.
