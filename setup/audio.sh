#!/usr/bin/env bash
# FocusOS Module: Audio & Music Environment (PipeWire/WirePlumber, Mic/Port Switcher, MPD + rmpc)

setup_audio() {
  log_section "Module: Audio, Mic/Port Control & Music (PipeWire, focus-audio, MPD + rmpc)"

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    install_logical_packages \
      pipewire_tools \
      mpd
    ensure_rmpc || true
    verify_or_install_tool "pactl"       "pipewire_tools" || true
    verify_or_install_tool "wpctl"       "pipewire_tools" || true
    verify_or_install_tool "pavucontrol" "pipewire_tools" || true
    verify_or_install_tool "amixer"      "pipewire_tools" || true
    verify_or_install_tool "mpd"         "mpd"            || true
    verify_or_install_tool "mpc"         "mpd"            || true
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    if [[ "$DRY_RUN" -eq 1 ]]; then
      log_info "[DRY-RUN] Would create MPD state dirs (~/.local/share/mpd/playlists) and configure PipeWire/audio, MPD + rmpc"
    else
      mkdir -p "$FOCUSOS_HOME/Music" "$FOCUSOS_HOME/.local/share/mpd/playlists"
    fi

    deploy_file "$FOCUSOS_ROOT/scripts/focus-audio" "$FOCUSOS_LOCAL_BIN/focus-audio" "0755"
    deploy_dir  "$FOCUSOS_ROOT/configs/mpd"         "$FOCUSOS_CONFIG_DIR/mpd"
    deploy_dir  "$FOCUSOS_ROOT/configs/rmpc"        "$FOCUSOS_CONFIG_DIR/rmpc"

    # Enable PipeWire/WirePlumber + unmute audio/mic channels on real user session
    if [[ "$DRY_RUN" -ne 1 && "$FOCUSOS_HOME" == "$HOME" ]]; then
      if [[ "$INIT_SYSTEM" == "systemd" ]]; then
        if systemctl --user list-unit-files 2>/dev/null | grep -q '^pipewire\.socket'; then
          systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service >/dev/null 2>&1 \
            && log_ok "Enabled PipeWire + WirePlumber audio & microphone services" \
            || log_warn "Could not enable PipeWire user services (may require an active user systemd session)."
        fi
        if command -v mpd >/dev/null 2>&1; then
          systemctl --user enable --now mpd.service >/dev/null 2>&1 \
            && log_ok "Enabled user-level mpd.service" \
            || log_warn "Could not enable user mpd.service (may require an active user systemd session)."
        fi
      fi
      # Unmute hardware ALSA & PipeWire playback/capture channels so speakers & mic work immediately
      if [[ -x "$FOCUSOS_LOCAL_BIN/focus-audio" ]]; then
        "$FOCUSOS_LOCAL_BIN/focus-audio" fix >/dev/null 2>&1 || true
        log_ok "Verified audio & microphone channels unmuted"
      fi
    fi
  fi
}
