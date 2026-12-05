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

bootstrap_neovim_kickstart() {
  local lazy_dir="$FOCUSOS_HOME/.local/share/nvim/lazy/lazy.nvim"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would bootstrap Kickstart.nvim (lazy.nvim + headless plugin sync)"
    return 0
  fi

  if ! command -v nvim >/dev/null 2>&1; then
    log_warn "Neovim not found; skipping Kickstart.nvim plugin bootstrap."
    return 1
  fi

  if [[ ! -d "$lazy_dir" ]]; then
    if command -v git >/dev/null 2>&1; then
      log_info "Bootstrapping Kickstart.nvim plugin manager (lazy.nvim)..."
      mkdir -p "$(dirname "$lazy_dir")"
      if git clone --filter=blob:none --branch=stable \
          https://github.com/folke/lazy.nvim.git "$lazy_dir" >/dev/null 2>&1; then
        log_ok "Installed lazy.nvim -> $lazy_dir"
        REPORT_INSTALLED+=("nvim:lazy.nvim")
      else
        log_warn "Could not clone lazy.nvim (check internet); Neovim will bootstrap on first launch."
        return 1
      fi
    fi
  else
    log_ok "Verified Kickstart.nvim plugin manager (lazy.nvim)"
  fi

  if [[ -f "$FOCUSOS_CONFIG_DIR/nvim/init.lua" ]]; then
    log_info "Syncing Kickstart.nvim plugins headlessly (Catppuccin, Telescope, Treesitter, LSP, Mason)..."
    if XDG_CONFIG_HOME="$FOCUSOS_CONFIG_DIR" \
       XDG_DATA_HOME="$FOCUSOS_HOME/.local/share" \
       XDG_STATE_HOME="$FOCUSOS_HOME/.local/state" \
       XDG_CACHE_HOME="$FOCUSOS_HOME/.cache" \
       nvim --headless "+Lazy! sync" +qa >/dev/null 2>&1; then
      log_ok "Verified Kickstart.nvim plugins synced"
    else
      log_warn "Headless Neovim plugin sync had warnings (will complete automatically on first nvim launch)."
    fi
  fi
}

setup_development() {
  log_section "Module: Development Environment & Neovim"

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    install_logical_packages \
      core_utils \
      neovim \
      gcc \
      clang \
      gdb \
      lldb \
      cmake \
      ninja \
      make \
      git \
      ripgrep \
      fd \
      xclip \
      python \
      nodejs \
      npm \
      typescript

    verify_or_install_tool "nvim" "neovim" || true
    verify_or_install_tool "git"  "git"    || true
    verify_or_install_tool "gcc"  "gcc"    || true

    install_agy_cli || true
    install_pi_ai || true
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    # Always back up existing Neovim config before touching it
    if [[ -e "$FOCUSOS_CONFIG_DIR/nvim" ]]; then
      backup_path "$FOCUSOS_CONFIG_DIR/nvim"
    fi
    deploy_dir "$FOCUSOS_ROOT/configs/neovim" "$FOCUSOS_CONFIG_DIR/nvim"

    # Bootstrap lazy.nvim + sync Kickstart plugins automatically during full installs
    if [[ "$CONFIG_ONLY" -ne 1 ]]; then
      bootstrap_neovim_kickstart || true
    fi
  fi
}
