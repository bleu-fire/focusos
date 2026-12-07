#!/usr/bin/env bash
# Polybar Brightness Module — Fast sysfs reader + reliable controls & Rofi picker

set -euo pipefail

find_backlight_dir() {
  local d
  for d in /sys/class/backlight/*; do
    if [[ -d "$d" && -r "$d/brightness" && -r "$d/max_brightness" ]]; then
      printf '%s\n' "$d"
      return 0
    fi
  done
  return 1
}

get_pct() {
  local bl_dir cur max
  if bl_dir="$(find_backlight_dir)"; then
    cur="$(<"$bl_dir/brightness")"
    max="$(<"$bl_dir/max_brightness")"
    if [[ "$max" -gt 0 ]]; then
      printf '%d\n' $(( (cur * 100 + max / 2) / max ))
      return 0
    fi
  fi
  if command -v brightnessctl >/dev/null 2>&1; then
    brightnessctl -c backlight -m 2>/dev/null | awk -F, '{gsub(/%/, "", $4); print $4; exit}'
  fi
}

set_brightness() {
  local val="$1"
  if ! command -v brightnessctl >/dev/null 2>&1; then
    command -v notify-send >/dev/null 2>&1 && notify-send "Brightness" "brightnessctl is not installed." 2>/dev/null || true
    exit 1
  fi
  local max_val min_val=1
  max_val="$(brightnessctl -c backlight max 2>/dev/null || echo 0)"
  if [[ "$max_val" =~ ^[0-9]+$ && "$max_val" -ge 20 ]]; then
    min_val=$(( max_val / 20 ))
  fi
  if ! brightnessctl -c backlight "--min-value=${min_val}" set "$val" >/dev/null 2>&1; then
    command -v notify-send >/dev/null 2>&1 && notify-send -u critical "Brightness Permission" "Run ./install.sh --desktop to enable non-root backlight permissions." 2>/dev/null || true
    exit 1
  fi
}

case "${1:-}" in
  up)
    set_brightness "+5%"
    exit 0
    ;;
  down)
    set_brightness "5%-"
    exit 0
    ;;
  set)
    [[ $# -ge 2 ]] && set_brightness "$2"
    exit 0
    ;;
  menu)
    cur="$(get_pct || echo "?")"
    if command -v rofi >/dev/null 2>&1; then
      choice="$(printf '%s\n' \
        "100%  Maximum" \
        "80%   Bright" \
        "60%   Medium" \
        "40%   Dim" \
        "25%   Low" \
        "10%   Night" \
        "+5%   Increase" \
        "5%-   Decrease" \
        | rofi -dmenu -i -p "BRIGHTNESS (${cur}%)")" || exit 0
      val="${choice%% *}"
      [[ -n "$val" ]] && set_brightness "$val"
    else
      set_brightness "5%-"
    fi
    exit 0
    ;;
esac

pct="$(get_pct || true)"
[[ -n "$pct" ]] && printf '  %s%%\n' "$pct"
