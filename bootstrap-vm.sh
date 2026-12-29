#!/usr/bin/env bash
# Set up an Ubuntu VM as a Rex host. Runs on the VM and is safe to re-run; see README.md.
set -euo pipefail
dotfiles=$(cd "$(dirname "$0")" && pwd)
packages=(ag bash claude git nvim opencode rwt rwt-status worktrunk)

command -v rex >/dev/null || curl -fsSL https://pkgs.superlogical.com/rex/install.sh | sh
rex server install

command -v stow >/dev/null || sudo apt-get install -y stow

# Not the mise package: it pins Mac-only tools, and its lockfile only covers macOS.
[[ -x ~/.local/bin/mise ]] || curl -fsSL https://mise.run | sh
~/.local/bin/mise use -g node@24 pnpm@12 worktrunk@0.85 neovim@0.11.7 fzf fd starship tree-sitter

# The exeuntu image already ships claude, codex and opencode.
[[ -x ~/.local/bin/agy ]] || curl -fsSL https://antigravity.google/cli/install.sh | bash

# Move the image's own config out of stow's way, once.
for f in .profile .gitconfig .claude/CLAUDE.md .claude/settings.json .config/opencode/{AGENTS.md,cli.json,opencode.jsonc}; do
  if [[ -e ~/$f && $(readlink -f ~/"$f") != "$dotfiles"/* ]]; then mv ~/"$f" ~/"$f.orig"; fi
done
# Real directories, so stow links files into them and apps don't write into the repo.
mkdir -p ~/.local/bin ~/.claude/skills ~/.config/{nvim,opencode,worktrunk,systemd/user}
stow -d "$dotfiles/stow-packages" -t ~ -R "${packages[@]}"

# Teach the agents to use Rex.
rex skill setup --session-naming

# Keep Rex's tab names up to date with each worktree's PR, CI and diff.
systemctl --user daemon-reload
systemctl --user enable --now rwt-status.timer

signing_key=~/.ssh/git_signing
if [[ ! -f $signing_key ]]; then
  mkdir -p ~/.ssh && chmod 700 ~/.ssh
  ssh-keygen -q -t ed25519 -N '' -C "$(hostname -s) (signing only)" -f "$signing_key"
  echo "Add as a *Signing Key* at https://github.com/settings/ssh/new:"
  cat "$signing_key.pub"
fi
if [[ ! -f ~/.gitconfig.local ]]; then
  cat >~/.gitconfig.local <<'INI'
[gpg]
  format = ssh
[gpg "ssh"]
  allowedSignersFile = ~/.ssh/allowed_signers
[user]
  signingkey = ~/.ssh/git_signing.pub
[commit]
  gpgsign = true
# Fetches go straight to GitHub; pushes go through exe.dev, which asks for my passkey.
[url "https://github.int.exe.xyz/"]
  pushInsteadOf = https://github.com/
INI
fi
echo "$(git config user.email) namespaces=\"git\" $(cat "$signing_key.pub")" >~/.ssh/allowed_signers

# .profile is for login shells; give the others (nvim's terminal, a nested bash) the same setup.
grep -qxF '. ~/.profile' ~/.bashrc || echo '. ~/.profile' >>~/.bashrc
