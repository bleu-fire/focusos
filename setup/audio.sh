#!/usr/bin/env bash
# FocusOS Module: Music Environment (MPD user service + rmpc)

setup_audio() {
  log_section "Module: Music Environment (MPD + rmpc)"

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    install_logical_packages mpd
    ensure_rmpc || true
    verify_or_install_tool "mpd" "mpd" || true
    verify_or_install_tool "mpc" "mpd" || true
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    if [[ "$DRY_RUN" -eq 1 ]]; then
      log_info "[DRY-RUN] Would create MPD state dirs (~/.local/share/mpd/playlists) and configure MPD + rmpc"
    else
      mkdir -p "$FOCUSOS_HOME/Music" "$FOCUSOS_HOME/.local/share/mpd/playlists"
    fi

    deploy_dir "$FOCUSOS_ROOT/configs/mpd"  "$FOCUSOS_CONFIG_DIR/mpd"
    deploy_dir "$FOCUSOS_ROOT/configs/rmpc" "$FOCUSOS_CONFIG_DIR/rmpc"

    # Enable user-level MPD service without touching system-wide audio settings
    if [[ "$DRY_RUN" -ne 1 && "$INIT_SYSTEM" == "systemd" ]] && command -v mpd >/dev/null 2>&1; then
      systemctl --user enable --now mpd.service >/dev/null 2>&1 \
        && log_ok "Enabled user-level mpd.service" \
        || log_warn "Could not enable user mpd.service (may require an active user systemd session)."
    fi
  fi
}
