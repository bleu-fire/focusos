#!/usr/bin/env bash
# FocusOS Automated Test Suite
# Tests: syntax, OS detection, package maps, dry-run, backups, idempotency, theme contrast, rollback

set -Eeuo pipefail

FOCUSOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0
FAIL=0

pass() {
  PASS=$((PASS + 1))
  printf '[PASS] %s\n' "$*"
}

fail() {
  FAIL=$((FAIL + 1))
  printf '[FAIL] %s\n' "$*" >&2
}

assert_eq() {
  local expected="$1" actual="$2" msg="$3"
  if [[ "$expected" == "$actual" ]]; then
    pass "$msg"
  else
    fail "$msg (expected='$expected', actual='$actual')"
  fi
}

echo "=== 1. Bash Syntax & ShellCheck Validation ==="
while IFS= read -r -d '' script; do
  if bash -n "$script"; then
    pass "bash -n: ${script#"$FOCUSOS_ROOT"/}"
  else
    fail "bash -n: ${script#"$FOCUSOS_ROOT"/}"
  fi
done < <(find "$FOCUSOS_ROOT" -type f \( -name '*.sh' -o -path "$FOCUSOS_ROOT/install.sh" -o -path "$FOCUSOS_ROOT/scripts/focus-theme" -o -path "$FOCUSOS_ROOT/scripts/focus-wallpaper" -o -path "$FOCUSOS_ROOT/scripts/focus-audio" -o -path "$FOCUSOS_ROOT/scripts/focus-timer" -o -path "$FOCUSOS_ROOT/scripts/focus-sysinfo" -o -path "$FOCUSOS_ROOT/scripts/focus-record" -o -path "$FOCUSOS_ROOT/scripts/focus-daily" \) -print0 | sort -z)

if command -v shellcheck >/dev/null 2>&1; then
  if shellcheck -x "$FOCUSOS_ROOT/install.sh" "$FOCUSOS_ROOT/lib/"*.sh "$FOCUSOS_ROOT/setup/"*.sh; then
    pass "shellcheck passed"
  else
    fail "shellcheck reported warnings/errors"
  fi
else
  echo "[SKIP] shellcheck not installed on this machine"
fi

if python3 -m py_compile "$FOCUSOS_ROOT/scripts/focus-palette.py"; then
  pass "python3 py_compile: scripts/focus-palette.py"
else
  fail "python3 py_compile: scripts/focus-palette.py"
fi

if command -v zsh >/dev/null 2>&1; then
  if zsh -n "$FOCUSOS_ROOT/configs/zsh/focusos.zshrc"; then
    pass "zsh -n: configs/zsh/focusos.zshrc"
  else
    fail "zsh -n: configs/zsh/focusos.zshrc"
  fi
else
  echo "[SKIP] zsh not installed on this machine"
fi

if bash -c "source '$FOCUSOS_ROOT/configs/zsh/focusos.zshrc'"; then
  pass "bash source guard: configs/zsh/focusos.zshrc exits cleanly in Bash"
else
  fail "bash source guard: configs/zsh/focusos.zshrc errored in Bash"
fi

if bash -n "$FOCUSOS_ROOT/configs/bash/focusos.bashrc"; then
  pass "bash -n: configs/bash/focusos.bashrc"
else
  fail "bash -n: configs/bash/focusos.bashrc"
fi

if command -v i3 >/dev/null 2>&1; then
  if i3 -C -c "$FOCUSOS_ROOT/configs/i3/config" >/dev/null 2>&1; then
    pass "i3 -C: configs/i3/config"
  else
    fail "i3 -C: configs/i3/config"
  fi
else
  echo "[SKIP] i3 not installed on this machine"
fi

# Verify no i3 bindsym exec command has unquoted ';' or ',' that would split the i3 command
i3_bind_check="$(python3 - "$FOCUSOS_ROOT/configs/i3/config" <<'PY'
import re, sys
bad = []
for lineno, raw in enumerate(open(sys.argv[1], encoding="utf-8"), 1):
    line = raw.strip()
    if not line.startswith("bindsym "):
        continue
    m = re.search(r'\bexec(?:\s+--no-startup-id)?\s+(.+)$', line)
    if not m:
        continue
    cmd = m.group(1).strip()
    if cmd.startswith('"') and cmd.endswith('"'):
        continue
    if ';' in cmd or ',' in cmd:
        bad.append(f"line {lineno}: {line}")
