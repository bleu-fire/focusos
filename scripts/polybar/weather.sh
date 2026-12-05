#!/usr/bin/env bash
# Polybar Weather Module (Morocco default, configurable via FOCUSOS_WEATHER_LOCATION)
# Graceful offline fallback — never displays fake readings

set -euo pipefail

LOCATION="${FOCUSOS_WEATHER_LOCATION:-Morocco}"
CACHE_FILE="/tmp/focusos-weather-${USER}.cache"

if [[ "${1:-}" == "details" ]]; then
  if command -v kitty >/dev/null 2>&1; then
    kitty --title "FocusOS Weather" -e sh -c "curl -s 'https://wttr.in/${LOCATION}' || echo 'Offline: unable to fetch weather.'; read -n 1 -s -r -p 'Press any key to close...'"
  fi
  exit 0
fi

if command -v curl >/dev/null 2>&1; then
  out="$(curl -fsS --max-time 4 "https://wttr.in/${LOCATION}?format=%c+%t" 2>/dev/null | tr -s ' ' || true)"
  if [[ -n "$out" && "$out" != *"Unknown"* && "$out" != *"<"* ]]; then
    printf '%s\n' "$out" > "$CACHE_FILE"
    printf '%s\n' "$out"
    exit 0
  fi
fi

if [[ -f "$CACHE_FILE" ]]; then
  printf '%s (cached)\n' "$(cat "$CACHE_FILE")"
else
  printf ''
fi
