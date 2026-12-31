# ---- Locale (must come first) ----
# Without a UTF-8 charset the prompt's `$'✖'` below dies with "character
# not in range", which aborts the rest of this file -- no aliases, no update
# functions, no rup. Terminal.app sets LANG; a bare `ssh` often does not.
export LANG="${LANG:-en_US.UTF-8}"

# Keep PATH and fpath free of duplicates. `szh` and `rup` re-source this file,
# and the machine .zshrc's go.zsh and brew shellenv below prepend again each time.
# Flag the scalars too: brew shellenv assigns PATH directly, which skips -U on
# the array alone. -g because `rup` sources this from inside a function, where a
# bare typeset makes new, empty locals: fpath loses zsh's own functions dir and
# compinit fails with "compdump: function definition file not found".
typeset -gU PATH path FPATH fpath

# ---- Homebrew first (so PATH/FPATH are set before completions load) ----
# Cache shellenv output — re-generate only when the brew binary changes. Not in
# Homebrew's own cache folder: `brew cleanup --prune=all` empties that.
_brew_cache="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/brew_shellenv.zsh"
if [ -s "/opt/homebrew/bin/brew" ]; then
  if [[ ! -f "$_brew_cache" || "/opt/homebrew/bin/brew" -nt "$_brew_cache" ]]; then
    mkdir -p "${_brew_cache:h}"
    /opt/homebrew/bin/brew shellenv >|"$_brew_cache"
  fi
  source "$_brew_cache"
fi
unset _brew_cache

# Hide extra homebrew hints
export HOMEBREW_NO_ENV_HINTS=1

# ---- Prompt: bold green path, blue parens, red branch, yellow dirty markers ----
autoload -Uz vcs_info
zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:*' check-for-changes true
zstyle ':vcs_info:git:*' unstagedstr $' \u2716'
zstyle ':vcs_info:git:*' stagedstr ' +'
zstyle ':vcs_info:git:*' formats ' %F{blue}(%f%F{red}%b%F{blue})%f%F{yellow}%u%c%f'
zstyle ':vcs_info:git:*' actionformats ' %F{blue}(%f%F{red}%b|%a%F{blue})%f%F{yellow}%u%c%f'
precmd() {
  vcs_info
  if [[ "$PWD" == "$HOME" ]]; then
    _pdir="~"
  elif [[ "$PWD" == "$HOME/"* ]]; then
    _pdir="${PWD#$HOME/}"
  else
    _pdir="$PWD"
  fi
}
setopt PROMPT_SUBST
PROMPT='%B%F{green}${_pdir}%f%b${vcs_info_msg_0_} '

# ---- Spell correction ----
setopt CORRECT

# ---- sudo escape (ESC ESC prepends sudo to current command) ----
_sudo-command-line() {
  [[ -z $BUFFER ]] && zle up-history
  [[ $BUFFER != sudo\ * ]] && BUFFER="sudo $BUFFER"
  zle end-of-line
}
zle -N _sudo-command-line
bindkey "\e\e" _sudo-command-line

# ---- sudo Touch ID focus (tmux detaches the auth prompt from Terminal, so
# Touch ID won't arm until Terminal is frontmost -- activate it first) ----
# Only inside a local tmux: anywhere else (VS Code's terminal, ssh) this would
# launch or steal focus to Terminal for no reason.
sudo() {
  if [[ "$TERM_PROGRAM" == tmux && -z "$SSH_CONNECTION" ]]; then
    osascript -e 'tell application "Terminal" to activate' >/dev/null 2>&1
  fi
  command sudo "$@"
}

# ---- SSH keys from the Keychain ----
# After a reboot the ssh-agent starts empty. Reload keys whose passphrases are
# saved in the Keychain (setup's sshkey.sh saves them there), so git commit
# signing works without prompting for a passphrase. Skipped on machines with no
# local key (work signs through 1Password's agent, so the system agent is always
# empty there and this would otherwise run on every new shell).
if [[ "$OSTYPE" == darwin* && -n "$SSH_AUTH_SOCK" && -f "$HOME/.ssh/id_ed25519" ]] && ! ssh-add -l >/dev/null 2>&1; then
  ssh-add -q --apple-load-keychain 2>/dev/null
fi

