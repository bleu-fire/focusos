#!/usr/bin/env bash
# Polybar Volume Module (PipeWire wpctl / PulseAudio pactl)

set -euo pipefail

action="${1:-status}"

volume_icon() {
  local pct="$1"
  if [[ "$pct" -le 0 ]]; then
    printf ''
  elif [[ "$pct" -le 50 ]]; then
    printf ''
  else
    printf ''
  fi
}

if command -v wpctl >/dev/null 2>&1; then
  case "$action" in
    up)   wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+ ; exit 0 ;;
    down) wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- ; exit 0 ;;
    mute) wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle ; exit 0 ;;
    status)
      out="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || true)"
      [[ -z "$out" ]] && exit 0
      if [[ "$out" == *"[MUTED]"* ]]; then
        printf '󰖁\n'
      else
        pct="$(awk '{printf "%d", $2 * 100}' <<< "$out")"
        printf '%s  %s%%\n' "$(volume_icon "$pct")" "$pct"
      fi
      ;;
  esac
elif command -v pactl >/dev/null 2>&1; then
  case "$action" in
    up)   pactl set-sink-volume @DEFAULT_SINK@ +5% ; exit 0 ;;
    down) pactl set-sink-volume @DEFAULT_SINK@ -5% ; exit 0 ;;
    mute) pactl set-sink-mute @DEFAULT_SINK@ toggle ; exit 0 ;;
    status)
      muted="$(pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | awk '{print $2}')"
      if [[ "$muted" == "yes" ]]; then
        printf '󰖁\n'
      else
        vol="$(pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | grep -oE '[0-9]+%' | head -n1)"
        pct="${vol%\%}"
        [[ -n "$pct" ]] && printf '%s  %s%%\n' "$(volume_icon "$pct")" "$pct"
      fi
      ;;
  esac
fi