print("OK" if not bad else "BAD: " + " | ".join(bad))
PY
)"
assert_eq "OK" "$i3_bind_check" "i3 bindsym exec commands have no unquoted ';' or ','"

echo ""
echo "=== 2. Distribution Detection Matrix ==="
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

test_distro() {
  local name="$1" content="$2" exp_family="$3" exp_mgr="$4"
  local f="$TMP_DIR/os-release-$name"
  printf '%s\n' "$content" > "$f"
  local out
  out="$(FOCUSOS_OS_RELEASE="$f" bash -c "source '$FOCUSOS_ROOT/lib/distro.sh'; detect_distro; printf '%s:%s' \"\$DISTRO_FAMILY\" \"\$PKG_MANAGER\"")"
  assert_eq "${exp_family}:${exp_mgr}" "$out" "Distro detection: $name"
}

test_distro "debian13"    $'ID=debian\nVERSION_ID="13"\nPRETTY_NAME="Debian GNU/Linux 13 (trixie)"' "debian" "apt"
test_distro "ubuntu24"    $'ID=ubuntu\nID_LIKE=debian\nPRETTY_NAME="Ubuntu 24.04 LTS"'              "debian" "apt"
test_distro "mint"        $'ID=linuxmint\nID_LIKE=ubuntu\nPRETTY_NAME="Linux Mint"'               "debian" "apt"
test_distro "popos"       $'ID=pop\nID_LIKE="ubuntu debian"\nPRETTY_NAME="Pop!_OS"'               "debian" "apt"
test_distro "arch"        $'ID=arch\nPRETTY_NAME="Arch Linux"'                                    "arch"   "pacman"
test_distro "manjaro"     $'ID=manjaro\nID_LIKE=arch\nPRETTY_NAME="Manjaro Linux"'                "arch"   "pacman"
test_distro "endeavouros" $'ID=endeavouros\nID_LIKE=arch\nPRETTY_NAME="EndeavourOS"'              "arch"   "pacman"
test_distro "fedora"      $'ID=fedora\nVERSION_ID=41\nPRETTY_NAME="Fedora Linux 41"'              "fedora" "dnf"
test_distro "unsupported" $'ID=slackware\nPRETTY_NAME="Slackware Linux"'                          "unsupported" "unknown"

echo ""
echo "=== 3. Package Mapping Completeness ==="
REQUIRED_KEYS=(
  core_utils fonts_roboto fonts_jetbrains papirus_icons
  xorg i3 polybar rofi dunst picom feh mpv xss_lock i3lock brightnessctl playerctl acpi upower
  kitty zsh tmux fzf ripgrep fd zoxide btop yazi caja
  mpd rmpc pipewire_tools neovim gcc clang gdb lldb cmake ninja make git python nodejs npm typescript
  obsidian flameshot pdf_reader kdenlive glaxnimate audacity
)

for family in debian arch fedora; do
  missing=0
  for key in "${REQUIRED_KEYS[@]}"; do
    val="$(bash -c "DISTRO_FAMILY='$family'; FOCUSOS_ROOT='$FOCUSOS_ROOT'; source '$FOCUSOS_ROOT/lib/common.sh'; source '$FOCUSOS_ROOT/lib/pkg.sh'; load_package_map; resolve_package '$key'")"
    if [[ -z "$val" ]]; then
      fail "Missing package key '$key' in packages/${family}.conf"
      missing=$((missing + 1))
    fi
  done
  if [[ "$missing" -eq 0 ]]; then
    pass "All ${#REQUIRED_KEYS[@]} required keys mapped in packages/${family}.conf"
  fi
done

