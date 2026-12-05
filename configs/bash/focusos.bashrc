# FocusOS Bash Environment (~/.config/focusos/focusos.bashrc)
# Sourced cleanly from ~/.bashrc without overwriting user customizations

# Add user-local binaries to PATH
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac

export EDITOR="nvim"
export VISUAL="nvim"

# Load active FocusOS color variables if present
[[ -r "$HOME/.config/focusos/theme/colors.sh" ]] && source "$HOME/.config/focusos/theme/colors.sh"

# History tuning
shopt -s histappend checkwinsize
HISTSIZE=10000
HISTFILESIZE=20000
HISTCONTROL=ignoreboth:erasedups

# Clean, fast prompt with Git branch indicator (Catppuccin Mocha + Warm Yellow)
__focusos_git_branch() {
  local branch
  branch="$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null)" || return 0
  printf ' (%s)' "$branch"
}

__focusos_prompt() {
  local exit_code=$?
  local c_yellow='\[\e[38;2;249;226;175m\]'
  local c_lavender='\[\e[38;2;203;166;247m\]'
  local c_green='\[\e[38;2;166;227;161m\]'
  local c_red='\[\e[38;2;243;139;168m\]'
  local c_reset='\[\e[0m\]'
  local indicator="${c_yellow}❯${c_reset}"
  [[ $exit_code -ne 0 ]] && indicator="${c_red}❯${c_reset}"
  PS1="${c_lavender}\u@\h${c_reset} ${c_green}\w${c_reset}${c_yellow}\$(__focusos_git_branch)${c_reset} ${indicator} "
}
PROMPT_COMMAND=__focusos_prompt

# Modern CLI integrations (guarded so nothing breaks if a tool is missing)
if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init bash)"
fi

if command -v fzf >/dev/null 2>&1; then
  export FZF_DEFAULT_OPTS="--color=bg+:#313244,bg:#1E1E2E,spinner:#F9E2AF,hl:#F38BA8,fg:#CDD6F4,header:#F38BA8,info:#CBA6F7,pointer:#F9E2AF,marker:#A6E3A1,fg+:#CDD6F4,prompt:#F9E2AF,hl+:#F38BA8"
  if command -v fd >/dev/null 2>&1; then
    export FZF_DEFAULT_COMMAND="fd --type f --hidden --follow --exclude .git"
  fi
fi

# Yazi directory-change wrapper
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

# Useful aliases
alias v="nvim"
alias ll="ls -alFh --color=auto"
alias la="ls -A --color=auto"
alias gs="git status -sb"
alias gd="git diff"
alias gl="git log --oneline -n 15"
alias grep="grep --color=auto"
alias top="btop"
alias music="rmpc"
alias pomo="focus-timer"
alias sysinfo="focus-sysinfo"
