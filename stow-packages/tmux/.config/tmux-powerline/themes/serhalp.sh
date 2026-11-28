# shellcheck shell=bash disable=SC2034
# Solarized (256-colour) to match neosolarized in nvim.

TMUX_POWERLINE_SEPARATOR_LEFT_BOLD=""
TMUX_POWERLINE_SEPARATOR_LEFT_THIN=""
TMUX_POWERLINE_SEPARATOR_RIGHT_BOLD=""
TMUX_POWERLINE_SEPARATOR_RIGHT_THIN=""

TMUX_POWERLINE_DEFAULT_BACKGROUND_COLOR="235" # base02
TMUX_POWERLINE_DEFAULT_FOREGROUND_COLOR="244" # base0
TMUX_POWERLINE_DEFAULT_LEFTSIDE_SEPARATOR=$TMUX_POWERLINE_SEPARATOR_RIGHT_BOLD
TMUX_POWERLINE_DEFAULT_RIGHTSIDE_SEPARATOR=$TMUX_POWERLINE_SEPARATOR_LEFT_BOLD

# No window list: tmux.conf blanks window-status-format (the workmux sidebar is the navigator).

TMUX_POWERLINE_LEFT_STATUS_SEGMENTS=(
	"tmux_session_info 37 234" # cyan
	"vcs_branch 240 230"       # branch of the active pane's cwd
)

# Machine stats and battery live in iStat Menus; agent status in the workmux sidebar.
TMUX_POWERLINE_RIGHT_STATUS_SEGMENTS=(
	"pr 61 230" # violet; PR + CI for the active pane's branch, click to open (or prefix g)
	"resurrect_age 235 240" # time since last tmux-resurrect save
	"time 37 234"
)