echo ""
echo "=== 4. Isolated HOME: Config Install, Backup, Idempotency, Theme Engine & Rollback ==="
SANDBOX_HOME="$TMP_DIR/home"
SANDBOX_LOGS="$TMP_DIR/logs"
SANDBOX_BACKUPS="$TMP_DIR/backups"
mkdir -p "$SANDBOX_HOME/.config/kitty" "$SANDBOX_HOME/.config/nvim"
printf '%s\n' '# original user kitty config' > "$SANDBOX_HOME/.config/kitty/kitty.conf"
printf '%s\n' '-- original user nvim config' > "$SANDBOX_HOME/.config/nvim/init.lua"
printf '%s\n' '# original bashrc' > "$SANDBOX_HOME/.bashrc"

# 4a. Dry-run must NOT modify anything
if FOCUSOS_HOME="$SANDBOX_HOME" FOCUSOS_CONFIG_DIR="$SANDBOX_HOME/.config" FOCUSOS_LOCAL_BIN="$SANDBOX_HOME/.local/bin" \
   FOCUSOS_LOG_DIR="$SANDBOX_LOGS" FOCUSOS_BACKUP_ROOT="$SANDBOX_BACKUPS" \
   "$FOCUSOS_ROOT/install.sh" --all --config-only --dry-run --yes >/dev/null; then
  pass "Isolated --all --config-only --dry-run exited 0"
else
  fail "Isolated --all --config-only --dry-run failed"
fi
assert_eq "# original user kitty config" "$(cat "$SANDBOX_HOME/.config/kitty/kitty.conf")" "Dry-run preserved existing kitty.conf"

# 4b. Real config-only install in isolated sandbox
if FOCUSOS_HOME="$SANDBOX_HOME" FOCUSOS_CONFIG_DIR="$SANDBOX_HOME/.config" FOCUSOS_LOCAL_BIN="$SANDBOX_HOME/.local/bin" \
   FOCUSOS_LOG_DIR="$SANDBOX_LOGS" FOCUSOS_BACKUP_ROOT="$SANDBOX_BACKUPS" \
   "$FOCUSOS_ROOT/install.sh" --all --config-only --yes >/dev/null; then
  pass "Isolated --all --config-only install exited 0"
else
  fail "Isolated --all --config-only install failed"
fi

# Verify backups were created
if find "$SANDBOX_BACKUPS" -name 'manifest.tsv' | grep -q .; then
  pass "Backup manifest created before overwriting existing configs"
else
  fail "Backup manifest missing"
fi

# Verify FocusVault structure & templates
for folder in 00-Inbox 01-Daily 02-Projects 03-Learning 04-Programming 05-Content-Creation 06-Resources 07-Archive Templates; do
  [[ -d "$SANDBOX_HOME/FocusVault/$folder" ]] && pass "FocusVault/$folder exists" || fail "FocusVault/$folder missing"
done
[[ -f "$SANDBOX_HOME/FocusVault/Templates/Daily-Note.md" ]] && pass "FocusVault Daily-Note template exists" || fail "Daily-Note template missing"
[[ -f "$SANDBOX_HOME/.config/focusos/focusos.zshrc" ]] && pass "Deployed focusos.zshrc exists" || fail "focusos.zshrc missing"
grep -Fq "focusos.zshrc" "$SANDBOX_HOME/.zshrc" && pass "Managed ZSHRC block added to ~/.zshrc" || fail "Managed ZSHRC block missing in ~/.zshrc"
grep -Fq "JetBrainsMono Nerd Font" "$SANDBOX_HOME/.config/kitty/kitty.conf" && pass "Kitty configured with JetBrainsMono Nerd Font" || fail "Kitty Nerd Font config missing"
grep -Fq "RecordingDevice=pipewire" "$SANDBOX_HOME/.config/audacity/audacity.cfg" && pass "Audacity configured for PipeWire voice/mic recording" || fail "Audacity PipeWire config missing"

# 4c. Idempotent repeated install
if FOCUSOS_HOME="$SANDBOX_HOME" FOCUSOS_CONFIG_DIR="$SANDBOX_HOME/.config" FOCUSOS_LOCAL_BIN="$SANDBOX_HOME/.local/bin" \
   FOCUSOS_LOG_DIR="$SANDBOX_LOGS" FOCUSOS_BACKUP_ROOT="$SANDBOX_BACKUPS" \
   "$FOCUSOS_ROOT/install.sh" --all --config-only --yes >/dev/null; then
  pass "Repeated idempotent install exited 0"
