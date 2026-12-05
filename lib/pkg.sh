#!/usr/bin/env bash
# FocusOS Cross-Distribution Package Abstraction Layer

if [[ -n "${_FOCUSOS_PKG_LOADED:-}" ]]; then
  return 0
fi
readonly _FOCUSOS_PKG_LOADED=1

declare -gA FOCUSOS_PKG_MAP=()
FOCUSOS_PKG_UPDATED=0
PACMAN_LOCK_FILE="${PACMAN_LOCK_FILE:-/var/lib/pacman/db.lck}"
PACMAN_LOCK_TIMEOUT="${PACMAN_LOCK_TIMEOUT:-30}"

pacman_lock_is_held() {
  if pgrep -x pacman >/dev/null 2>&1 || pgrep -x pamac >/dev/null 2>&1 || pgrep -x pamac-daemon >/dev/null 2>&1 || pgrep -x paru >/dev/null 2>&1 || pgrep -x yay >/dev/null 2>&1; then
    return 0
  fi
  if command -v fuser >/dev/null 2>&1 && sudo fuser "$PACMAN_LOCK_FILE" >/dev/null 2>&1; then
    return 0
  fi
  return 1
}

pacman_wait_for_lock() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    return 0
  fi
  if [[ ! -e "$PACMAN_LOCK_FILE" ]]; then
    return 0
  fi

  # If no process holds the lock, wait briefly then clean up stale lock immediately
  if ! pacman_lock_is_held; then
    sleep 2
    if [[ -e "$PACMAN_LOCK_FILE" ]] && ! pacman_lock_is_held; then
      log_warn "Removing stale pacman lock file: $PACMAN_LOCK_FILE"
      sudo rm -f "$PACMAN_LOCK_FILE"
      return 0
    fi
  fi

  log_info "Waiting for active pacman/pamac database lock ($PACMAN_LOCK_FILE)..."
  local waited=0
  while [[ -e "$PACMAN_LOCK_FILE" && "$waited" -lt "$PACMAN_LOCK_TIMEOUT" ]]; do
    if ! pacman_lock_is_held; then
      break
    fi
    sleep 1
    waited=$((waited + 1))
  done

  if [[ ! -e "$PACMAN_LOCK_FILE" ]]; then
    log_info "Pacman database lock released after ${waited}s."
    return 0
  fi

  if pacman_lock_is_held; then
    log_warn "Pacman database is still locked by an active process after ${PACMAN_LOCK_TIMEOUT}s."
    return 1
  fi

  log_warn "Removing stale pacman lock file: $PACMAN_LOCK_FILE"
  sudo rm -f "$PACMAN_LOCK_FILE"
}

pacman_run_with_retry() {
  local max_attempts=3
  local attempt=1
  local rc=0

  while [[ "$attempt" -le "$max_attempts" ]]; do
    pacman_wait_for_lock || true
    rc=0
    "$@" || rc=$?
    if [[ "$rc" -eq 0 ]]; then
      return 0
    fi

    if [[ -e "$PACMAN_LOCK_FILE" ]]; then
      log_warn "Pacman command failed while lock file present (attempt ${attempt}/${max_attempts}); retrying..."
      attempt=$((attempt + 1))
      sleep 1
      continue
    fi

    if [[ "$attempt" -lt "$max_attempts" ]]; then
      log_warn "Pacman command failed (exit=${rc}, attempt ${attempt}/${max_attempts}); retrying in 2s..."
      attempt=$((attempt + 1))
      sleep 2
      continue
    fi

    return "$rc"
  done

  return "$rc"
}

load_package_map() {
  FOCUSOS_PKG_MAP=()
  local map_file="$FOCUSOS_ROOT/packages/${DISTRO_FAMILY}.conf"
  if [[ ! -r "$map_file" ]]; then
    log_warn "No package mapping found for family '$DISTRO_FAMILY' ($map_file)"
    return 1
  fi

  local line key val
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    # Trim leading/trailing whitespace
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [[ -z "$line" ]] && continue
    key="${line%%=*}"
    val="${line#*=}"
    FOCUSOS_PKG_MAP["$key"]="$val"
  done < "$map_file"
}

resolve_package() {
  local key="$1"
  printf '%s' "${FOCUSOS_PKG_MAP[$key]:-}"
}

pkg_refresh_index() {
  if [[ "$FOCUSOS_PKG_UPDATED" -eq 1 ]]; then
    return 0
  fi
  require_sudo
  case "$PKG_MANAGER" in
    apt)    run_cmd sudo apt-get -o DPkg::Lock::Timeout=60 update -qq ;;
    pacman) pacman_run_with_retry run_cmd sudo pacman -Sy --noconfirm ;;
    dnf)    run_cmd sudo dnf makecache -q ;;
    *)
      log_warn "Unsupported package manager '$PKG_MANAGER'; skipping index refresh."
      return 1
      ;;
  esac
  FOCUSOS_PKG_UPDATED=1
}

