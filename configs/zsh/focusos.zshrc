# FocusOS Zsh Environment (~/.config/focusos/focusos.zshrc)
# Sourced cleanly from ~/.zshrc without overwriting user customizations.
# Cross-distro: Arch/Manjaro, Debian/Ubuntu, Fedora.
# Design: Two-line sleek minimal prompt, live FocusOS theme sync, themed highlighting.

# Guard: silently exit if accidentally sourced from Bash/sh instead of Zsh
if [ -z "${ZSH_VERSION:-}" ]; then
  return 0 2>/dev/null || exit 0
fi

# --- PATH & Core Environment ---
typeset -U path PATH
path=("$HOME/.local/bin" $path)
export PATH

export EDITOR="nvim"
export VISUAL="nvim"
export PAGER="less -R"
export VIRTUAL_ENV_DISABLE_PROMPT=1

if [[ -z "${LS_COLORS:-}" ]] && command -v dircolors >/dev/null 2>&1; then
  eval "$(dircolors -b)"
fi

# --- Zsh Modules & Hooks ---
autoload -Uz add-zsh-hook
zmodload zsh/datetime 2>/dev/null || true
zmodload -F zsh/stat b:zstat 2>/dev/null || true

# --- Shell Options ---
setopt AUTO_CD
setopt AUTO_PUSHD
setopt PUSHD_IGNORE_DUPS
setopt INTERACTIVE_COMMENTS
setopt NO_BEEP
setopt PROMPT_SUBST
setopt TRANSIENT_RPROMPT

# --- History ---
HISTFILE="${HOME}/.zsh_history"
HISTSIZE=50000
SAVEHIST=50000
setopt EXTENDED_HISTORY
setopt SHARE_HISTORY
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_ALL_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_FIND_NO_DUPS
setopt HIST_REDUCE_BLANKS

# --- Completion System (properly cached for fast startup) ---
_focusos_cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
mkdir -p "$_focusos_cache_dir"
_focusos_zcompdump="${_focusos_cache_dir}/zcompdump"
autoload -Uz compinit
_focusos_comp_refresh=1
if [[ -f "$_focusos_zcompdump" ]] && (( $+builtins[zstat] )); then
  typeset -A _focusos_zst
  if zstat -H _focusos_zst "$_focusos_zcompdump" 2>/dev/null; then
    (( EPOCHSECONDS - _focusos_zst[mtime] < 86400 )) && _focusos_comp_refresh=0
  fi
  unset _focusos_zst
fi
if (( _focusos_comp_refresh )); then
  compinit -d "$_focusos_zcompdump"
else
  compinit -C -d "$_focusos_zcompdump"
fi
unset _focusos_cache_dir _focusos_zcompdump _focusos_comp_refresh

zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' group-name ''
zstyle ':completion:*' squeeze-slashes true

# --- Keybindings ---
bindkey -e
bindkey '^[[1;5C' forward-word          # Ctrl+Right
bindkey '^[[1;5D' backward-word         # Ctrl+Left
bindkey '^[[H'    beginning-of-line     # Home
bindkey '^[[F'    end-of-line           # End
bindkey '^[OH'    beginning-of-line     # Home (application mode)
bindkey '^[OF'    end-of-line           # End (application mode)
bindkey '^[[1~'   beginning-of-line     # Home (tmux/vt)
bindkey '^[[4~'   end-of-line           # End (tmux/vt)
bindkey '^[[3~'   delete-char           # Delete
bindkey '^[[Z'    reverse-menu-complete # Shift+Tab

# --- FocusOS Dynamic Theme Palette Engine ---
typeset -g _focusos_theme_file="${XDG_CONFIG_HOME:-$HOME/.config}/focusos/theme/colors.sh"
typeset -g _focusos_theme_mtime=""

