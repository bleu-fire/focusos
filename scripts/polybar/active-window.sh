#!/usr/bin/env bash
# Polybar Active Window Module — Clean App Name + Nerd Font Icon (event-driven)
# Displays only the matching icon + clean app name (no long browser tabs/paths).

set -uo pipefail

FOCUSOS_CONFIG_DIR="${FOCUSOS_CONFIG_DIR:-$HOME/.config}"
ACCENT="#F9E2AF"
if [[ -f "$FOCUSOS_CONFIG_DIR/focusos/theme/colors.sh" ]]; then
  # shellcheck disable=SC1091
  source "$FOCUSOS_CONFIG_DIR/focusos/theme/colors.sh"
  ACCENT="${FOCUSOS_ACCENT:-$ACCENT}"
fi

format_window() {
  local wid="$1"
  if [[ -z "$wid" || "$wid" == "0x0" || "$wid" == "0x00000000" ]]; then
    printf '\n'
    return
  fi

  local wm_class wm_name cls_raw cls_low name_low icon label
  wm_class="$(xprop -id "$wid" WM_CLASS 2>/dev/null || true)"
  wm_name="$(xprop -id "$wid" _NET_WM_NAME 2>/dev/null || true)"
  [[ -z "$wm_name" || "$wm_name" == *"not found"* ]] && wm_name="$(xprop -id "$wid" WM_NAME 2>/dev/null || true)"

  # Extract second quoted token from WM_CLASS ("instance", "Class")
  cls_raw="$(printf '%s' "$wm_class" | awk -F'"' '{if (NF>=4) print $4; else if (NF>=2) print $2}')"
  if [[ -z "$cls_raw" ]]; then
    printf '\n'
    return
  fi

  cls_low="${cls_raw,,}"
  name_low="${wm_name,,}"

  icon=""
  label="$cls_raw"

  case "$cls_low" in
    *firefox*|navigator)
      icon="󰈹"; label="Firefox" ;;
    *librewolf*)
      icon="󰈹"; label="LibreWolf" ;;
    *brave*)
      icon="󰖟"; label="Brave" ;;
    *chromium*)
      icon=""; label="Chromium" ;;
    *chrome*)
      icon=""; label="Chrome" ;;
    *antigravity*|*agy*)
      icon="󰚩"; label="Antigravity" ;;
    *code*|*vscodium*)
      icon="󰨞"; label="VS Code" ;;
    *neovide*)
      icon=""; label="Neovide" ;;
    *obsidian*)
      icon="󱓧"; label="Obsidian" ;;
    *kitty*|*alacritty*|*wezterm*|*foot*|*urxvt*|*xterm*)
      if [[ "$name_low" == *"agy"* || "$name_low" == *"antigravity"* ]]; then
        icon="󰚩"; label="agy"
      elif [[ "$name_low" =~ (^|[[:space:]/:])pi($|[[:space:]]) ]]; then
        icon="󰚩"; label="pi"
      elif [[ "$name_low" == *"nvim"* || "$name_low" == *"neovim"* ]]; then
        icon=""; label="Neovim"
      elif [[ "$name_low" == *"yazi"* ]]; then
        icon=""; label="Yazi"
      elif [[ "$name_low" == *"btop"* ]]; then
        icon=""; label="btop"
      elif [[ "$name_low" == *"rmpc"* ]]; then
        icon=""; label="rmpc"
      elif [[ "$name_low" == *"tmux"* ]]; then
        icon=""; label="tmux"
      else
        icon=""
        case "$cls_low" in
          *kitty*) label="Kitty" ;;
          *alacritty*) label="Alacritty" ;;
          *wezterm*) label="WezTerm" ;;
          *) label="Terminal" ;;
        esac
      fi
      ;;
    *caja*)
      icon=""; label="Caja" ;;
    *thunar*|*nautilus*|*dolphin*|*pcmanfm*)
      icon=""; label="Files" ;;
    *kdenlive*)
      icon=""; label="Kdenlive" ;;
    *glaxnimate*)
      icon="󰕧"; label="Glaxnimate" ;;
    *audacity*)
      icon="󰋋"; label="Audacity" ;;
    *mpv*)
      icon="󰐊"; label="mpv" ;;
    *vlc*)
      icon="󰕼"; label="VLC" ;;
    *zathura*)
      icon="󰈦"; label="Zathura" ;;
    *evince*)
      icon="󰈦"; label="Evince" ;;
    *atril*)
      icon="󰈦"; label="Atril" ;;
    *flameshot*)
      icon=""; label="Flameshot" ;;
    *pavucontrol*)
      icon="󰕾"; label="Audio" ;;
    *blueman*)
      icon=""; label="Bluetooth" ;;
    *nm-connection-editor*)
      icon=""; label="Network" ;;
    *discord*|*vesktop*)
      icon="󰙯"; label="Discord" ;;
    *telegram*)
      icon=""; label="Telegram" ;;
    *spotify*)
      icon=""; label="Spotify" ;;
    *gimp*)
      icon=""; label="GIMP" ;;
    *inkscape*)
      icon=""; label="Inkscape" ;;
    *blender*)
      icon="󰂫"; label="Blender" ;;
    *)
      # Strip reverse-DNS prefixes (e.g. org.gnome.Calculator -> Calculator)
      label="${cls_raw##*.}"
      label="${label^}"
      ;;
  esac

  printf '%%{F%s}%s%%{F-}  %s\n' "$ACCENT" "$icon" "$label"
}

get_active_wid() {
  xprop -root _NET_ACTIVE_WINDOW 2>/dev/null | awk -F'#' '{print $2}' | awk '{print $1}' | tr -d ','
}

if ! command -v xprop >/dev/null 2>&1; then
  printf '\n'
  exit 0
fi

if [[ "${1:-}" == "--once" ]]; then
  format_window "$(get_active_wid)"
  exit 0
fi

# Print initial state, then stream updates on every focus change
format_window "$(get_active_wid)"
xprop -spy -root _NET_ACTIVE_WINDOW 2>/dev/null | while IFS= read -r line; do
  wid="$(printf '%s' "$line" | awk -F'#' '{print $2}' | awk '{print $1}' | tr -d ',')"
  format_window "$wid"
done