pkg_is_installed_native() {
  local pkg="$1"
  case "$PKG_MANAGER" in
    apt)    dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed" ;;
    pacman) pacman -Qq "$pkg" >/dev/null 2>&1 ;;
    dnf)    rpm -q "$pkg" >/dev/null 2>&1 ;;
    *)      return 1 ;;
  esac
}

pkg_is_available_native() {
  local pkg="$1"
  case "$PKG_MANAGER" in
    apt)    apt-cache show "$pkg" >/dev/null 2>&1 ;;
    pacman) pacman -Si "$pkg" >/dev/null 2>&1 ;;
    dnf)    dnf info "$pkg" >/dev/null 2>&1 ;;
    *)      return 1 ;;
  esac
}

pkg_install_native() {
  local pkg="$1"
  if pkg_is_installed_native "$pkg"; then
    log_info "Already installed: $pkg"
    REPORT_SKIPPED+=("$pkg (installed)")
    return 0
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would install native package ($PKG_MANAGER): $pkg"
    REPORT_INSTALLED+=("$pkg (dry-run)")
    return 0
  fi

  if ! pkg_is_available_native "$pkg"; then
    log_warn "Package '$pkg' not found in $PKG_MANAGER repositories."
    REPORT_FAILED+=("$pkg (not in repo)")
    return 1
  fi

  pkg_refresh_index
  local rc=0
  case "$PKG_MANAGER" in
    apt)    sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=60 install -y --no-install-recommends "$pkg" || rc=$? ;;
    pacman) pacman_run_with_retry sudo pacman -S --needed --noconfirm "$pkg" || rc=$? ;;
    dnf)    sudo dnf install -y "$pkg" || rc=$? ;;
    *)      rc=1 ;;
  esac

  if [[ "$rc" -eq 0 ]] && pkg_is_installed_native "$pkg"; then
    log_ok "Installed $pkg"
    REPORT_INSTALLED+=("$pkg")
    return 0
  else
    log_error "Failed to install $pkg (exit=$rc)"
    REPORT_FAILED+=("$pkg")
    return 1
  fi
}

# Install a batch of native packages in a single transaction (avoids repeated db.lck / dpkg lock churn)
pkg_install_native_batch() {
  local pkgs=("$@")
  [[ "${#pkgs[@]}" -eq 0 ]] && return 0

  if [[ "$DRY_RUN" -eq 1 ]]; then
    local p
    for p in "${pkgs[@]}"; do
      log_info "[DRY-RUN] Would install native package ($PKG_MANAGER): $p"
      REPORT_INSTALLED+=("$p (dry-run)")
    done
    return 0
  fi

  pkg_refresh_index
  log_info "Installing ${#pkgs[@]} package(s) in one transaction ($PKG_MANAGER): ${pkgs[*]}"

  local rc=0
  case "$PKG_MANAGER" in
    apt)    sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=60 install -y --no-install-recommends "${pkgs[@]}" || rc=$? ;;
    pacman) pacman_run_with_retry sudo pacman -S --needed --noconfirm "${pkgs[@]}" || rc=$? ;;
    dnf)    sudo dnf install -y "${pkgs[@]}" || rc=$? ;;
    *)      rc=1 ;;
  esac

  local p
  if [[ "$rc" -eq 0 ]]; then
    for p in "${pkgs[@]}"; do
      if pkg_is_installed_native "$p"; then
        log_ok "Installed $p"
        REPORT_INSTALLED+=("$p")
      else
        log_error "Package missing after batch install: $p"
        REPORT_FAILED+=("$p")
      fi
    done
    return 0
  fi

  log_warn "Batch install exited $rc; falling back to per-package install for remaining items..."
  for p in "${pkgs[@]}"; do
    pkg_install_native "$p" || true
  done
}

pkg_install_flatpak() {
  local app_id="$1"
  if [[ "$ALLOW_FLATPAK" -ne 1 ]]; then
    log_warn "Flatpak fallback '$app_id' skipped (re-run with --allow-flatpak or install manually)."
    REPORT_SKIPPED+=("flatpak:$app_id (opt-in required)")
    return 0
  fi
  if ! command -v flatpak >/dev/null 2>&1; then
    pkg_install_native "flatpak" || return 1
  fi
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would install Flatpak: $app_id"
    REPORT_INSTALLED+=("flatpak:$app_id (dry-run)")
    return 0
  fi
  if flatpak info "$app_id" >/dev/null 2>&1; then
    log_info "Already installed (Flatpak): $app_id"
    REPORT_SKIPPED+=("flatpak:$app_id")
    return 0
  fi
  flatpak remote-add --if-not-exists --user flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  if flatpak install --user -y flathub "$app_id"; then
    log_ok "Installed Flatpak $app_id"
    REPORT_INSTALLED+=("flatpak:$app_id")
  else
    log_error "Failed to install Flatpak $app_id"
    REPORT_FAILED+=("flatpak:$app_id")
    return 1
  fi
}

