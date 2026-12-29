# remote-worktree

Start a task on a remote machine with one shortcut.

Without it, each new task means connecting to the machine, creating a git worktree, opening a Rex session there and
starting an agent. With it, you press a key, pick a repo and type a branch name. You land in a session with the agent
running. Do the same again later and you're back in that session.

```mermaid
flowchart LR
  key["ctrl+b n"] --> pick["Pick a repo,<br>type a branch"] --> open{"Session<br>already open?"}
  open -- yes --> go["Switch to it"]
  open -- no --> wt["Create or reuse<br>the worktree"] --> agent["Open a session,<br>start the agent"] --> go
```

## Setup

Copy this folder to `~/.config/rex/remote-worktree`, then add to `~/.config/rex/init.lua`:

```lua
require("remote-worktree").setup{
  host     = "devbox",
  projects = "/home/me/Projects",
}
rex.bind("ctrl+b>n", "open_worktree")
```

| Setting | What it is |
| --- | --- |
| `projects` | The folder on the remote that holds your repos, as an absolute path |
| `host` | The remote's SSH host. Used when you press the key outside `projects`, such as in a session on your Mac |
| `agent` | Optional: the agent to start when you don't type one. `claude` unless you change it |
| `layout` | Optional: a [layout file](#layout) on your Mac |

**On your Mac:** Rex Server 1.1, currently a preview (Settings > Server > Server Version), and SSH access to the remote
without a password prompt.

**On the remote:** Rex, [Worktrunk](https://worktrunk.dev), `git`, `jq`, an agent, and your repos already cloned. The
plugin itself doesn't need installing there.

## Use

Pick a repo, then type one of these:

| Type | Get |
| --- | --- |
| `my-branch` | That branch with your default agent. A branch that doesn't exist yet starts from the default branch |
| `my-branch codex` | The same with another agent: `claude`, `opencode`, `codex`, `pi`, `agy`, or `shell` for none |
| nothing | The default branch |
| `pr:123` | A pull request, in a plain shell |

You can also type it all into the repo picker: `my-repo my-branch codex`.

Pull requests ignore your layout, and get no agent unless you add one (`pr:123 claude`), because the code may be a
stranger's. Read it before you run it.

## Layout

By default, a session has one pane: the agent. For more, point `layout` at a Lua file. This one puts Neovim on the
right, and installs dependencies below it the first time:

```lua
return function(wt)
  local right = wt.pane{ "nvim" }
  if wt.created then
    right = rex.layout.vertical(0.8, right, wt.task{ "npm", "install" })
  end
  return rex.layout.horizontal(0.5, wt.agent, right)
end
```

| In the file | What it is |
| --- | --- |
| `wt.agent` | The agent's pane, which gets the focus |
| `wt.pane{ ... }` | A pane that runs a command, then leaves you a shell. `wt.pane()` is just a shell |
| `wt.task{ ... }` | A pane that closes if its command succeeds |
| `wt.created` | Whether the worktree is new |
| `wt.path`, `wt.branch`, `wt.repo` | Where you are |

The splits are [Rex's own](https://www.superlogical.com/rex/docs/reference/lua.md).

## From a shell

The work is done by [`rwt`](rwt), which the plugin sends to the remote each time. Put it on the remote's `PATH` to use it
there directly, or to let an agent start tasks for you:

```sh
rwt my-repo my-branch codex
echo "Fix the flaky login test" | rwt -P - my-repo fix-login
```

It reads its layout from `~/.config/rwt/layout.lua` on the remote.

## Optional extras

- **Have agents name their sessions** after the task, and teach them to use Rex: run `rex skill setup --session-naming` on
  the remote.
- **Have Claude start tasks for you:** copy the [`dispatch` skill](../../../../claude/.claude/skills/dispatch/SKILL.md) to
  `~/.claude/skills/dispatch` on the remote, and put `rwt` on its `PATH`. Then try
  `/dispatch fix the flaky test, and separately update the docs`. It expects your repos in `~/Projects`. To use it from
  your Mac too, copy it there and name the remote `devbox` in your SSH config.
- **Change the default agent for `rwt` and `/dispatch`:** set `RWT_AGENT=pi` in the remote's shell profile. The `agent`
  setting only covers the shortcut.

## Limits

Rex stops a shortcut after 30 seconds, so a worktree that takes longer to create will fail. Run `rwt` on the remote for
those.
