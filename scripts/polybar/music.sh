#!/usr/bin/env bash
# Polybar Music Module (MPD / playerctl) — Hides when idle

set -euo pipefail

action="${1:-status}"

if command -v mpc >/dev/null 2>&1 && mpc status >/dev/null 2>&1; then
  case "$action" in
    toggle) mpc toggle >/dev/null 2>&1 ; exit 0 ;;
    next)   mpc next >/dev/null 2>&1 ; exit 0 ;;
    prev)   mpc prev >/dev/null 2>&1 ; exit 0 ;;
    status)
      state="$(mpc status 2>/dev/null | sed -n '2p')"
      if [[ "$state" == *"[playing]"* ]]; then
        track="$(mpc current -f '%artist% - %title%' 2>/dev/null | cut -c1-36)"
        [[ -n "$track" ]] && printf '  %s\n' "$track"
      fi
      exit 0
      ;;
  esac
fi

if command -v playerctl >/dev/null 2>&1; then
  case "$action" in
    toggle) playerctl play-pause 2>/dev/null || true ; exit 0 ;;
    next)   playerctl next 2>/dev/null || true ; exit 0 ;;
    prev)   playerctl previous 2>/dev/null || true ; exit 0 ;;
    status)
      if [[ "$(playerctl status 2>/dev/null || true)" == "Playing" ]]; then
        track="$(playerctl metadata --format '{{artist}} - {{title}}' 2>/dev/null | cut -c1-36)"
        [[ -n "$track" ]] && printf '  %s\n' "$track"
      fi
      ;;
  esac
fi