pkg_install_aur() {
  local aur_pkg="$1"
  if [[ "$ALLOW_AUR" -ne 1 ]]; then
    log_warn "AUR package '$aur_pkg' skipped (re-run with --allow-aur to approve AUR installation)."
    REPORT_SKIPPED+=("aur:$aur_pkg (opt-in required)")
    return 0
  fi
  local helper=""
  if command -v paru >/dev/null 2>&1; then
    helper="paru"
  elif command -v yay >/dev/null 2>&1; then
    helper="yay"
  else
    log_warn "No AUR helper (paru/yay) found for '$aur_pkg'. FocusOS will never auto-install an AUR helper without approval."
    REPORT_SKIPPED+=("aur:$aur_pkg (no helper)")
    return 0
  fi
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log_info "[DRY-RUN] Would install AUR package via $helper: $aur_pkg"
    REPORT_INSTALLED+=("aur:$aur_pkg (dry-run)")
    return 0
  fi
  pacman_wait_for_lock || true
  if "$helper" -S --needed --noconfirm "$aur_pkg"; then
    log_ok "Installed AUR package $aur_pkg"
    REPORT_INSTALLED+=("aur:$aur_pkg")
  else
    log_error "Failed to install AUR package $aur_pkg"
    REPORT_FAILED+=("aur:$aur_pkg")
    return 1
  fi
}

# Install a list of logical package keys from the active distro map (batched native installs)
install_logical_packages() {
  if [[ "$DISTRO_FAMILY" == "unsupported" ]]; then
    log_warn "Unsupported distribution '$DISTRO_ID'. Listing required logical dependencies instead of installing:"
    printf '  - %s\n' "$@"
    return 0
  fi

  local native_batch=()
  local -A seen_native=()
  local deferred_fallbacks=()
  local key spec token

  for key in "$@"; do
    spec="$(resolve_package "$key")"
    if [[ -z "$spec" ]]; then
      log_warn "No package mapping for '$key' on $DISTRO_FAMILY"
      REPORT_SKIPPED+=("$key (unmapped)")
      continue
    fi
    if [[ "$spec" == "@skip" ]]; then
      log_info "Skipping optional package '$key' on $DISTRO_FAMILY"
      continue
    fi
    if [[ "$spec" == @flatpak:* ]]; then
      deferred_fallbacks+=("$key|${spec}")
      continue
    fi
    if [[ "$spec" == @aur:* ]]; then
      deferred_fallbacks+=("$key|${spec}")
      continue
    fi
    if [[ "$spec" == @manual:* ]]; then
      log_warn "Manual/official install recommended for '$key': ${spec#@manual:}"
      REPORT_SKIPPED+=("$key (manual: ${spec#@manual:})")
      continue
    fi

    # Space-separated native packages (may also contain fallback after '|')
    local primary="${spec%%|*}"
    local fallback=""
    if [[ "$spec" == *"|"* ]]; then
      fallback="${spec#*|}"
    fi

    local all_resolvable=1
    for token in $primary; do
      if pkg_is_installed_native "$token"; then
        log_info "Already installed: $token"
        REPORT_SKIPPED+=("$token (installed)")
      elif [[ "$DRY_RUN" -eq 1 ]] || pkg_is_available_native "$token"; then
        if [[ -z "${seen_native[$token]:-}" ]]; then
          seen_native["$token"]=1
          native_batch+=("$token")
        fi
      else
        log_warn "Package '$token' not found in $PKG_MANAGER repositories."
        all_resolvable=0
      fi
    done

    if [[ "$all_resolvable" -eq 0 ]]; then
      if [[ -n "$fallback" ]]; then
        deferred_fallbacks+=("$key|$fallback")
      else
        REPORT_FAILED+=("$key (not in repo)")
      fi
    fi
  done

  if [[ "${#native_batch[@]}" -gt 0 ]]; then
    pkg_install_native_batch "${native_batch[@]}"
  fi

  local entry fb_key fb_spec
  for entry in "${deferred_fallbacks[@]}"; do
    fb_key="${entry%%|*}"
    fb_spec="${entry#*|}"
    if [[ "$fb_spec" == @flatpak:* ]]; then
      pkg_install_flatpak "${fb_spec#@flatpak:}" || true
    elif [[ "$fb_spec" == @aur:* ]]; then
      pkg_install_aur "${fb_spec#@aur:}" || true
    elif [[ "$fb_spec" == @manual:* ]]; then
      log_warn "Manual fallback for '$fb_key': ${fb_spec#@manual:}"
      REPORT_SKIPPED+=("$fb_key (manual)")
    else
      local fb_batch=()
      for token in $fb_spec; do
        if ! pkg_is_installed_native "$token"; then
          fb_batch+=("$token")
        fi
      done
      [[ "${#fb_batch[@]}" -gt 0 ]] && pkg_install_native_batch "${fb_batch[@]}"
    fi
  done
}
