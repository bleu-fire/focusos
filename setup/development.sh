#!/usr/bin/env bash
# FocusOS Module: Development Environment (Kickstart.nvim + C/C++/Python/JS/TS toolchains)

install_agy_cli() {
  if command -v agy >/dev/null 2>&1 || [[ -x "$FOCUSOS_LOCAL_BIN/agy" ]]; then
    log_info "Already installed: agy (Antigravity CLI)"
    REPORT_SKIPPED+=("agy (installed)")
    return 0
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would install Antigravity CLI (agy) via https://antigravity.google/cli/install.sh"
    REPORT_INSTALLED+=("agy (dry-run)")
    return 0
  fi

  if ! command -v curl >/dev/null 2>&1; then
    log_warn "curl not found; skipping agy install."
    REPORT_FAILED+=("agy (missing curl)")
    return 1
  fi

  log_info "Installing Antigravity CLI (agy)..."
  if curl -fsSL https://antigravity.google/cli/install.sh | bash; then
    log_ok "Installed agy"
    REPORT_INSTALLED+=("agy")
  else
    log_error "Failed to install agy"
    REPORT_FAILED+=("agy")
    return 1
  fi
}

install_pi_ai() {
  if command -v pi >/dev/null 2>&1 || [[ -x "$FOCUSOS_LOCAL_BIN/pi" ]]; then
    log_info "Already installed: pi (Pi AI coding agent)"
    REPORT_SKIPPED+=("pi-ai (installed)")
    return 0
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would install Pi AI coding agent (@earendil-works/pi-coding-agent) to $FOCUSOS_LOCAL_BIN"
    REPORT_INSTALLED+=("pi-ai (dry-run)")
    return 0
  fi

  if command -v npm >/dev/null 2>&1; then
    log_info "Installing Pi AI coding agent via npm (user prefix: $FOCUSOS_HOME/.local)..."
    mkdir -p "$FOCUSOS_HOME/.local"
    if npm install --prefix "$FOCUSOS_HOME/.local" -g --ignore-scripts @earendil-works/pi-coding-agent; then
      log_ok "Installed pi (@earendil-works/pi-coding-agent)"
      REPORT_INSTALLED+=("pi-ai")
      return 0
    fi
  fi

  if command -v curl >/dev/null 2>&1; then
    log_info "Trying Pi AI official installer script (https://pi.dev/install.sh)..."
    if curl -fsSL https://pi.dev/install.sh | sh; then
      log_ok "Installed pi"
      REPORT_INSTALLED+=("pi-ai")
      return 0
    fi
  fi

  log_error "Failed to install Pi AI coding agent"
  REPORT_FAILED+=("pi-ai")
  return 1
}

setup_development() {
  log_section "Module: Development Environment & Neovim"

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    install_logical_packages \
      neovim \
      gcc \
      clang \
      gdb \
      lldb \
      cmake \
      ninja \
      make \
      git \
      python \
      nodejs \
      npm \
      typescript

    install_agy_cli || true
    install_pi_ai || true
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    # Always back up existing Neovim config before touching it
    if [[ -e "$FOCUSOS_CONFIG_DIR/nvim" ]]; then
      backup_path "$FOCUSOS_CONFIG_DIR/nvim"
    fi
    deploy_dir "$FOCUSOS_ROOT/configs/neovim" "$FOCUSOS_CONFIG_DIR/nvim"
  fi
}
