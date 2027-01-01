# remote-pr

Open a pull request for work on a remote machine, without giving that machine access to your GitHub account.

If agents work on a remote machine, any GitHub login you put there is theirs to use too. With this plugin, the login
stays on your Mac. Press a key in the remote pane, check what's about to be pushed, and confirm. Your Mac does the rest.

```mermaid
sequenceDiagram
  actor You
  participant Mac
  participant Remote
  participant GitHub
  You->>Mac: ctrl+b p
  Mac->>Remote: Fetch the branch over SSH
  Mac->>You: Show the commits and files
  You->>Mac: Confirm
  Mac->>GitHub: Push the branch
  Mac->>You: Open the PR, or ask for its details
```

## Setup

Copy this folder to `~/.config/rex/remote-pr`, then add to `~/.config/rex/init.lua`:

```lua
require("remote-pr").setup{
  host     = "devbox",             -- the remote's SSH host
  projects = "/home/me/Projects",  -- the folder there that holds your repos
}
rex.bind("ctrl+b>p", "push_pr")
```

Your Mac needs `git`, [`gh`](https://cli.github.com) logged in, an SSH key that can push to GitHub, and SSH access to the
remote without a password prompt. The remote only needs `git`.

## Use

Commit on the remote, then press the key in any pane inside the repo. You'll see the commits and files that would go up.
Return pushes them, Esc cancels.

- **No PR yet:** `gh` asks for the title and description in a new session on your Mac, then takes you back. The PR is a draft.
- **Another base branch:** pick _Push, and choose the PR's base branch_ for a PR that shouldn't go to the default one.
- **PR already open:** it opens in your browser.
- **Rebased branch:** you're offered a force-push, with a list of any commits it would drop from GitHub. _Cancel_ is
  selected first, and the push is refused if someone else has pushed since.
- **Someone else's PR:** your commits go to the contributor's branch, even on a fork, if they allow edits from maintainers.
  Check it out with `pr:123` in [remote-worktree](../remote-worktree), `wt switch pr:123` or `gh pr checkout 123`.

## Safety

- Nothing is pushed until you confirm, and only the exact commit you were shown.
- Changes to `.github` are flagged, because workflows can run with your repo's secrets.
- Uncommitted files are left out, and you're told how many there are.
- It won't push to your repo's default branch, `main` or `master`.
- Your Mac never checks out or runs the remote's code, git hooks included.

It can't tell you whether the code is any good. The list shows commit titles and file names, so read the diff first.
