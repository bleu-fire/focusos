#!/usr/bin/env bash
# FocusOS Polybar launcher with automatic i3bar/i3status fallback

set -euo pipefail

# Terminate running Polybar and animated brand overlay cleanly
pkill -f "polybar/scripts/brand-gif.py" 2>/dev/null || true
if command -v polybar >/dev/null 2>&1; then
  pkill -x polybar 2>/dev/null || true
  while pgrep -u "$UID" -x polybar >/dev/null 2>&1; do
    sleep 0.2
  done

  if polybar --config="$HOME/.config/polybar/config.ini" focusos >/tmp/focusos-polybar.log 2>&1 & then
    sleep 0.8
    if pgrep -u "$UID" -x polybar >/dev/null 2>&1; then
      if [[ -x "$HOME/.config/polybar/scripts/brand-gif.py" && -f "$HOME/.config/polybar/brand.gif" ]]; then
        nohup "$HOME/.config/polybar/scripts/brand-gif.py" >/dev/null 2>&1 &
      fi
      exit 0
    fi
  fi
fi

# Fallback: launch minimal i3bar with i3status if Polybar failed or is missing
if command -v i3bar >/dev/null 2>&1 && command -v i3status >/dev/null 2>&1; then
  pkill -x i3bar 2>/dev/null || true
  i3bar --bar_id=bar-fallback >/tmp/focusos-i3bar-fallback.log 2>&1 &
fi
