#!/usr/bin/env bash
# Wraps tmux-resurrect's save script (continuum calls it via @resurrect-save-script-path) to
# flag the save in progress and record its time for the status bar. Resurrect has no pre-save hook.
set -u
real="$(tmux show -gv @resurrect-real-save-script-path)"
tmux set -g @resurrect_saving 1 \; refresh-client -S
"$real" "$@"
status=$?
[ "$status" -eq 0 ] && tmux set -g @resurrect_last_save "$(date +%s)"
tmux set -gu @resurrect_saving \; refresh-client -S
exit "$status"
