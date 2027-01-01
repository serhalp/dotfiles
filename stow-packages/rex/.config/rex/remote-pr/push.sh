#!/usr/bin/env bash
# Pushes a remote worktree's branch with this Mac's GitHub login, so the remote needs none.
# The remote isn't trusted: what it says is checked, its code is never checked out or run, and hooks are off.
#   push.sh prepare <host> <projects> <folder>       fetch the branch and describe what would be pushed
#   push.sh push <owner/repo> <branch> <sha> [old]   push exactly that commit, then print its open PR's URL, if any;
#                                                    with old, force it if GitHub still has that commit
#   push.sh push-pr <owner/repo> <number> <head owner/repo> <head branch> <sha> [old]    the same, to a PR's own branch
#   push.sh base <owner/repo> <branch>               check that a PR's base exists
#   push.sh create <owner/repo> <branch> <session> [base]
#                                                    ask for the PR's details, then swap this Rex session for that one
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

lower() { tr '[:upper:]' '[:lower:]' <<<"$1"; }

# The number of the PR a branch was checked out from, if any: repo, branch, push remote, merge ref.
pr_number() {
  local fork='' found
  if [[ $4 =~ ^refs/pull/([0-9]+)/head$ ]]; then # wt and rwt, or gh when the contributor doesn't allow edits
    echo "${BASH_REMATCH[1]}"
    return
  elif [[ $3 =~ ^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)(.+)$ ]]; then
    fork=${BASH_REMATCH[2]%.git}
    [[ $(lower "$fork") != $(lower "$1") ]] || fork=
  fi
  if [[ -n $fork && $4 == refs/heads/* ]]; then # gh pr checkout
    repo_ok "$fork" && branch_ok "${4#refs/heads/}" || die "unexpected push target: $3"
    found=$(gh pr list -R "$1" --head "${4#refs/heads/}" --state open --json number,headRepositoryOwner \
      --jq '.[] | "\(.number) \(.headRepositoryOwner.login)"') || die "can't list the PRs of $1"
    found=$(awk -v o="$(lower "${fork%%/*}")" 'tolower($2) == o { print $1; exit }' <<<"$found")
    [[ -n $found ]] || die "$2 pushes to $fork, which has no open PR for it in $1"
    echo "$found"
  elif [[ -z $fork && $2 =~ ^pr-([0-9]+)$ ]]; then
    echo "${BASH_REMATCH[1]}"
  fi
}

# Where a PR's own branch lives.
find_pr() {
  local info pr_state fork can_edit
  info=$(gh pr view "$2" -R "$1" --json state,isCrossRepository,maintainerCanModify,headRepositoryOwner,headRepository,headRefName \
    --jq '[.state, .isCrossRepository, .maintainerCanModify, "\(.headRepositoryOwner.login // "")/\(.headRepository.name // "")", .headRefName] | @tsv') ||
    die "can't read PR #$2 of $1"
  IFS=$'\t' read -r pr_state fork can_edit to to_branch <<<"$info"
  [[ $pr_state == OPEN ]] || die "PR #$2 is $(lower "$pr_state")"
  repo_ok "$to" || die "the fork PR #$2 came from is gone"
  branch_ok "$to_branch" || die "unsupported branch name: $to_branch"
  if [[ $fork == true ]]; then
    [[ $can_edit == true || ${to%%/*} == "$(gh api user --jq .login)" ]] ||
      die "${to%%/*} doesn't allow maintainers to push to PR #$2"
  else
    [[ $to_branch != "$head" && $to_branch != main && $to_branch != master ]] || die "won't push to $to_branch"
  fi
}

prepare() {
  host=$1
  local projects=$2 dir=$3 info repo branch sha dirty head base state=new remote range old pr='' to='' to_branch='' theirs target merge
  in_projects() { [[ $1 == "$projects"/* && $1 != *..* && $1 =~ ^[A-Za-z0-9._/@+-]+$ ]]; }
  in_projects "$dir" || die "not in a repo in $projects on $host: $dir"

  # One shared connection, so Touch ID asks once.
  tmp=$(mktemp -d /tmp/rex-remote-pr.XXXXXX)
  local ssh=(ssh -o BatchMode=yes -o ControlMaster=auto -o ControlPersist=60 -o "ControlPath=$tmp/s")
  trap 'ssh -o "ControlPath=$tmp/s" -O exit "$host" 2>/dev/null || true; rm -rf "$tmp"' EXIT

  info=$("${ssh[@]}" "$host" "cd '$dir' && git remote get-url origin && git symbolic-ref --short HEAD &&
    git rev-parse HEAD && git status --porcelain | wc -l && git rev-parse --show-toplevel && {
    b=\$(git symbolic-ref --short HEAD); r=\$(git config \"branch.\$b.pushRemote\" || git config \"branch.\$b.remote\")
    git remote get-url --push \"\$r\" 2>/dev/null || echo \"\$r\"; git config \"branch.\$b.merge\" || echo; }" 2>"$tmp/err") ||
    die "$(cat "$tmp/err")"
  { read -r repo; read -r branch; read -r sha; read -r dirty; read -r dir; read -r target || true; read -r merge || true; } <<<"$info"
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
  pr=$(pr_number "$repo" "$branch" "$target" "$merge") || exit 1
  [[ -n $pr || ($branch != "$head" && $branch != main && $branch != master) ]] || die "won't push to $branch"
  local refs=("+refs/heads/$head:refs/remotes/origin/$head")
  theirs=refs/remotes/origin/$branch
  if [[ -n $pr ]]; then
    state=update theirs=refs/remotes/pull/$pr
    find_pr "$repo" "$pr"
  elif [[ $remote == *"	refs/heads/$branch"* ]]; then
    state=update
    refs+=("+refs/heads/$branch:$theirs")
  fi
  g fetch -q --no-tags "$github" "${refs[@]}"
  if [[ -n $pr ]]; then
    g -c fetch.fsckObjects=true fetch -q --no-tags "git@github.com:$to.git" "+refs/heads/$to_branch:$theirs"
  fi
  GIT_SSH_COMMAND="${ssh[*]}" g -c fetch.fsckObjects=true fetch -q --no-tags "$host:$dir" "+refs/heads/$branch:refs/remote/$branch"
  # An agent may have committed since.
  sha=$(git rev-parse "refs/remote/$branch")

  base=refs/remotes/origin/$head range=$base..$sha
  if [[ $state == update ]]; then
    old=$(git rev-parse "$theirs")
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
  [[ -z $pr ]] || printf '%s\t%s\n' pr "$pr" to "$to" tobranch "$to_branch"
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

push_pr() {
  local repo=$1 pr=$2 to=$3 to_branch=$4 sha=$5 old=${6:-} force=()
  repo_ok "$repo" && repo_ok "$to" && branch_ok "$to_branch" && [[ $pr =~ ^[0-9]+$ && $sha =~ ^[0-9a-f]{40}$ ]] || usage
  if [[ -n $old ]]; then
    [[ $old =~ ^[0-9a-f]{40}$ ]] || usage
    force=("--force-with-lease=refs/heads/$to_branch:$old")
  fi
  use_repo "$repo"
  g push -q ${force[@]+"${force[@]}"} "git@github.com:$to.git" "$sha:refs/heads/$to_branch" >&2
  echo "https://github.com/$repo/pull/$pr"
}

base() {
  repo_ok "$1" && branch_ok "$2" || die "unsupported branch name: $2"
  use_repo "$1"
  g fetch -q --no-tags "$github" "+refs/heads/$2:refs/remotes/origin/$2" || die "can't find the branch $2 on GitHub"
}

create() {
  local repo=$1 branch=$2 back=$3 base=${4:-} code=0
  repo_ok "$repo" && branch_ok "$branch" && branch_ok "${base:-none}" || usage
  use_repo "$repo"
  trap : INT # ctrl+c stops gh, but not the cleanup
  gh pr create --draft -R "$repo" --head "$branch" ${base:+--base "$base"} || code=$?
  # gh exits with 2 when cancelled.
  if ((code != 0 && code != 2)); then read -rp "No PR was created. Press Return to close. " || true; fi
  open "rex://session/$back"
  # Rex keeps a session after its last program exits.
  rex session kill "$(rex "do" -e 'print(rex.session_id)')"
}

usage() { sed -n '4,11s/^#   /  /p' "$0" >&2; exit 2; }
case ${1:-}:$# in
  prepare:4) prepare "${@:2}" ;;
  push:4 | push:5) push "${@:2}" ;;
  push-pr:6 | push-pr:7) push_pr "${@:2}" ;;
  base:3) base "${@:2}" ;;
  create:4 | create:5) create "${@:2}" ;;
  *) usage ;;
esac
