# vim: set ft=bash :

# bash history
export HISTCONTROL=ignoredups:erasedups  # no duplicate entries
export HISTSIZE=100000                   # big big history
export HISTFILESIZE=100000               # big big history
shopt -s histappend                      # append to history, don't overwrite it

export BASH_SILENCE_DEPRECATION_WARNING=1
export EDITOR='nvim'

# recursive **/* globbing, like zsh
shopt -s globstar

if [[ $(uname) == Darwin ]]; then
  # homebrew - different setup for Apple Silicon vs. Intel
  if [[ $(uname -m) == 'arm64' ]]; then
    # add `brew` cli itself to PATH
    eval "$(/opt/homebrew/bin/brew shellenv)"
    # add packages to PATH
    export PATH="/opt/homebrew:$PATH"
  else
    # add `brew` cli itself to PATH
    eval "$(/usr/local/bin/brew shellenv)"
    # add packages to PATH
    export PATH="/usr/local/bin:/usr/local/sbin:$PATH"
  fi
  export HOMEBREW_CASK_OPTS="--appdir=/Applications"
  export BREW_PREFIX=`brew --prefix`
  export PNPM_HOME="$HOME/Library/pnpm"
  BASH_COMPLETION="${BREW_PREFIX}/etc/profile.d/bash_completion.sh"

  # Needed for Go development in some Netlify projects
  export CGO_LDFLAGS="-L${BREW_PREFIX}/opt/openssl/lib -L${BREW_PREFIX}/opt/re2/lib"
  export OPENSSL_ROOT_DIR="${BREW_PREFIX}/opt/openssl/lib"
else
  # Shims cover non-interactive shells, where `mise activate` never gets a prompt to hook.
  export PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:$PATH"
  export XDG_RUNTIME_DIR="/run/user/$(id -u)"
  export PNPM_HOME="$HOME/.local/share/pnpm"
  BASH_COMPLETION=/usr/share/bash-completion/bash_completion
fi

eval "$(mise activate bash)"

# Locally installed node module binaries
export PATH="./node_modules/.bin:$PATH"

# pnpm
case ":$PATH:" in
  *":$PNPM_HOME/bin:"*) ;;
  *) export PATH="$PNPM_HOME/bin:$PATH" ;;
esac

# Rust binaries
export PATH="$HOME/.cargo/bin:$PATH"

# uv
export PATH="$HOME/.local/bin:$PATH"

if [ -r "$BASH_COMPLETION" ]; then
  . "$BASH_COMPLETION"
else
  echo "bash-completion not found - skipping!"
fi

# https://starship.rs/
eval "$(starship init bash)"

source ~/.bash_aliases


# gnupg doesn't seem to work on OS X without this
export GPG_TTY=$(tty)

# The next line updates PATH for the Google Cloud SDK.
if [ -f '/Users/serhalp/Downloads/google-cloud-sdk/path.bash.inc' ]; then . '/Users/serhalp/Downloads/google-cloud-sdk/path.bash.inc'; fi

# The next line enables shell command completion for gcloud.
if [ -f '/Users/serhalp/Downloads/google-cloud-sdk/completion.bash.inc' ]; then . '/Users/serhalp/Downloads/google-cloud-sdk/completion.bash.inc'; fi

export GOPRIVATE="github.com/netlify/"