# ---- History (good shared defaults) ----
export HISTFILE="$HOME/.zsh_history"
export HISTSIZE=50000
export SAVEHIST=50000
# SHARE_HISTORY already writes each command as it runs (no need for
# INC_APPEND_HISTORY); EXTENDED_HISTORY records when each command ran.
setopt SHARE_HISTORY
setopt EXTENDED_HISTORY
setopt HIST_IGNORE_DUPS
setopt HIST_VERIFY
setopt HIST_IGNORE_SPACE
setopt HIST_REDUCE_BLANKS

# Search history by the text already typed, like old OMZ behavior
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey "^[[A" up-line-or-beginning-search
bindkey "^[[B" down-line-or-beginning-search
bindkey "${terminfo[kcuu1]}" up-line-or-beginning-search
bindkey "${terminfo[kcud1]}" down-line-or-beginning-search

# ---- Completion niceties ----
# Do the full (slow) compinit at most once a day and trust the cached dump
# otherwise. The glob qualifier has to be in a real glob: inside [[ ]] it's a
# literal string (without EXTENDED_GLOB), which made every shell run the full
# compinit. Touch the dump afterwards, since compinit only rewrites it when the
# set of completion functions changes.
autoload -Uz compinit
_zcompdump_stale=("$HOME"/.zcompdump(N.mh+24))
if ((${#_zcompdump_stale})); then
  compinit && touch "$HOME/.zcompdump"
else
  compinit -C
fi
unset _zcompdump_stale
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'

# ---- Editor ----
export EDITOR="${EDITOR:-vim}"

# ---- ls colors ----
if ls --color=auto /dev/null &>/dev/null; then
  alias ls='ls --color=auto'
else
  export CLICOLOR=1
fi

# ---- Aliases ----
alias szh='echo "Reloading shell..."; source ~/.zshrc'

# ---- Pull and delete local branches whose upstream was deleted ----
# `function` keyword so a previously loaded `gup` alias doesn't expand here on reload.
function gup {
  git fetch --all --prune || return
  git pull --ff-only

  local current branch track
  current="$(git branch --show-current)"
  git for-each-ref --format='%(refname:short) %(upstream:track)' refs/heads |
    while read -r branch track; do
      [[ "$track" == "[gone]" && "$branch" != "$current" ]] && git branch -D "$branch"
    done
}

# ---- Update Homebrew packages and casks ----
update_homebrew() {
  command brew update --quiet
  command brew upgrade -y --quiet
  command brew upgrade -y --cask --greedy --quiet
  bundle_homebrew
  command brew cleanup --prune=all --quiet
}

# ---- Install new Brewfile entries ----
# Setup installs the shared and machine Brewfiles, but an entry added since
# (say, from another machine) would otherwise wait for the next setup run.
# The machine is whichever one ~/.zshrc links to.
bundle_homebrew() {
  local zshrc brewfile
  zshrc="$(readlink "$HOME/.zshrc" 2>/dev/null)" || return 0
  for brewfile in "$HOME/.dotfiles/shared/Brewfile" "${zshrc:h:h}/Brewfile"; do
    [[ -f "$brewfile" ]] || continue
    command brew bundle check --no-upgrade --quiet --file="$brewfile" >/dev/null 2>&1 && continue
    echo "Installing new entries from ${brewfile#$HOME/.dotfiles/}"
    command brew bundle install --no-upgrade --quiet --file="$brewfile" ||
      echo "Some entries in $brewfile failed to install (App Store apps need you signed in)"
    rm -f "$brewfile.lock.json"
  done
}

# ---- Update Mac App Store apps ----
update_app_store() {
  [[ "$OSTYPE" == darwin* ]] || return 0

  if ! command -v mas >/dev/null 2>&1; then
    echo "mas not installed. Skipping Mac App Store updates."
    return 0
  fi

  echo "Updating Mac App Store apps"
  command mas upgrade --accurate || echo "Mac App Store update failed (check App Store sign-in)"
}

# ---- Update repos in ~/Code (depth 2, real) ----
update_repos() {
  setopt localoptions nomonitor nobgnice
  echo "Updating code repositories"
  local CODE_DIR="$HOME/Code"
  [[ -d "$CODE_DIR" ]] || {
    echo "$CODE_DIR does not exist. Skipping repo update."
    return 0
  }

  local gitdirs
  gitdirs=("${(@f)$(find "$CODE_DIR" -maxdepth 2 -type d -name ".git" 2>/dev/null)}")
  [[ ${#gitdirs[@]} -gt 0 ]] || {
    echo "No git repositories found in $CODE_DIR. Skipping repo update."
    return 0
  }

  # The background fetches below share this terminal, so nothing in them may
  # prompt: a dozen git processes waiting on one keyboard each steal keystrokes
  # (e.g. when gh is signed out and git falls back to asking for a username).
  # Fail instead: no terminal or askpass prompts, and SSH only via keys/agent.
  # An empty GIT_ASKPASS also overrides core.askPass and SSH_ASKPASS.
  # local -x: exported to the fetches, gone once this function returns.
  local -x GIT_TERMINAL_PROMPT=0 GIT_ASKPASS= SSH_ASKPASS= GCM_INTERACTIVE=never
  local -x GIT_SSH_COMMAND="ssh -o BatchMode=yes"

  # Say once why GitHub repos will fail, rather than only "error" for each.
  if git config --get-all credential.https://github.com.helper 2>/dev/null | grep -q 'gh auth' &&
    ! command gh auth token >/dev/null 2>&1; then
    print -P -- "  %F{red}GitHub CLI isn't signed in. Run 'gh auth login'; GitHub repos will fail until then.%f"
  fi

  local repo repodir pid
  local -i max_jobs="${UPDATE_REPOS_JOBS:-12}"
  local -a pids=()
  ((max_jobs > 0)) || max_jobs=1

  for repo in "${gitdirs[@]}"; do
    repodir="${repo:h}"

    (
      local current_repo="$repodir"
      local result before after
      local -i changed

      # Skip dirty working trees
      if ! git -C "$current_repo" diff --quiet 2>/dev/null ||
        ! git -C "$current_repo" diff --cached --quiet 2>/dev/null; then
        result="skipped (uncommitted changes)"
      # Fetch with prune — bail gracefully if offline or unreachable
      elif ! git -C "$current_repo" fetch --all --prune --quiet 2>/dev/null; then
        result="%F{red}error updating repo%f"
      # Only pull if an upstream branch is configured
      elif ! git -C "$current_repo" rev-parse --abbrev-ref --symbolic-full-name @{u} &>/dev/null; then
        result="skipped (no upstream configured)"
      else
        before="$(git -C "$current_repo" rev-parse HEAD 2>/dev/null)"
        if git -C "$current_repo" pull --ff-only --quiet 2>/dev/null; then
          after="$(git -C "$current_repo" rev-parse HEAD 2>/dev/null)"
          if [[ "$before" == "$after" ]]; then
            result="%F{yellow}No changes detected%f"
          else
            changed=$(git -C "$current_repo" diff --name-only "$before" "$after" 2>/dev/null | wc -l)
            result="%F{green}[${changed}] files updated%f"
          fi
        else
          result="%F{red}Error updating repo%f"
        fi
      fi

      print -P -- "  -> ${current_repo:t} -- $result"
    ) </dev/null &
    pids+=($!)

    # Wait after each batch to keep network and process usage bounded.
    if ((${#pids[@]} >= max_jobs)); then
      for pid in "${pids[@]}"; do
        wait "$pid"
      done
      pids=()
    fi
  done

  for pid in "${pids[@]}"; do
    wait "$pid"
  done
}

# ---- flo: Find Left Overs ----
# List repos in ~/Code (the same ones update_repos updates) with uncommitted
# work: staged, unstaged, or untracked files.
flo() {
  local code_dir="$HOME/Code" gitdir repo
  local -a changes
  local -i found=0 shown=10

  [[ -d "$code_dir" ]] || {
    echo "$code_dir does not exist."
    return 0
  }

  for gitdir in "$code_dir"/.git(N) "$code_dir"/*/.git(N); do
    repo="${gitdir:h}"
    changes=("${(@f)$(git -C "$repo" status --porcelain 2>/dev/null)}")
    changes=(${changes:#}) # drop the empty element a clean repo leaves
    ((${#changes})) || continue

    ((found++))
    print -P -- "%F{yellow}${repo:t}%f -- ${#changes} uncommitted"
    print -rl -- "    "${^changes[1,shown]}
    ((${#changes} > shown)) && echo "    ... and $((${#changes} - shown)) more"
  done

  ((found)) || echo "No uncommitted work in ${code_dir/#$HOME/~}."
}

# ---- gms: Git Multi Status ----
# One line per repo in the current directory: uncommitted files, commits to push
# and pull on the current branch (as `git status` counts them), and unreleased
# changie entries. Commits on other local branches that aren't on any remote are
# listed separately, so forgotten work shows without looking like the current
# branch's. From inside a repo, reports on that repo and its siblings instead.
# Never fetches, so "to pull" is as of the last fetch.
gms() {
  local dir="$PWD" top repo branch current cfg changes_dir unreleased_dir
  local red="${(%):-%F{red\}}" yellow="${(%):-%F{yellow\}}" green="${(%):-%F{green\}}"
  local blue="${(%):-%F{blue\}}" magenta="${(%):-%F{magenta\}}" off="${(%):-%f}"
  local -a gitdirs files parts others branches
  local -i count width=0

  gitdirs=("$dir"/*/.git(N))
  if ((!${#gitdirs})) && top="$(git rev-parse --show-toplevel 2>/dev/null)"; then
    dir="${top:h}"
    gitdirs=("$dir"/*/.git(N) "$top"/.git(N))
    gitdirs=(${(u)gitdirs}) # the repo itself is only new here if it's hidden
  fi
  ((${#gitdirs})) || {
    echo "No git repositories in ${dir/#$HOME/~}."
    return 0
  }

  for repo in "${gitdirs[@]:h:t}"; do
    ((${#repo} > width)) && width=${#repo}
  done

  for repo in "${gitdirs[@]:h}"; do
    parts=()
    others=()

    if ! files=("${(@f)$(git -C "$repo" status --porcelain 2>/dev/null)}"); then
      print -r -- "${(r:width:)${repo:t}}  ${red}can't read status${off}"
      continue
    fi
    files=(${files:#}) # drop the empty element a clean repo leaves
    ((${#files})) && parts+=("${yellow}${#files} uncommitted${off}")

    if [[ -z "$(git -C "$repo" remote)" ]]; then
      parts+=("${red}no remote${off}")
    else
      branches=("${(@f)$(git -C "$repo" for-each-ref --format='%(refname)' refs/heads)}")
      current="$(git -C "$repo" symbolic-ref --quiet HEAD)" # empty if detached
      # With no upstream, count what isn't on any remote.
      count=$(git -C "$repo" rev-list --count '@{u}..HEAD' 2>/dev/null ||
        git -C "$repo" rev-list --count HEAD --not --remotes 2>/dev/null)
      ((count)) && parts+=("${red}$count to push${off}")
      for branch in ${branches:#}; do
        [[ "$branch" == "$current" ]] && continue
        count=$(git -C "$repo" rev-list --count "$branch" --not --remotes)
        ((count)) && others+=("$count unpushed (${branch#refs/heads/})")
      done
      count=$(git -C "$repo" rev-list --count 'HEAD..@{u}' 2>/dev/null)
      ((count)) && parts+=("${blue}$count to pull${off}")
    fi

    for cfg in "$repo"/.changie.{yaml,yml}(N); do
      changes_dir="$(sed -n "s/^changesDir:[[:space:]]*//p" "$cfg" | tr -d "\"'\r")"
      unreleased_dir="$(sed -n "s/^unreleasedDir:[[:space:]]*//p" "$cfg" | tr -d "\"'\r")"
      files=("$repo/${changes_dir:-.changes}/${unreleased_dir:-unreleased}"/*.(yaml|yml)(N))
      ((${#files})) && parts+=("${magenta}${#files} unreleased${off}")
      break
    done

    ((${#parts})) || parts=("${green}clean${off}")
    ((${#others})) && parts+=("${red}other branches: ${(j:, :)others}${off}")
    print -r -- "${(r:width:)${repo:t}}  ${(j:, :)parts}"
  done
}

# ---- Update dotfiles ----
update_dotfiles() {
  echo "Updating dotfiles"
  local DOT="$HOME/.dotfiles"
  [[ -d "$DOT/.git" ]] || {
    echo "$DOT is not a git repo. Skipping."
    return 0
  }

  pushd "$DOT" >/dev/null || return 0
  gup
  popd >/dev/null

  szh
}

# ---- Local overrides ----
[ -f ~/.local.zsh ] && source ~/.local.zsh

# ---- Daily runner (runs once per day) ----
rup() {
  [[ $(typeset -f update_repos) ]] && update_repos
  [[ $(typeset -f update_dotfiles) ]] && update_dotfiles

  local stamp="${XDG_CACHE_HOME:-$HOME}/.rup.last"
  mkdir -p "${stamp:h}"

  local today="$(date +%Y-%m-%d)"
  if [[ -f "$stamp" ]] && [[ "$(cat "$stamp")" == "$today" ]]; then
    return 0
  fi
  print -r -- "$today" >|"$stamp"

  [[ $(typeset -f update_app_store) ]] && update_app_store
  [[ $(typeset -f update_homebrew) ]] && update_homebrew
}
