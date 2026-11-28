#!/usr/bin/env bash
# Open the PR for the branch checked out at $1 (defaults to the cwd) in the browser.
cd "${1:-.}" || exit 1
gh pr view --web >/dev/null 2>&1 || tmux display-message "No PR for $(git branch --show-current 2>/dev/null || echo 'this directory')"
