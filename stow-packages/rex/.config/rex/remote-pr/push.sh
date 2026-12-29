#!/usr/bin/env bash
# Pushes a remote worktree's branch with this Mac's GitHub login, so the remote needs none.
# The remote isn't trusted: what it says is checked, its code is never checked out or run, and hooks are off.
#   push.sh prepare <host> <projects> <folder>       fetch the branch and describe what would be pushed
#   push.sh push <owner/repo> <branch> <sha> [old]   push exactly that commit, then print its open PR's URL, if any;
#                                                    with old, force it if GitHub still has that commit
#   push.sh create <owner/repo> <branch> <session>   ask for the PR's details, then swap this Rex session for that one
set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" GIT_TERMINAL_PROMPT=0
unset GH_HOST GH_REPO
die() { echo "remote-pr: $*" >&2; exit 1; }

for tool in git gh; do
  command -v $tool >/dev/null || die "$tool isn't installed on this Mac"
done

repo_ok() { [[ $1 =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ && ${1#*/} != . && ${1#*/} != .. ]]; }
branch_ok() { [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9._/@+-]*$ ]] && git check-ref-format "refs/heads/$1"; }
use_repo() {
  github=git@github.com:$1.git
  export GIT_DIR=$HOME/.cache/rex-remote-pr/$1.git
  [[ -d $GIT_DIR ]] || git init -q --bare "$GIT_DIR"
  # gh needs the remote to fill in the PR from the commits.
  git config remote.origin.url "$github"
}
g() { git -c core.hooksPath=/dev/null "$@"; }

prepare() {
  host=$1
  local projects=$2 dir=$3 info repo branch sha dirty head base state=new remote range old
  in_projects() { [[ $1 == "$projects"/* && $1 != *..* && $1 =~ ^[A-Za-z0-9._/@+-]+$ ]]; }
  in_projects "$dir" || die "not in a repo in $projects on $host: $dir"

  # One shared connection, so Touch ID asks once.
  tmp=$(mktemp -d /tmp/rex-remote-pr.XXXXXX)
  local ssh=(ssh -o BatchMode=yes -o ControlMaster=auto -o ControlPersist=60 -o "ControlPath=$tmp/s")
  trap 'ssh -o "ControlPath=$tmp/s" -O exit "$host" 2>/dev/null || true; rm -rf "$tmp"' EXIT

  info=$("${ssh[@]}" "$host" "cd '$dir' && git remote get-url origin && git symbolic-ref --short HEAD &&
    git rev-parse HEAD && git status --porcelain | wc -l && git rev-parse --show-toplevel" 2>"$tmp/err") ||
    die "$(cat "$tmp/err")"
  { read -r repo; read -r branch; read -r sha; read -r dirty; read -r dir; } <<<"$info"
  [[ $repo =~ ^(https://github\.com/|git@github\.com:)(.+)$ ]] || die "origin isn't on GitHub: $repo"
  repo=${BASH_REMATCH[2]%.git}
  repo_ok "$repo" || die "unexpected repo name: $repo"
  branch_ok "$branch" || die "unsupported branch name: $branch"
  [[ $sha =~ ^[0-9a-f]{40}$ && $dirty =~ ^[0-9]+$ ]] || die "unexpected answer from $host"
  in_projects "$dir" || die "unexpected folder: $dir"

  use_repo "$repo"
  remote=$(g ls-remote --symref "$github" HEAD "refs/heads/$branch") || die "can't read $repo on GitHub"
  head=$(sed -n 's|^ref: refs/heads/\(.*\)	HEAD$|\1|p' <<<"$remote")
  [[ -n $head ]] || die "can't tell the default branch of $repo"
  [[ $branch != "$head" && $branch != main && $branch != master ]] || die "won't push to $branch"
  local refs=("+refs/heads/$head:refs/remotes/origin/$head")
  if [[ $remote == *"	refs/heads/$branch"* ]]; then
    state=update
    refs+=("+refs/heads/$branch:refs/remotes/origin/$branch")
  fi
  g fetch -q --no-tags "$github" "${refs[@]}"
  GIT_SSH_COMMAND="${ssh[*]}" g -c fetch.fsckObjects=true fetch -q --no-tags "$host:$dir" "+refs/heads/$branch:refs/remote/$branch"
  # An agent may have committed since.
  sha=$(git rev-parse "refs/remote/$branch")

  base=refs/remotes/origin/$head range=$base..$sha
  if [[ $state == update ]]; then
    old=$(git rev-parse "refs/remotes/origin/$branch")
    if [[ $old == "$sha" ]]; then state=same; fi
    if git merge-base --is-ancestor "$old" "$sha"; then base=$old range=$old..$sha
    else state=diverged
    fi
  elif [[ -z $(git rev-list -n1 "$range") ]]; then
    die "$branch has no commits to push"
  fi

  # Control characters could fake what the confirmation shows.
  clean() { LC_ALL=C tr -d '\000-\010\013-\037\177'; }
  if [[ $state == diverged ]]; then
    printf 'old\t%s\n' "$old"
    # Only what would really go: not commits on the default branch, or ones whose change is also in the new branch.
    git log --cherry-pick --right-only --no-merges --format='lost%x09%h %s%x09%an' "$sha...$old" "^refs/remotes/origin/$head" | clean
  fi
  printf '%s\t%s\n' repo "$repo" branch "$branch" sha "$sha" state "$state" dirty "$dirty"
  git log --format='commit%x09%h %s%x09%an' "$range" | clean
  git diff --no-ext-diff --no-textconv --no-renames --numstat "$base...$sha" |
    awk -F'\t' '{ print "file\t" $3 "\t+" $1 " -" $2 }'
}

push() {
  local repo=$1 branch=$2 sha=$3 old=${4:-} force=()
  repo_ok "$repo" && branch_ok "$branch" && [[ $sha =~ ^[0-9a-f]{40}$ ]] || usage
  [[ $branch != main && $branch != master ]] || die "won't push to $branch"
  if [[ -n $old ]]; then
    [[ $old =~ ^[0-9a-f]{40}$ ]] || usage
    force=("--force-with-lease=refs/heads/$branch:$old")
  fi
  use_repo "$repo"
  g push -q ${force[@]+"${force[@]}"} "$github" "$sha:refs/heads/$branch" >&2
  git update-ref "refs/heads/$branch" "$sha"
  git update-ref "refs/remotes/origin/$branch" "$sha"
  # A fork's PR can have the same branch name.
  gh pr list -R "$repo" --head "$branch" --state open --json url,isCrossRepository \
    --jq 'map(select(.isCrossRepository | not))[0].url // empty'
}

create() {
  local repo=$1 branch=$2 back=$3 code=0
  repo_ok "$repo" && branch_ok "$branch" || usage
  use_repo "$repo"
  trap : INT # ctrl+c stops gh, but not the cleanup
  gh pr create --draft -R "$repo" --head "$branch" || code=$?
  # gh exits with 2 when cancelled.
  if ((code != 0 && code != 2)); then read -rp "No PR was created. Press Return to close. " || true; fi
  open "rex://session/$back"
  # Rex keeps a session after its last program exits.
  rex session kill "$(rex "do" -e 'print(rex.session_id)')"
}

usage() { sed -n '4,7s/^#   /  /p' "$0" >&2; exit 2; }
case ${1:-}:$# in
  prepare:4) prepare "${@:2}" ;;
  push:4 | push:5) push "${@:2}" ;;
  create:4) create "${@:2}" ;;
  *) usage ;;
esac