# Pure-zsh RGB hex midpoint helper (for balanced autosuggestion ghost text)
_focusos_hex_mid() {
  local h1="${1#\#}" h2="${2#\#}"
  if (( ${#h1} != 6 || ${#h2} != 6 )); then
    REPLY="#6C7086"
    return
  fi
  local r=$(( (16#${h1[1,2]} + 16#${h2[1,2]}) / 2 ))
  local g=$(( (16#${h1[3,4]} + 16#${h2[3,4]}) / 2 ))
  local b=$(( (16#${h1[5,6]} + 16#${h2[5,6]}) / 2 ))
  printf -v REPLY '#%02X%02X%02X' "$r" "$g" "$b"
}

_focusos_apply_theme_styles() {
  # Ghost text for zsh-autosuggestions (clearly muted, always legible)
  ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=${_f_muted}"

  # Completion UI descriptions & messages
  zstyle ':completion:*:descriptions' format "%F{${_f_accent}}── %d ──%f"
  zstyle ':completion:*:warnings'     format "%F{${_f_red}}── no matches ──%f"
  zstyle ':completion:*:messages'     format "%F{${_f_lavender}}── %d ──%f"

  # FZF colors & clean FocusOS layout
  if command -v fzf >/dev/null 2>&1; then
    export FZF_DEFAULT_OPTS="--height=40% --layout=reverse --border=rounded --margin=0,1 --prompt='❯ ' --pointer='▸' --marker='✓' --color=bg+:${_f_surface},bg:${_f_bg},spinner:${_f_accent},hl:${_f_red},fg:${_f_fg},header:${_f_red},info:${_f_lavender},pointer:${_f_accent},marker:${_f_green},fg+:${_f_fg},prompt:${_f_accent},hl+:${_f_red},border:${_f_overlay}"
  fi

  # Theme zsh-syntax-highlighting to match the active FocusOS palette
  if (( $+parameters[ZSH_HIGHLIGHT_STYLES] )); then
    ZSH_HIGHLIGHT_STYLES[default]="fg=${_f_fg}"
    ZSH_HIGHLIGHT_STYLES[unknown-token]="fg=${_f_red},bold"
    ZSH_HIGHLIGHT_STYLES[reserved-word]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[suffix-alias]="fg=${_f_green},underline"
    ZSH_HIGHLIGHT_STYLES[global-alias]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[precommand]="fg=${_f_green},underline"
    ZSH_HIGHLIGHT_STYLES[commandseparator]="fg=${_f_accent}"
    ZSH_HIGHLIGHT_STYLES[autodirectory]="fg=${_f_blue},underline"
    ZSH_HIGHLIGHT_STYLES[path]="fg=${_f_fg},underline"
    ZSH_HIGHLIGHT_STYLES[globbing]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[history-expansion]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[command-substitution-delimiter]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[process-substitution-delimiter]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[single-hyphen-option]="fg=${_f_blue}"
    ZSH_HIGHLIGHT_STYLES[double-hyphen-option]="fg=${_f_blue}"
    ZSH_HIGHLIGHT_STYLES[back-quoted-argument]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[back-quoted-argument-delimiter]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[single-quoted-argument]="fg=${_f_accent}"
    ZSH_HIGHLIGHT_STYLES[double-quoted-argument]="fg=${_f_accent}"
    ZSH_HIGHLIGHT_STYLES[dollar-quoted-argument]="fg=${_f_accent}"
    ZSH_HIGHLIGHT_STYLES[rc-quote]="fg=${_f_accent}"
    ZSH_HIGHLIGHT_STYLES[dollar-double-quoted-argument]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[back-double-quoted-argument]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[back-dollar-quoted-argument]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[assign]="fg=${_f_fg}"
    ZSH_HIGHLIGHT_STYLES[redirection]="fg=${_f_accent}"
    ZSH_HIGHLIGHT_STYLES[comment]="fg=${_f_muted},italic"
    ZSH_HIGHLIGHT_STYLES[arg0]="fg=${_f_green}"
    ZSH_HIGHLIGHT_STYLES[bracket-error]="fg=${_f_red},bold"
    ZSH_HIGHLIGHT_STYLES[bracket-level-1]="fg=${_f_blue}"
    ZSH_HIGHLIGHT_STYLES[bracket-level-2]="fg=${_f_green}"
    ZSH_HIGHLIGHT_STYLES[bracket-level-3]="fg=${_f_lavender}"
    ZSH_HIGHLIGHT_STYLES[bracket-level-4]="fg=${_f_accent}"
  fi
}

_focusos_load_theme() {
  local force="${1:-0}"
  local mtime=""

  if [[ -r "$_focusos_theme_file" ]]; then
    if (( $+builtins[zstat] )); then
      typeset -A _st
      zstat -H _st "$_focusos_theme_file" 2>/dev/null && mtime="${_st[mtime]}"
      unset _st
    else
      mtime="static"
    fi
    if [[ "$force" == "0" && -n "$mtime" && "$mtime" == "$_focusos_theme_mtime" ]]; then
      return 0
    fi
    source "$_focusos_theme_file"
    _focusos_theme_mtime="$mtime"
  elif [[ "$force" == "0" && -n "$_focusos_theme_mtime" ]]; then
    return 0
  else
    _focusos_theme_mtime="default"
  fi

  _f_bg="${FOCUSOS_BG:-#1E1E2E}"
  _f_surface="${FOCUSOS_SURFACE:-#313244}"
  _f_overlay="${FOCUSOS_OVERLAY:-#45475A}"
  _f_fg="${FOCUSOS_FG:-#CDD6F4}"
  _f_subtext="${FOCUSOS_SUBTEXT:-#A6ADC8}"
  _f_accent="${FOCUSOS_ACCENT:-#F9E2AF}"
  _f_lavender="${FOCUSOS_LAVENDER:-#CBA6F7}"
  _f_green="${FOCUSOS_GREEN:-#A6E3A1}"
  _f_red="${FOCUSOS_RED:-#F38BA8}"
  _f_blue="${FOCUSOS_BLUE:-#89B4FA}"

  local REPLY
  _focusos_hex_mid "$_f_overlay" "$_f_subtext"
  _f_muted="$REPLY"

  _focusos_apply_theme_styles
}

# --- Two-Line Sleek Minimal Prompt (Synced with FocusOS Theme) ---
typeset -g _focusos_first_prompt=1
typeset -g _focusos_cmd_start=""

# Fast zero-fork check for git repository root
_focusos_find_git_dir() {
  local dir="$PWD"
  while [[ -n "$dir" ]]; do
    if [[ -e "$dir/.git" ]]; then
      REPLY="$dir/.git"
      return 0
    fi
    [[ "$dir" == "/" ]] && break
    dir="${dir:h}"
  done
  return 1
}

# Fast Git status segment (branch, action, staged/dirty/untracked/ahead/behind)
_focusos_git_segment() {
  REPLY=""
  _focusos_find_git_dir || return 0
  local git_entry="$REPLY"
  REPLY=""
  local git_dir="$git_entry"
  if [[ -f "$git_entry" ]]; then
    local line
    IFS= read -r line < "$git_entry"
    if [[ "$line" == gitdir:\ * ]]; then
      git_dir="${line#gitdir: }"
      [[ "$git_dir" != /* ]] && git_dir="${git_entry:h}/${git_dir}"
    fi
  fi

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
        xy="${line[3,4]}"
        [[ "${xy[1]}" != "." ]] && (( staged++ ))
        [[ "${xy[2]}" != "." ]] && (( unstaged++ ))
        ;;
      "u "*) (( conflicted++ )) ;;
      "? "*) (( untracked++ )) ;;
    esac
  done < <(command git --no-optional-locks status --porcelain=v2 --branch 2>/dev/null)

  [[ -z "$branch" ]] && return 0

  if [[ "$branch" == "(detached)" ]]; then
    if [[ -n "$oid" && "$oid" != "(initial)" ]]; then
      branch="@${oid[1,7]}"
    else
      branch="detached"
    fi
  fi

  # Detect active rebase / merge / cherry-pick / bisect
  local action=""
  if [[ -d "$git_dir/rebase-merge" || -d "$git_dir/rebase-apply" ]]; then
    action="rebase"
  elif [[ -f "$git_dir/MERGE_HEAD" ]]; then
    action="merge"
  elif [[ -f "$git_dir/CHERRY_PICK_HEAD" ]]; then
    action="cherry-pick"
  elif [[ -f "$git_dir/BISECT_LOG" ]]; then
    action="bisect"
  fi

  # Escape any '%' in branch names so zsh prompt expansion stays safe
  branch="${branch//\%/%%}"

  local out=" %F{${_f_lavender}} ${branch}%f"
  [[ -n "$action" ]] && out+=" %F{${_f_red}}[${action}]%f"

  local flags=""
  (( conflicted > 0 )) && flags+="%F{${_f_red}}!%f"
  (( staged > 0 ))     && flags+="%F{${_f_green}}+%f"
  (( unstaged > 0 ))   && flags+="%F{${_f_accent}}*%f"
  (( untracked > 0 ))  && flags+="%F{${_f_subtext}}?%f"
  [[ -n "$flags" ]] && out+=" ${flags}"

  local ab_str=""
  (( ahead > 0 ))  && ab_str+="%F{${_f_green}}↑${ahead}%f"
  (( behind > 0 )) && ab_str+="%F{${_f_red}}↓${behind}%f"
  [[ -n "$ab_str" ]] && out+=" ${ab_str}"

  REPLY="$out"
}

_focusos_preexec() {
  _focusos_cmd_start="${EPOCHREALTIME:-}"
  # Update terminal window title with running command
  case "${TERM:-}" in
    xterm*|rxvt*|screen*|tmux*|alacritty*|wezterm*)
      local cmd="${1%%$'\n'*}"
      print -Pn "\e]2;${cmd[1,40]:q} — %1~\a" 2>/dev/null || true
      ;;
  esac
}

_focusos_precmd() {
  local last_status=$?

  # Hot-reload FocusOS palette if focus-theme updated colors.sh
  _focusos_load_theme 0

  # Update terminal window title with current directory
  case "${TERM:-}" in
    xterm*|rxvt*|screen*|tmux*|alacritty*|wezterm*)
      print -Pn "\e]2;%~\a" 2>/dev/null || true
      ;;
  esac

  # Command duration (only displayed if >= 2s)
  local dur_seg=""
  if [[ -n "$_focusos_cmd_start" && -n "${EPOCHREALTIME:-}" ]]; then
    local -F elapsed=$(( EPOCHREALTIME - _focusos_cmd_start ))
    if (( elapsed >= 2.0 )); then
      local -i secs=$(( ${elapsed%.*} ))
      if (( secs >= 3600 )); then
        dur_seg=" %F{${_f_subtext}}$(( secs / 3600 ))h$(( (secs % 3600) / 60 ))m%f"
      elif (( secs >= 60 )); then
        dur_seg=" %F{${_f_subtext}}$(( secs / 60 ))m$(( secs % 60 ))s%f"
      else
        local tenths
        printf -v tenths '%.1f' "$elapsed"
        dur_seg=" %F{${_f_subtext}}${tenths}s%f"
      fi
    fi
  fi
  _focusos_cmd_start=""

  # Top line: optional SSH/root context + directory + git + venv + jobs + duration + exit code
  local top=""

  if (( EUID == 0 )); then
    top+="%B%F{${_f_red}}%n@%m%f%b "
  elif [[ -n "${SSH_CONNECTION:-}" ]]; then
    top+="%F{${_f_lavender}}%n@%m%f "
  fi

  # Smart directory display (keeps deep paths compact: ~/…/a/b/c)
  top+="%B%F{${_f_blue}}%(5~|%-1~/…/%3~|%~)%f%b"

  local REPLY=""
  _focusos_git_segment
  top+="$REPLY"

  # Python virtualenv / Conda
  if [[ -n "${VIRTUAL_ENV:-}" ]]; then
    top+=" %F{${_f_subtext}}py:${VIRTUAL_ENV:t}%f"
  elif [[ -n "${CONDA_DEFAULT_ENV:-}" && "$CONDA_DEFAULT_ENV" != "base" ]]; then
    top+=" %F{${_f_subtext}}conda:${CONDA_DEFAULT_ENV}%f"
  fi

  # Background jobs
  top+="%(1j. %F{${_f_lavender}}◆ %j%f.)"

  # Duration
  top+="$dur_seg"

  # Exit status badge on failure
  if (( last_status != 0 )); then
    top+=" %F{${_f_red}}✗ ${last_status}%f"
  fi

  # Bottom line: clean prompt chevron (warm accent on success, red on failure)
  local chevron
  if (( EUID == 0 )); then
    chevron="%B%F{${_f_red}}#%f%b "
  elif (( last_status != 0 )); then
    chevron="%B%F{${_f_red}}❯%f%b "
  else
    chevron="%B%F{${_f_accent}}❯%f%b "
  fi

  # Subtle single blank line between commands, never on initial prompt or after clear
  local pad=""
  if (( _focusos_first_prompt )); then
    _focusos_first_prompt=0
  else
    pad=$'\n'
  fi

  PROMPT="${pad}${top}"$'\n'"${chevron}"
  RPROMPT=""
}

add-zsh-hook preexec _focusos_preexec
add-zsh-hook precmd  _focusos_precmd

# Keep freshly cleared screen crisp at line 1 (no extra blank line)
_focusos_clear_screen() {
  _focusos_first_prompt=1
  zle clear-screen
}
zle -N _focusos_clear_screen
bindkey '^L' _focusos_clear_screen

clear() {
  _focusos_first_prompt=1
  command clear "$@"
}

# Initial theme load (before plugins & FZF)
_focusos_load_theme 1

# --- Modern CLI Integrations ---
if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh)"
fi

if command -v fzf >/dev/null 2>&1; then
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

_focusos_plugin_dir="${XDG_CONFIG_HOME:-$HOME/.config}/focusos/zsh-plugins"

_focusos_source_first \
  /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh \
  /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh \
  "${_focusos_plugin_dir}/zsh-autosuggestions/zsh-autosuggestions.zsh"

if _focusos_source_first \
  /usr/share/zsh/plugins/zsh-history-substring-search/zsh-history-substring-search.zsh \
  /usr/share/zsh-history-substring-search/zsh-history-substring-search.zsh \
  "${_focusos_plugin_dir}/zsh-history-substring-search/zsh-history-substring-search.zsh"; then
  bindkey '^[[A' history-substring-search-up
  bindkey '^[[B' history-substring-search-down
  bindkey '^[OA' history-substring-search-up
  bindkey '^[OB' history-substring-search-down
else
  # Native Zsh prefix-filtered history search (Debian/Fedora fallback)
  autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
  zle -N up-line-or-beginning-search
  zle -N down-line-or-beginning-search
  bindkey '^[[A' up-line-or-beginning-search
  bindkey '^[[B' down-line-or-beginning-search
  bindkey '^[OA' up-line-or-beginning-search
  bindkey '^[OB' down-line-or-beginning-search
fi

# Must be sourced last, then apply FocusOS syntax-highlighting palette
if _focusos_source_first \
  /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
  /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
  "${_focusos_plugin_dir}/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"; then
  _focusos_apply_theme_styles
fi

unset _focusos_plugin_dir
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
alias audio="focus-audio menu"
alias mic="focus-audio mic"
alias pomo="focus-timer"
alias daily="focus-daily open"
alias todo="focus-daily menu"
alias rec="focus-record"
alias wall="focus-wallpaper"
alias theme="focus-theme"
alias sysinfo="focus-sysinfo"
