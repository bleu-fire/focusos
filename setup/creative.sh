#!/usr/bin/env bash
# FocusOS Module: Creative Suite (Kdenlive proxy/hw-accel, Glaxnimate, Audacity)

setup_creative() {
  log_section "Module: Creative Applications (Kdenlive, Glaxnimate, Audacity)"

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    install_logical_packages \
      kdenlive \
      glaxnimate \
      audacity
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    # Kdenlive lightweight proxy & VA-API hardware acceleration profile (non-destructive)
    local kdenlive_rc="$FOCUSOS_CONFIG_DIR/kdenliverc"
    if [[ ! -f "$kdenlive_rc" ]]; then
      deploy_file "$FOCUSOS_ROOT/configs/creative/kdenliverc" "$kdenlive_rc"
    else
      log_info "Preserved existing Kdenlive config at $kdenlive_rc (reference template in configs/creative/kdenliverc)"
    fi

    # Audacity audio backend detection note (preserves existing audacity.cfg)
    log_info "Detected audio backend for Audacity: $AUDIO_SERVER (existing Audacity audio devices preserved)."
  fi
}
