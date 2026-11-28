# shellcheck shell=bash
# Time since tmux-resurrect last saved. The "saving" state is a native format in tmux.conf so it shows instantly.

run_segment() {
	local last
	last="$(tmux show -gv @resurrect_last_save 2>/dev/null)"
	if [ -z "$last" ]; then
		# No save since the tmux server started: fall back to the newest save file on disk.
		local dir
		dir="$(tmux show -gv @resurrect-dir 2>/dev/null)"
		[ -z "$dir" ] && dir="${XDG_DATA_HOME:-$HOME/.local/share}/tmux/resurrect"
		[ -e "$dir/last" ] && last="$(stat -L -f %m "$dir/last")"
	fi
	if [ -z "$last" ]; then
		echo "󰆓 never"
		return 0
	fi
	local mins=$((($(date +%s) - last) / 60))
	if [ "$mins" -lt 60 ]; then
		echo "󰆓 ${mins}m"
	else
		echo "󰆓 $((mins / 60))h$((mins % 60))m"
	fi
}
