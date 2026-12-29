# Philippe Serhal's dotfiles

Personal dotfiles managed with [GNU Stow](https://www.gnu.org/software/stow/).

## Prerequisites

- [Homebrew](https://brew.sh/)

### Homebrew Packages

```bash
brew install bash bash-completion@2 ca-certificates coderabbit coreutils diffnav difftastic \
  docker-buildx docker-compose docker-credential-helper ffmpeg font-inconsolata-nerd-font gh git \
  glib gnupg gnutls htop hub jq mise pinentry-mac ripgrep shellcheck starship stow \
  the_silver_searcher tree-sitter tree-sitter-cli wget yq zizmor zstd
```

### Change Default Shell to Bash

macOS ships an ancient Bash 3.2 (last GPLv2 release) as `/bin/bash`. Use Homebrew's modern Bash instead:

```bash
sudo sh -c 'echo /opt/homebrew/bin/bash >> /etc/shells'
chsh -s /opt/homebrew/bin/bash
```

Restart your terminal for the change to take effect.

## Installation

From within this repo's directory, run the following command to create the symlinks:

```bash
mkdir -p ~/.local/bin ~/.claude/skills ~/.config/{opencode,rex,worktrunk} # so stow links files into them rather than the directories
stow -d stow-packages -t ~ ag bash claude ghostty git gnupg mise nvim opencode rex rwt ssh tmux workmux worktrunk
```

iStat Menus requires additional configuration:

```bash
for plist in *.plist
do
  defaults write $plist PrefsCustomFolder -string "$(pwd)"
  defaults write $plist LoadPrefsFromCustomFolder -bool true
done
```

Then, create `~/.gitconfig.local` with the settings that differ per machine. On a Mac:

```ini
[credential]
  helper = osxkeychain
[commit]
  gpgsign = true
[url "git@github.com:"]
  insteadOf = https://github.com/
```

In Rex, run _Apply My Settings_ from the command palette (`shift+cmd+p`), and set Settings > Terminal > Permissions >
_Clipboard read access_ to _Ask_: no action covers that one, and otherwise programs on remote hosts can read the clipboard.

For a Linux dev VM, see [below](#linux-dev-vm).

To stow individual packages, run:

```bash
stow -d stow-packages -t ~ <package_name>
```

For example: `stow -d stow-packages -t ~ git`

## Tool Versions

I use `mise` to manage tool versions.

1.  **Trust the configuration:**

    ```bash
    mise trust ~/.config/mise/config.toml
    ```

2.  **Install the tools:**

    ```bash
    mise install
    ```

## Post-install

A few things aren't covered by stow, mise, or Homebrew:

1.  **Start the container runtime** used by the workmux sandbox. `colima`, `lima`, and `docker-cli` are installed by mise, but the VM isn't started automatically:

    ```bash
    colima start --vm-type vz --cpus 4 --memory 4
    ```

2.  **Install agent status tracking** for whichever agents you use:

    ```bash
    workmux setup
    ```

## Linux dev VM

Agents work on an [exe.dev](https://exe.dev) VM, each in its own git worktree, and keep going when the Mac is asleep. Rex on
the Mac is the window into it. The Mac also keeps the GitHub login and does the pushing, so agents don't need one.

```mermaid
flowchart LR
  subgraph Mac
    rex["Rex"]
    login["GitHub login"]
  end
  subgraph VM
    a["Worktree + agent"]
    b["Worktree + agent"]
  end
  rex -- "ctrl+b n: start or reopen a task" --> VM
  VM -- "ctrl+b p: fetch and review a branch" --> login
  login -- "push, open PR" --> GitHub
```

Three small Rex plugins do this. Each has its own README and can be used without the rest of these dotfiles:

| Plugin | Key | What it does |
| --- | --- | --- |
| [remote-worktree](stow-packages/rex/.config/rex/remote-worktree) | `ctrl+b n` | Opens a branch on the VM in its own worktree, with an agent |
| [remote-pr](stow-packages/rex/.config/rex/remote-pr) | `ctrl+b p` | Pushes a VM branch from the Mac and opens its PR |
| [last-session](stow-packages/rex/.config/rex/last-session) | `ctrl+b tab` | Jumps back to the previous session |

### Setup

1.  **Create it and set it up.** The script is safe to re-run.

    ```bash
    ssh exe.dev set-region nyc
    ssh exe.dev new --name=my-vm
    ssh my-vm.exe.xyz 'git clone https://github.com/serhalp/dotfiles ~/Projects/dotfiles'
    ssh my-vm.exe.xyz '~/Projects/dotfiles/bootstrap-vm.sh'
    ```

2.  **Add the signing key it prints** to [GitHub](https://github.com/settings/ssh/new) as a _Signing Key_. It can't push or
    log in, but it has no passphrase, so anything on the VM can sign with it.

3.  **Connect Rex:** set Settings > Server > _Server Version_ to _Preview_, then `shift+cmd+p`, _Add Remote Host…_,
    `ssh://my-vm.exe.xyz`. The plugins also need a `devbox` host in `~/.ssh/config.local`:

    ```
    Host devbox
      HostName my-vm.exe.xyz
    ```

4.  **Log in to the agents** on the VM: `claude`, `codex login --device-auth`, `opencode auth login`,
    `agy login --no-browser`. `pi` asks on first launch.

5.  **Optional: allow pushes from the VM, per repo.** `ctrl+b p` doesn't need this. Link GitHub at
    [exe.dev](https://exe.dev/integrations), then:

    ```bash
    ssh exe.dev integrations add github --name my-repo --repository me/my-repo --step-up-require-passkey --attach vm:my-vm
    ```

    `git push` and `pr` then fail with a link to approve access with a passkey for a while. Until it expires, anything on the
    VM can push to that repo.

### Daily use

| Do | How |
| --- | --- |
| Start or reopen a task in any repo, and switch to it | `ctrl+b n`, pick the repo, then `my-branch [agent]` |
| The same from a shell, without switching | `rwt [my-repo] my-branch [claude\|opencode\|codex\|pi\|agy\|shell]` |
| Have Claude start tasks in their own worktrees | `/dispatch fix the flaky test, and separately ...` |
| Check out a PR | `rwt pr:123` (a shell, without installing dependencies: read it first) |
| Push the current pane's branch from the Mac, and create or open its PR | `ctrl+b p` |
| The same from a shell on the VM, for repos allowed in step 5 | `pr` |
| Switch task | `cmd+k` |
| Go back to the last session | `ctrl+b tab` |
| Delete a worktree, keep the branch | `wt remove my-branch` |

In the sidebar, each task's tab shows its PR, CI and diff size, updated every minute: `🟢 #412 · +120 −34`. That's 🟢 passing,
🔴 failing, 🟡 running, 🟣 merged, or ⚪ no PR or no checks. Rename a tab and it's left alone.

The panes in a new session come from [`layout.lua`](stow-packages/rwt/.config/rwt/layout.lua).

Keep Rex's **Remote Control off** (Settings > General). With it on, anything on the VM can send keys to the Mac app, local
terminals included. That's why this doesn't use the rex-worktrunk plugin, which needs it for remote hosts.

To tear it down, push anything worth keeping, then `ssh exe.dev rm my-vm` and delete its signing key from GitHub.
