# FocusOS Zsh Environment (~/.config/focusos/focusos.zshrc)
# Sourced cleanly from ~/.zshrc without overwriting user customizations.
# Cross-distro: Arch/Manjaro, Debian/Ubuntu, Fedora.

# --- PATH & Core Environment ---
typeset -U path PATH
path=("$HOME/.local/bin" $path)
export PATH

export EDITOR="nvim"
export VISUAL="nvim"
export PAGER="less -R"

# Load active FocusOS dynamic theme palette if present
[[ -r "$HOME/.config/focusos/theme/colors.sh" ]] && source "$HOME/.config/focusos/theme/colors.sh"

# --- Shell Options ---
setopt AUTO_CD
setopt AUTO_PUSHD
setopt PUSHD_IGNORE_DUPS
setopt INTERACTIVE_COMMENTS
setopt NO_BEEP
setopt PROMPT_SUBST

# --- History ---
HISTFILE="${HOME}/.zsh_history"
HISTSIZE=50000
SAVEHIST=50000
setopt EXTENDED_HISTORY
setopt SHARE_HISTORY
setopt APPEND_HISTORY
setopt INC_APPEND_HISTORY
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_ALL_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_FIND_NO_DUPS
setopt HIST_REDUCE_BLANKS

# --- Completion System (cached for fast startup) ---
mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
autoload -Uz compinit
_focusos_zcompdump="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompdump"
if [[ -n ${_focusos_zcompdump}(#qN.mh+24) ]]; then
  compinit -d "$_focusos_zcompdump"
else
  compinit -C -d "$_focusos_zcompdump"
fi
unset _focusos_zcompdump

zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' group-name ''
zstyle ':completion:*:descriptions' format '%F{yellow}-- %d --%f'

# --- Keybindings ---
bindkey -e
bindkey '^[[1;5C' forward-word      # Ctrl+Right
bindkey '^[[1;5D' backward-word     # Ctrl+Left
bindkey '^[[H'    beginning-of-line # Home
bindkey '^[[F'    end-of-line       # End
bindkey '^[[3~'   delete-char       # Delete
bindkey '^[[Z'    reverse-menu-complete # Shift+Tab

# --- Fast Git-Aware Prompt (Synced with FocusOS Theme) ---
autoload -Uz vcs_info
zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:git:*' check-for-changes true
zstyle ':vcs_info:git:*' unstagedstr '*'
zstyle ':vcs_info:git:*' stagedstr '+'
zstyle ':vcs_info:git:*' formats ' (%b%u%c)'
zstyle ':vcs_info:git:*' actionformats ' (%b|%a%u%c)'

precmd() {
  vcs_info
}

_f_accent="${FOCUSOS_ACCENT:-#F9E2AF}"
_f_lavender="${FOCUSOS_LAVENDER:-#CBA6F7}"
_f_green="${FOCUSOS_GREEN:-#A6E3A1}"
_f_red="${FOCUSOS_RED:-#F38BA8}"
_f_subtext="${FOCUSOS_SUBTEXT:-#A6ADC8}"

PROMPT="%F{${_f_lavender}}%n@%m%f %F{${_f_green}}%~%f%F{${_f_accent}}\${vcs_info_msg_0_}%f %(?.%F{${_f_accent}}❯%f.%F{${_f_red}}❯%f) "
RPROMPT="%F{${_f_subtext}}%*%f"

# --- Modern CLI Integrations ---
if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh)"
fi

if command -v fzf >/dev/null 2>&1; then
  export FZF_DEFAULT_OPTS="--color=bg+:${FOCUSOS_SURFACE:-#313244},bg:${FOCUSOS_BG:-#1E1E2E},spinner:${_f_accent},hl:${_f_red},fg:${FOCUSOS_FG:-#CDD6F4},header:${_f_red},info:${_f_lavender},pointer:${_f_accent},marker:${_f_green},fg+:${FOCUSOS_FG:-#CDD6F4},prompt:${_f_accent},hl+:${_f_red}"
  if command -v fd >/dev/null 2>&1; then
    export FZF_DEFAULT_COMMAND="fd --type f --hidden --follow --exclude .git"
    export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
  fi
  if fzf --zsh >/dev/null 2>&1; then
    source <(fzf --zsh)
  else
    for _fzf_script in \
      /usr/share/fzf/key-bindings.zsh \
      /usr/share/fzf/completion.zsh \
      /usr/share/doc/fzf/examples/key-bindings.zsh \
      /usr/share/doc/fzf/examples/completion.zsh; do
      [[ -r "$_fzf_script" ]] && source "$_fzf_script"
    done
    unset _fzf_script
  fi
fi

# --- Yazi Directory-Change Wrapper ---
if command -v yazi >/dev/null 2>&1; then
  y() {
    local tmp cwd
    tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
    yazi "$@" --cwd-file="$tmp"
    if cwd="$(cat -- "$tmp")" && [[ -n "$cwd" && "$cwd" != "$PWD" ]]; then
      builtin cd -- "$cwd" || return
    fi
    rm -f -- "$tmp"
  }
fi

# --- Cross-Distro Native Zsh Plugins (Arch / Debian / Fedora) ---
_focusos_source_first() {
  local f
  for f in "$@"; do
    if [[ -r "$f" ]]; then
      source "$f"
      return 0
    fi
  done
  return 1
}

_focusos_source_first \
  /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh \
  /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh && \
  ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=${_f_subtext}"

if _focusos_source_first \
  /usr/share/zsh/plugins/zsh-history-substring-search/zsh-history-substring-search.zsh \
  /usr/share/zsh-history-substring-search/zsh-history-substring-search.zsh; then
  bindkey '^[[A' history-substring-search-up
  bindkey '^[[B' history-substring-search-down
  bindkey '^[OA' history-substring-search-up
  bindkey '^[OB' history-substring-search-down
fi

# Must be sourced last
_focusos_source_first \
  /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
  /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

unset -f _focusos_source_first

# --- Useful Aliases ---
alias v="nvim"
alias ll="ls -alFh --color=auto"
alias la="ls -A --color=auto"
alias cls="clear"
alias ..="cd .."
alias ...="cd ../.."
alias gs="git status -sb"
alias gd="git diff"
alias gl="git log --oneline -n 15"
alias gp="git push"
alias gc="git commit"
alias grep="grep --color=auto"
alias top="btop"
alias music="rmpc"
alias pomo="focus-timer"
alias daily="focus-daily open"
alias todo="focus-daily menu"
alias rec="focus-record"
alias wall="focus-wallpaper"
alias theme="focus-theme"
alias sysinfo="focus-sysinfo"
