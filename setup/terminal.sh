#!/usr/bin/env bash
# FocusOS Module: Terminal & File Management (Kitty, Zsh, Bash, tmux, fzf, rg, fd, zoxide, btop, Yazi, Caja)

setup_terminal() {
  log_section "Module: Terminal & File Management"

  if [[ "$CONFIG_ONLY" -ne 1 ]]; then
    install_logical_packages \
      core_utils \
      git \
      fonts_jetbrains \
      kitty \
      zsh \
      tmux \
      fzf \
      ripgrep \
      fd \
      zoxide \
      btop \
      yazi_previews \
      caja

    # Ensure Yazi, Nerd Fonts, and Zsh plugins are installed & verified (native or official fallback)
    ensure_yazi || true
    ensure_nerd_fonts
    ensure_zsh_plugin "zsh-autosuggestions" "https://github.com/zsh-users/zsh-autosuggestions.git" || true
    ensure_zsh_plugin "zsh-syntax-highlighting" "https://github.com/zsh-users/zsh-syntax-highlighting.git" || true

    # Verify core terminal binaries are present (retrying install if any were missed)
    verify_or_install_tool "kitty"     "kitty"   || true
    verify_or_install_tool "zsh"       "zsh"     || true
    verify_or_install_tool "tmux"      "tmux"    || true
    verify_or_install_tool "fzf"       "fzf"     || true
    verify_or_install_tool "rg"        "ripgrep" || true
    verify_or_install_tool "fd|fdfind" "fd"      || true
    verify_or_install_tool "zoxide"    "zoxide"  || true
    verify_or_install_tool "btop"      "btop"    || true
  fi

  if [[ "$PACKAGES_ONLY" -ne 1 ]]; then
    deploy_dir "$FOCUSOS_ROOT/configs/kitty" "$FOCUSOS_CONFIG_DIR/kitty"
    deploy_dir "$FOCUSOS_ROOT/configs/tmux"  "$FOCUSOS_CONFIG_DIR/tmux"
    deploy_dir "$FOCUSOS_ROOT/configs/yazi"  "$FOCUSOS_CONFIG_DIR/yazi"
    deploy_file "$FOCUSOS_ROOT/configs/bash/focusos.bashrc" "$FOCUSOS_CONFIG_DIR/focusos/focusos.bashrc"
    deploy_file "$FOCUSOS_ROOT/configs/zsh/focusos.zshrc"   "$FOCUSOS_CONFIG_DIR/focusos/focusos.zshrc"

    # Source FocusOS bashrc cleanly via a managed block in ~/.bashrc
    ensure_managed_block "$FOCUSOS_HOME/.bashrc" "BASHRC" \
      '[[ -r "$HOME/.config/focusos/focusos.bashrc" ]] && source "$HOME/.config/focusos/focusos.bashrc"'

    # Source FocusOS zshrc cleanly via a managed block in ~/.zshrc (with UTF-8 locale & Zsh guard)
    ensure_managed_block "$FOCUSOS_HOME/.zshrc" "ZSHRC" \
      $'export LANG="${LANG:-en_US.UTF-8}"\n[ -n "${ZSH_VERSION:-}" ] && [ -r "$HOME/.config/focusos/focusos.zshrc" ] && source "$HOME/.config/focusos/focusos.zshrc"'

    # Provide Debian's fdfind -> fd user-local symlink if needed
    if [[ "$DRY_RUN" -ne 1 ]] && command -v fdfind >/dev/null 2>&1 && ! command -v fd >/dev/null 2>&1; then
      mkdir -p "$FOCUSOS_LOCAL_BIN"
      ln -sf "$(command -v fdfind)" "$FOCUSOS_LOCAL_BIN/fd"
      log_ok "Linked fdfind -> $FOCUSOS_LOCAL_BIN/fd"
    fi

    # Verify deployed Zsh config syntax
    if [[ "$DRY_RUN" -ne 1 ]] && command -v zsh >/dev/null 2>&1 && [[ -f "$FOCUSOS_CONFIG_DIR/focusos/focusos.zshrc" ]]; then
      if zsh -n "$FOCUSOS_CONFIG_DIR/focusos/focusos.zshrc"; then
        log_ok "Verified Zsh configuration syntax: $FOCUSOS_CONFIG_DIR/focusos/focusos.zshrc"
      else
        log_error "Zsh syntax check failed for $FOCUSOS_CONFIG_DIR/focusos/focusos.zshrc"
        REPORT_FAILED+=("zsh-syntax-check")
      fi
    fi

    # Make Kitty launch Zsh immediately whenever Zsh is installed (even before re-login)
    if [[ "$DRY_RUN" -ne 1 ]] && command -v zsh >/dev/null 2>&1; then
      local kitty_zsh
      kitty_zsh="$(command -v zsh)"
      cat > "$FOCUSOS_CONFIG_DIR/kitty/shell.conf" <<EOF
# FocusOS Kitty Shell Override (auto-configured to Zsh)
shell ${kitty_zsh}
EOF
      log_ok "Configured Kitty to launch Zsh automatically ($kitty_zsh)"
    fi

    # Set Zsh as default login shell automatically during full installs (safe: only on real HOME)
    if [[ "$DRY_RUN" -ne 1 && "$CONFIG_ONLY" -ne 1 && "$FOCUSOS_HOME" == "$HOME" ]] && command -v zsh >/dev/null 2>&1; then
      local zsh_path current_shell target_user
      zsh_path="$(command -v zsh)"
      target_user="${USER:-$(id -un)}"
      current_shell="$(getent passwd "$target_user" 2>/dev/null | cut -d: -f7 || printf '%s' "${SHELL:-}")"
      if [[ "$current_shell" != "$zsh_path" ]]; then
        if confirm "Set Zsh ($zsh_path) as your default login shell?"; then
          if command -v sudo >/dev/null 2>&1; then
            require_sudo
            if sudo chsh -s "$zsh_path" "$target_user" 2>/dev/null; then
              log_ok "Default login shell set to $zsh_path (new Kitty windows already use Zsh)."
            else
              log_warn "Could not update login shell automatically. Run manually: sudo chsh -s $zsh_path $target_user"
            fi
          elif [[ -t 0 ]] && chsh -s "$zsh_path" 2>/dev/null; then
            log_ok "Default login shell set to $zsh_path (new Kitty windows already use Zsh)."
          else
            log_warn "Could not update login shell automatically. Run manually: chsh -s $zsh_path"
          fi
        fi
      else
        log_ok "Verified default shell is already Zsh ($zsh_path)"
      fi
    fi
  fi
}
