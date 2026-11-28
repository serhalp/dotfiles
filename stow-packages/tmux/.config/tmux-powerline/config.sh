# shellcheck shell=bash
# Only overrides; everything else falls back to tmux-powerline's defaults.

export TMUX_POWERLINE_THEME="serhalp"
export TMUX_POWERLINE_DIR_USER_THEMES="${XDG_CONFIG_HOME:-$HOME/.config}/tmux-powerline/themes"
export TMUX_POWERLINE_DIR_USER_SEGMENTS="${XDG_CONFIG_HOME:-$HOME/.config}/tmux-powerline/segments"

# Default is 1s, which re-runs every segment script every second.
export TMUX_POWERLINE_STATUS_INTERVAL="5"
export TMUX_POWERLINE_STATUS_JUSTIFICATION="left"
export TMUX_POWERLINE_STATUS_LEFT_LENGTH="120"
export TMUX_POWERLINE_STATUS_RIGHT_LENGTH="80"

export TMUX_POWERLINE_SEG_TMUX_SESSION_INFO_FORMAT="#S"
export TMUX_POWERLINE_SEG_VCS_BRANCH_MAX_LEN="30"
export TMUX_POWERLINE_SEG_TIME_FORMAT="%H:%M"
