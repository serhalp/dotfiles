#!/usr/bin/env bash
# Install JS deps with whichever package manager the repo uses. No-op outside JS repos.
# Pane-launched commands get the tmux server's stale PATH, so use mise shims directly.
export PATH="$HOME/.local/share/mise/shims:$PATH"

[[ -f package.json ]] || exit 0

pm=$(jq -r '.packageManager // empty | split("@")[0]' package.json 2>/dev/null)
if [[ -z $pm ]]; then
  if [[ -f pnpm-lock.yaml ]]; then pm=pnpm
  elif [[ -f yarn.lock ]]; then pm=yarn
  elif [[ -f bun.lock || -f bun.lockb ]]; then pm=bun
  else pm=npm
  fi
fi

echo "→ $pm install"
"$pm" install