else
  fail "Repeated idempotent install failed"
fi

# 4d. Theme engine modes + dynamic contrast check
for mode in mocha warm cool mono; do
  if FOCUSOS_HOME="$SANDBOX_HOME" FOCUSOS_CONFIG_DIR="$SANDBOX_HOME/.config" \
     "$SANDBOX_HOME/.local/bin/focus-theme" "$mode" --no-reload >/dev/null; then
    pass "focus-theme $mode applied cleanly"
  else
    fail "focus-theme $mode failed"
  fi
done

if FOCUSOS_HOME="$SANDBOX_HOME" FOCUSOS_CONFIG_DIR="$SANDBOX_HOME/.config" \
   "$SANDBOX_HOME/.local/bin/focus-theme" dynamic "$FOCUSOS_ROOT/wallpapers/focusos-mocha.ppm" --no-reload >/dev/null; then
  pass "focus-theme dynamic extracted palette from wallpaper"
else
  fail "focus-theme dynamic failed"
fi

# Verify WCAG contrast >= 7.0 on dynamically generated fg/bg
contrast_ok="$(python3 -c "
import json, sys
sys.path.insert(0, '$FOCUSOS_ROOT/scripts')
import importlib.util
spec = importlib.util.spec_from_file_location('fp', '$FOCUSOS_ROOT/scripts/focus-palette.py')
fp = importlib.util.module_from_spec(spec); spec.loader.exec_module(fp)
p = json.load(open('$SANDBOX_HOME/.config/focusos/theme/colors.json'))
fg_c = fp.contrast_ratio(p['fg'], p['bg'])
ac_c = fp.contrast_ratio(p['accent'], p['bg'])
print('OK' if fg_c >= 7.0 and ac_c >= 4.5 else f'LOW:{fg_c:.2f}/{ac_c:.2f}')
")"
assert_eq "OK" "$contrast_ok" "Dynamic theme enforces WCAG contrast (fg>=7:1, accent>=4.5:1)"

# 4e. Rollback / uninstall restores original configs
if FOCUSOS_HOME="$SANDBOX_HOME" FOCUSOS_CONFIG_DIR="$SANDBOX_HOME/.config" FOCUSOS_LOCAL_BIN="$SANDBOX_HOME/.local/bin" \
   FOCUSOS_LOG_DIR="$SANDBOX_LOGS" FOCUSOS_BACKUP_ROOT="$SANDBOX_BACKUPS" \
   "$FOCUSOS_ROOT/install.sh" --uninstall --yes >/dev/null; then
  pass "Uninstall/rollback exited 0"
else
  fail "Uninstall/rollback failed"
fi

# Restore from the first backup (which holds original user configs)
FIRST_BACKUP="$(find "$SANDBOX_BACKUPS" -mindepth 1 -maxdepth 1 -type d | sort | head -n1)"
bash -c "FOCUSOS_ROOT='$FOCUSOS_ROOT'; FOCUSOS_BACKUP_ROOT='$SANDBOX_BACKUPS'; source '$FOCUSOS_ROOT/lib/common.sh'; rollback_backup '$FIRST_BACKUP'" >/dev/null
assert_eq "# original user kitty config" "$(cat "$SANDBOX_HOME/.config/kitty/kitty.conf")" "Rollback restored original kitty.conf"
assert_eq "-- original user nvim config" "$(cat "$SANDBOX_HOME/.config/nvim/init.lua")" "Rollback restored original nvim/init.lua"
[[ -d "$SANDBOX_HOME/FocusVault" ]] && pass "Uninstall preserved user FocusVault" || fail "Uninstall deleted FocusVault!"

echo ""
echo "========================================"
printf 'FocusOS Test Summary: %d passed, %d failed\n' "$PASS" "$FAIL"
echo "========================================"
[[ "$FAIL" -eq 0 ]]
