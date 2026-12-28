alias g="git"
alias n="npm"
alias p="pnpm"
alias y="yarn"
alias wm="workmux"

# bash-completion@2 loads git's completion lazily on first Tab-press, so
# force it now to make __git_complete available for the "g" alias below.
if ! declare -F __git_complete >/dev/null; then
  if [[ $(uname) == Darwin ]]; then
    source "${BREW_PREFIX}/etc/bash_completion.d/git-completion.bash"
  else
    source /usr/share/bash-completion/completions/git
  fi
fi
__git_complete g __git_main

alias ag="ag --hidden"
alias agnt="ag --ignore='*test*' --ignore='*unit*' --ignore='*spec*' --ignore='*e2e*' --ignore='*factory*'"

# Open the current branch's PR if there is one (any state), otherwise create a draft.
function pr() {
  local push branch url
  push=$(git remote get-url --push origin) || return
  # On an exe.dev VM, GitHub writes go through a proxy that gh can't match to the repo itself.
  if [[ $push == https://github.int.exe.xyz/* ]]; then
    # gh hides the approval link when access is denied; git prints it.
    git ls-remote -q "$push" HEAD >/dev/null || return
    local -x GH_HOST=github.int.exe.xyz GH_REPO=${push#https://}
    GH_REPO=${GH_REPO%.git}
    branch=$(git branch --show-current)
    if url=$(gh pr view "$branch" --json url --jq .url 2>/dev/null); then
      echo "$url" # `rex open` would need Remote Control
    else
      git push -u origin "$branch" && gh pr create --draft --head "$branch" "$@"
    fi
    return
  fi

  if gh pr view --json number >/dev/null 2>&1; then
    gh pr view --web
  else
    gh pr create --draft "$@"
  fi
}

alias yesand="(test \$? -eq 0) &&"

function qq() {
  local prompt="$1"
  shift
  claude -p "$prompt" "$@" | glow
}
alias wherewasi="qq 'describe the unstaged and/or uncommitted changes in my working tree'"

# Secrets, managed with 1Password CLI (`op`)
alias with-secrets='op run --env-file=$HOME/.env.op --'
