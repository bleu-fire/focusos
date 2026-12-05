# FocusOS Bash Environment (~/.config/focusos/focusos.bashrc)
# Sourced cleanly from ~/.bashrc without overwriting user customizations.
# Design: Two-line sleek minimal prompt synced live with FocusOS theme + colored readline.

# Guard: only run inside interactive Bash
if [ -z "${BASH_VERSION:-}" ]; then
  return 0 2>/dev/null || exit 0
fi

# Add user-local binaries to PATH
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac

export EDITOR="nvim"
export VISUAL="nvim"
export PAGER="less -R"
export VIRTUAL_ENV_DISABLE_PROMPT=1

if [[ -z "${LS_COLORS:-}" ]] && command -v dircolors >/dev/null 2>&1; then
  eval "$(dircolors -b)"
fi

# History & shell tuning
shopt -s histappend checkwinsize autocd cdspell 2>/dev/null || true
HISTSIZE=50000
HISTFILESIZE=50000
HISTCONTROL=ignoreboth:erasedups

# Interactive Readline styling: colored completions, case-insensitive tab, prefix history search
if [[ $- == *i* ]]; then
  bind 'set colored-stats on' 2>/dev/null || true
  bind 'set colored-completion-prefix on' 2>/dev/null || true
  bind 'set completion-ignore-case on' 2>/dev/null || true
  bind 'set show-all-if-ambiguous on' 2>/dev/null || true
  bind 'set mark-symlinked-directories on' 2>/dev/null || true
  bind '"\e[A": history-search-backward' 2>/dev/null || true
  bind '"\e[B": history-search-forward' 2>/dev/null || true
  bind '"\eOA": history-search-backward' 2>/dev/null || true
  bind '"\eOB": history-search-forward' 2>/dev/null || true
  bind '"\e[1;5C": forward-word' 2>/dev/null || true
  bind '"\e[1;5D": backward-word' 2>/dev/null || true
fi

# Convert #RRGGBB hex to Bash PS1 truecolor escape sequence
__focusos_hex_fg() {
  local h="${1#\#}"
  if [[ "${#h}" -ne 6 ]]; then
    printf '%s' '\[\e[39m\]'
    return
  fi
  printf '\\[\\e[38;2;%d;%d;%dm\\]' "0x${h:0:2}" "0x${h:2:2}" "0x${h:4:2}"
}

__focusos_bash_load_theme() {
  local theme_file="${XDG_CONFIG_HOME:-$HOME/.config}/focusos/theme/colors.sh"
  if [[ -r "$theme_file" ]]; then
    # shellcheck disable=SC1090
    source "$theme_file"
  fi

  _fb_bg="${FOCUSOS_BG:-#1E1E2E}"
  _fb_surface="${FOCUSOS_SURFACE:-#313244}"
  _fb_overlay="${FOCUSOS_OVERLAY:-#45475A}"
  _fb_fg="${FOCUSOS_FG:-#CDD6F4}"
  _fb_subtext="${FOCUSOS_SUBTEXT:-#A6ADC8}"
  _fb_accent="${FOCUSOS_ACCENT:-#F9E2AF}"
  _fb_lavender="${FOCUSOS_LAVENDER:-#CBA6F7}"
  _fb_green="${FOCUSOS_GREEN:-#A6E3A1}"
  _fb_red="${FOCUSOS_RED:-#F38BA8}"
  _fb_blue="${FOCUSOS_BLUE:-#89B4FA}"

  if command -v fzf >/dev/null 2>&1; then
    export FZF_DEFAULT_OPTS="--height=40% --layout=reverse --border=rounded --margin=0,1 --prompt='❯ ' --pointer='▸' --marker='✓' --color=bg+:${_fb_surface},bg:${_fb_bg},spinner:${_fb_accent},hl:${_fb_red},fg:${_fb_fg},header:${_fb_red},info:${_fb_lavender},pointer:${_fb_accent},marker:${_fb_green},fg+:${_fb_fg},prompt:${_fb_accent},hl+:${_fb_red},border:${_fb_overlay}"
  fi
}

