# shellcheck shell=bash
# PR number and CI checks for the active pane's branch, read from the cache workmux's sidebar keeps fresh
# (an internal file, so this degrades to nothing if its format changes). Clickable: see MouseDown1Status in tmux.conf.

run_segment() {
	local cache="${XDG_CACHE_HOME:-$HOME/.cache}/workmux/pr_status_cache.json"
	[ -f "$cache" ] || return 0
	local dir common branch
	dir="$(tmux display -p '#{pane_current_path}')"
	common="$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 0
	branch="$(git -C "$dir" branch --show-current 2>/dev/null)"
	[ -n "$branch" ] || return 0
	jq -r --arg common "$common" --arg main "${common%/.git}" --arg branch "$branch" '
		(.[$common][$branch] // .[$main][$branch]) // empty
		| (.checks | if type == "object" then keys[0] as $k | {state: $k, n: .[$k]} else {state: ., n: null} end) as $c
		| "#[range=user|pr] #\(.number)"
		  + (if .state == "MERGED" then " merged" elif .state == "CLOSED" then " closed" elif .isDraft then " draft" else "" end)
		  + (if .state != "OPEN" then ""
		     elif $c.state == "Success" then " ✓"
		     elif $c.state == "Failure" then " ✗\(if $c.n then " \($c.n.passed)/\($c.n.total)" else "" end)"
		     elif $c.state == "Pending" then " ●\(if $c.n then " \($c.n.passed)/\($c.n.total)" else "" end)"
		     else "" end)
		  + "#[norange]"
	' "$cache" 2>/dev/null
}
