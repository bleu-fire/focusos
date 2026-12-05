#!/usr/bin/env bash
# Polybar Dunst Notification Status

set -euo pipefail

if ! command -v dunstctl >/dev/null 2>&1; then
  exit 0
fi

if [[ "$(dunstctl is-paused 2>/dev/null || echo false)" == "true" ]]; then
  printf '\n'
else
  printf '\n'
fi