__focusos_bash_git() {
  local dir="$PWD" found=0
  while [[ -n "$dir" ]]; do
    if [[ -e "$dir/.git" ]]; then
      found=1
      break
    fi
    [[ "$dir" == "/" ]] && break
    dir="${dir%/*}"
    [[ -z "$dir" ]] && dir="/"
  done
  (( found )) || return 0

  local branch="" oid="" ahead=0 behind=0
  local staged=0 unstaged=0 untracked=0 conflicted=0
  local line xy

  while IFS= read -r line; do
    case "$line" in
      "# branch.head "*) branch="${line#\# branch.head }" ;;
      "# branch.oid "*)  oid="${line#\# branch.oid }" ;;
      "# branch.ab "*)
        local ab="${line#\# branch.ab }"
        local a="${ab%% *}" b="${ab##* }"
        ahead="${a#+}"
        behind="${b#-}"
        ;;
      "1 "*|"2 "*)
        xy="${line:2:2}"
        [[ "${xy:0:1}" != "." ]] && (( staged++ ))
        [[ "${xy:1:1}" != "." ]] && (( unstaged++ ))
        ;;
      "u "*) (( conflicted++ )) ;;
      "? "*) (( untracked++ )) ;;
    esac
  done < <(command git --no-optional-locks status --porcelain=v2 --branch 2>/dev/null)

  [[ -z "$branch" ]] && return 0
  if [[ "$branch" == "(detached)" ]]; then
    [[ -n "$oid" && "$oid" != "(initial)" ]] && branch="@${oid:0:7}" || branch="detached"
  fi

  local c_lav c_grn c_acc c_sub c_red c_rst
  c_lav="$(__focusos_hex_fg "$_fb_lavender")"
  c_grn="$(__focusos_hex_fg "$_fb_green")"
  c_acc="$(__focusos_hex_fg "$_fb_accent")"
  c_sub="$(__focusos_hex_fg "$_fb_subtext")"
  c_red="$(__focusos_hex_fg "$_fb_red")"
  c_rst='\[\e[0m\]'

  local out=" ${c_lav} ${branch}${c_rst}"
  local flags=""
  (( conflicted > 0 )) && flags+="${c_red}!${c_rst}"
  (( staged > 0 ))     && flags+="${c_grn}+${c_rst}"
  (( unstaged > 0 ))   && flags+="${c_acc}*${c_rst}"
  (( untracked > 0 ))  && flags+="${c_sub}?${c_rst}"
  [[ -n "$flags" ]] && out+=" ${flags}"

  local ab_str=""
  (( ahead > 0 ))  && ab_str+="${c_grn}↑${ahead}${c_rst}"
  (( behind > 0 )) && ab_str+="${c_red}↓${behind}${c_rst}"
  [[ -n "$ab_str" ]] && out+=" ${ab_str}"

  printf '%s' "$out"
}

_focusos_bash_first_prompt=1

__focusos_prompt() {
  local exit_code=$?
  __focusos_bash_load_theme

  local c_bold='\[\e[1m\]'
  local c_reset='\[\e[0m\]'
  local c_blue c_accent c_lavender c_red c_subtext
  c_blue="$(__focusos_hex_fg "$_fb_blue")"
  c_accent="$(__focusos_hex_fg "$_fb_accent")"
  c_lavender="$(__focusos_hex_fg "$_fb_lavender")"
  c_red="$(__focusos_hex_fg "$_fb_red")"
  c_subtext="$(__focusos_hex_fg "$_fb_subtext")"

  local top=""
  if (( EUID == 0 )); then
    top+="${c_bold}${c_red}\u@\h${c_reset} "
  elif [[ -n "${SSH_CONNECTION:-}" ]]; then
    top+="${c_lavender}\u@\h${c_reset} "
  fi

  top+="${c_bold}${c_blue}\w${c_reset}"
  top+="$(__focusos_bash_git)"

  if [[ -n "${VIRTUAL_ENV:-}" ]]; then
    top+=" ${c_subtext}py:${VIRTUAL_ENV##*/}${c_reset}"
  elif [[ -n "${CONDA_DEFAULT_ENV:-}" && "$CONDA_DEFAULT_ENV" != "base" ]]; then
    top+=" ${c_subtext}conda:${CONDA_DEFAULT_ENV}${c_reset}"
  fi

  local jobs_n
  jobs_n="$(jobs -p | wc -l)"
  if [[ "$jobs_n" -gt 0 ]]; then
    top+=" ${c_lavender}◆ ${jobs_n}${c_reset}"
  fi

  if [[ "$exit_code" -ne 0 ]]; then
    top+=" ${c_red}✗ ${exit_code}${c_reset}"
  fi

  local chevron
  if (( EUID == 0 )); then
    chevron="${c_bold}${c_red}#${c_reset} "
  elif [[ "$exit_code" -ne 0 ]]; then
    chevron="${c_bold}${c_red}❯${c_reset} "
  else
    chevron="${c_bold}${c_accent}❯${c_reset} "
  fi

  local pad=""
  if (( _focusos_bash_first_prompt )); then
    _focusos_bash_first_prompt=0
  else
    pad=$'\n'
  fi

  PS1="${pad}${top}"$'\n'"${chevron}"
}

clear() {
  _focusos_bash_first_prompt=1
  command clear "$@"
}

__focusos_bash_load_theme
PROMPT_COMMAND=__focusos_prompt

# Modern CLI integrations (guarded so nothing breaks if a tool is missing)
if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init bash)"
fi

if command -v fzf >/dev/null 2>&1; then
  if command -v fd >/dev/null 2>&1; then
    export FZF_DEFAULT_COMMAND="fd --type f --hidden --follow --exclude .git"
    export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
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

# Useful aliases (matching FocusOS Zsh)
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
alias audio="focus-audio menu"
alias mic="focus-audio mic"
alias pomo="focus-timer"
alias daily="focus-daily open"
alias todo="focus-daily menu"
alias rec="focus-record"
alias wall="focus-wallpaper"
alias theme="focus-theme"
alias sysinfo="focus-sysinfo"
