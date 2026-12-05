# FOCUSOS — Universal Linux Developer & Creative Workstation

**FocusOS** is a lightweight, keyboard-driven, cross-distribution Linux workstation installer and configuration suite built around **i3 (X11)**, **Polybar**, **Catppuccin Mocha + Warm Yellow**, and a **dynamic wallpaper color engine**.

It preserves your existing desktop environment (e.g., MATE on Debian 13, Sway on Manjaro, GNOME on Fedora/Ubuntu), backs up every modified configuration before touching it, and provides one-command rollback.

---

## Supported Distributions

| Distribution | Support Tier | Package Manager | Notes |
|---|---|---|---|
| **Debian 13 (Trixie)** | First-class | `apt` | Preserves MATE; Flatpak opt-in for Obsidian/Glaxnimate fallback |
| **Arch Linux** | First-class | `pacman` | Native repo first; AUR opt-in (`--allow-aur`), never auto-installs helper |
| **Ubuntu** | First-class | `apt` | Uses Debian family mapping |
| **Fedora** | First-class | `dnf` | Native repo first; Flatpak opt-in |
| **Manjaro / EndeavourOS** | Secondary | `pacman` | Uses Arch family mapping |
| **Linux Mint / Pop!_OS** | Secondary | `apt` | Uses Debian family mapping |
| **Other Linux** | Report-only | — | Prints required dependency list; `--config-only` still works |

---

## Quick Start

```bash
cd ~/focusos

# One-command full setup (installs, configures, bootstraps, and verifies everything)
./install.sh --full

# Or step-by-step:
# 1. Inspect hardware, OS, and currently installed tools (read-only)
./install.sh --check

# 2. Preview everything without making any changes
./install.sh --all --dry-run

# 3. Interactive module selection
./install.sh --interactive

# 4. Install specific modules
./install.sh --core --desktop --terminal
./install.sh --development
./install.sh --productivity
./install.sh --creative
./install.sh --all

# Separate package installation from configuration deployment:
./install.sh --all --packages-only
./install.sh --all --config-only
```

### Additional Flags
- `--dry-run` — Simulate every command, backup, and file write.
- `--no-backup` — Skip backing up existing configs (not recommended).
- `--allow-flatpak` — Permit Flatpak fallback for apps absent from native repos (e.g. Obsidian on Debian/Fedora).
- `--allow-aur` — Permit AUR installs via existing `paru`/`yay` on Arch-based distros.
- `-y, --yes` — Non-interactive confirmation.
- `--uninstall` — Restore the most recent backup manifest and remove FocusOS helper scripts.

---

## Visual Identity & Dynamic Theme Engine

Default palette: **Catppuccin Mocha + Warm Yellow** (`#1E1E2E` base, `#313244` surface, `#45475A` overlay, `#CDD6F4` text, `#F9E2AF` accent, `#CBA6F7` lavender, `#A6E3A1` green, `#F38BA8` red).

Typography: **Roboto** (UI) + **JetBrains Mono** (terminals & code).

### Theme & Wallpaper Commands
```bash
focus-theme mocha            # Default Catppuccin Mocha + warm yellow
focus-theme warm             # Warm espresso + yellow/cream accents
focus-theme cool             # Cool slate + blue/lavender accents
focus-theme mono             # Monochrome charcoal + single accent
focus-theme dynamic [image]  # Extract WCAG-contrast-safe palette from wallpaper
focus-theme restore-default  # Restore Catppuccin Mocha default

focus-wallpaper select       # Pick wallpaper from ~/Pictures/Wallpapers (Rofi)
focus-wallpaper next         # Cycle forward
focus-wallpaper previous     # Cycle backward
```

Shared palette files are written to `~/.config/focusos/theme/`:
- `colors.json`, `colors.sh`, `colors.lua`
- Synchronized targets: **i3**, **Polybar**, **Kitty**, **Rofi**, **Dunst**, **Neovim**, **Yazi**, **rmpc**, **Obsidian**, and **Xresources**.

---

## Keybindings (i3)

| Shortcut | Action |
|---|---|
| `Super + Enter` | Open Kitty terminal |
| `Super + d` | Rofi application launcher |
| `Super + Tab` | Rofi window switcher |
| `Super + e` / `Super + Shift + e` | Yazi (terminal) / Caja (GUI) |
| `Super + n` / `Super + m` / `Super + o` | Neovim / rmpc (Music) / Obsidian |
| `Super + a` / `Super + Shift + a` | Audio output, port & microphone switcher (`focus-audio`) / Volume mixer (`pavucontrol`) |
| `Super + 1..6` | Switch workspaces (`LEARN`, `CODE`, `WEB`, `NOTES`, `MEDIA`, `TERMINAL`) |
| `Super + h/j/k/l` | Focus left/down/up/right |
| `Super + q` | Close window |
| `Print` / `Super + Print` | Flameshot screenshot / Toggle screen recorder |
| `Super + Shift + w` | Wallpaper selector (Rofi preview) |
| `Super + Ctrl + Right` / `Left` | Next / previous wallpaper |
| `Super + Shift + t` / `Super + Ctrl + t` | Cycle FocusOS theme / Dynamic wallpaper theme |
| `Super + Escape` | Lock screen (`i3lock`) |
| `Super + Shift + x` | Exit i3 (return to login screen / MATE) |

---

## Productivity & System Utilities

- `focus-timer work` / `short` / `long` / `custom <minutes>` — Lightweight Pomodoro timer with desktop notifications (zero background daemon).
- `focus-sysinfo` — Inspect RAM usage, top memory processes, and enabled startup services.
- `~/FocusVault/` — Organized Obsidian vault with Daily, Project, Learning, and Weekly Review templates.

---

## Rollback & Returning to Your Previous Desktop

1. **Return to MATE / previous desktop**: Press `Super + Shift + x` to exit i3, then choose MATE (or your previous session) in your display manager. FocusOS never removes existing desktop environments.
2. **Restore previous configs**:
   ```bash
   ./install.sh --uninstall
   ```
   Backups are stored in `backups/<timestamp>/` with a `manifest.tsv` mapping each original path. Personal files, `~/Music`, and `~/FocusVault` are never deleted.

---

## Automated Tests

```bash
./tests/run_tests.sh
```

Validates:
- Bash syntax (`bash -n`) across all scripts and optional `shellcheck`
- OS detection across simulated Debian 13, Ubuntu, Linux Mint, Pop!_OS, Arch, Manjaro, EndeavourOS, Fedora, and unsupported distros
- Package mapping completeness for `debian.conf`, `arch.conf`, `fedora.conf`
- Isolated `$HOME` dry-run, real config deployment, backup creation, idempotent re-runs, dynamic theme contrast guarantees, and full rollback (`--uninstall`)
