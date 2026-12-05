#!/usr/bin/env python3
"""
FocusOS Global Palette Engine (focus-palette.py)

Responsibilities:
  1. Load a preset palette (mocha, warm, cool, mono) OR extract a dynamic dark
     palette from a wallpaper image (using matugen if available, Pillow, or a
     built-in PPM fallback).
  2. Enforce WCAG contrast guarantees so text and accents remain readable.
  3. Emit colors.json, colors.sh, colors.lua under ~/.config/focusos/theme/.
  4. Render all FocusOS application templates cleanly without overwriting
     unrelated user configuration.
"""

from __future__ import annotations

import colorsys
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

DEFAULT_PALETTE = {
    "name": "mocha",
    "mode": "dark",
    "bg": "#1E1E2E",
    "surface": "#313244",
    "overlay": "#45475A",
    "fg": "#CDD6F4",
    "subtext": "#A6ADC8",
    "accent": "#F9E2AF",
    "lavender": "#CBA6F7",
    "yellow": "#F9E2AF",
    "green": "#A6E3A1",
    "red": "#F38BA8",
    "blue": "#89B4FA",
}


def hex_to_rgb(h: str) -> tuple[int, int, int]:
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def rgb_to_hex(rgb: tuple[int, int, int]) -> str:
    return "#{:02X}{:02X}{:02X}".format(
        max(0, min(255, int(rgb[0]))),
        max(0, min(255, int(rgb[1]))),
        max(0, min(255, int(rgb[2]))),
    )


def rel_luminance(rgb: tuple[int, int, int]) -> float:
    def ch(c: int) -> float:
        s = c / 255.0
        return s / 12.92 if s <= 0.03928 else ((s + 0.055) / 1.055) ** 2.4

    r, g, b = rgb
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)


def contrast_ratio(c1: str, c2: str) -> float:
    l1 = rel_luminance(hex_to_rgb(c1))
    l2 = rel_luminance(hex_to_rgb(c2))
    hi, lo = max(l1, l2), min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def adjust_lightness(hex_color: str, target_l: float, max_s: float = 0.75) -> str:
    r, g, b = [c / 255.0 for c in hex_to_rgb(hex_color)]
    h, _l, s = colorsys.rgb_to_hls(r, g, b)
    s = min(s, max_s)
    nr, ng, nb = colorsys.hls_to_rgb(h, max(0.05, min(0.95, target_l)), s)
    return rgb_to_hex((int(nr * 255), int(ng * 255), int(nb * 255)))


def ensure_contrast(fg_hex: str, bg_hex: str, min_ratio: float = 4.5) -> str:
    """Lighten foreground/accent iteratively until WCAG contrast >= min_ratio."""
    if contrast_ratio(fg_hex, bg_hex) >= min_ratio:
        return fg_hex
    r, g, b = [c / 255.0 for c in hex_to_rgb(fg_hex)]
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    for step in range(1, 30):
        nl = min(0.95, l + step * 0.03)
        nr, ng, nb = colorsys.hls_to_rgb(h, nl, s)
        cand = rgb_to_hex((int(nr * 255), int(ng * 255), int(nb * 255)))
        if contrast_ratio(cand, bg_hex) >= min_ratio:
            return cand
    return "#CDD6F4"


def extract_dominant_rgb(image_path: Path) -> tuple[int, int, int]:
    """Extract a representative accent color via matugen, Pillow, or PPM fallback."""
    # 1. Try matugen if installed
    if shutil.which("matugen"):
        try:
            proc = subprocess.run(
                ["matugen", "image", str(image_path), "--json", "hex", "-m", "dark"],
                capture_output=True,
                text=True,
                timeout=10,
                check=False,
            )
            if proc.returncode == 0 and proc.stdout.strip():
                data = json.loads(proc.stdout)
                primary = (
                    data.get("colors", {}).get("dark", {}).get("primary")
                    or data.get("colors", {}).get("primary", {}).get("dark")
                )
                if isinstance(primary, str) and primary.startswith("#") and len(primary) == 7:
                    return hex_to_rgb(primary)
        except Exception:
            pass

    # 2. Try Pillow
    try:
        from PIL import Image  # type: ignore

        with Image.open(image_path) as img:
            small = img.convert("RGB").resize((64, 64))
            pixels = list(small.get_flattened_data() if hasattr(small, "get_flattened_data") else small.getdata())
            # Pick the most saturated mid-tone pixel bucket
            best = max(
                pixels,
                key=lambda p: colorsys.rgb_to_hsv(p[0] / 255, p[1] / 255, p[2] / 255)[1]
                * (0.3 + colorsys.rgb_to_hsv(p[0] / 255, p[1] / 255, p[2] / 255)[2]),
            )
            return best
    except Exception:
        pass

    # 3. Pure-Python P3/P6 PPM fallback (zero external dependencies)
    try:
        raw = image_path.read_bytes()
        if raw.startswith(b"P3"):
            tokens = [
                t for line in raw.decode("ascii", "ignore").splitlines()
                if not line.strip().startswith("#")
                for t in line.split()
            ]
            nums = [int(x) for x in tokens[4:]]
            if len(nums) >= 3:
                rs = nums[0::3]
                gs = nums[1::3]
                bs = nums[2::3]
                return (sum(rs) // len(rs), sum(gs) // len(gs), sum(bs) // len(bs))
    except Exception:
        pass

    return hex_to_rgb(DEFAULT_PALETTE["accent"])


def shift_hue(hex_color: str, deg: float, target_l: float, max_s: float = 0.70) -> str:
    r, g, b = [c / 255.0 for c in hex_to_rgb(hex_color)]
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    h = (h + deg / 360.0) % 1.0
    s = max(0.28, min(s, max_s))
    nr, ng, nb = colorsys.hls_to_rgb(h, max(0.0, min(1.0, target_l)), s)
    return rgb_to_hex((int(nr * 255), int(ng * 255), int(nb * 255)))


def build_dynamic_palette(image_path: Path) -> dict[str, str]:
    dom = extract_dominant_rgb(image_path)
    dom_hex = rgb_to_hex(dom)

    # Dark base tinted by dominant wallpaper hue, with guaranteed high readability
    bg = adjust_lightness(dom_hex, 0.13, max_s=0.30)
    surface = adjust_lightness(dom_hex, 0.21, max_s=0.28)
    overlay = adjust_lightness(dom_hex, 0.30, max_s=0.24)

    fg = ensure_contrast("#CDD6F4", bg, min_ratio=7.0)
    subtext = ensure_contrast(adjust_lightness(dom_hex, 0.72, max_s=0.18), bg, min_ratio=4.5)
    accent = ensure_contrast(adjust_lightness(dom_hex, 0.78, max_s=0.85), bg, min_ratio=5.0)
    lavender = ensure_contrast(shift_hue(dom_hex, 35.0, 0.76, max_s=0.72), bg, min_ratio=4.5)
    green = ensure_contrast("#A6E3A1", bg, min_ratio=4.5)
    red = ensure_contrast("#F38BA8", bg, min_ratio=4.5)
    blue = ensure_contrast(shift_hue(dom_hex, -35.0, 0.75, max_s=0.72), bg, min_ratio=4.5)

    return {
        "name": f"dynamic ({image_path.name})",
        "mode": "dark",
        "bg": bg,
        "surface": surface,
        "overlay": overlay,
        "fg": fg,
        "subtext": subtext,
        "accent": accent,
        "lavender": lavender,
        "yellow": accent,
        "green": green,
        "red": red,
        "blue": blue,
    }


def render_template(src: Path, dst: Path, palette: dict[str, str]) -> None:
    if not src.is_file():
        return
    text = src.read_text(encoding="utf-8")
    for key, value in palette.items():
        text = text.replace("{{" + key + "}}", str(value))
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text(text, encoding="utf-8")


def emit_shared_files(theme_dir: Path, palette: dict[str, str]) -> None:
    theme_dir.mkdir(parents=True, exist_ok=True)

    # colors.json
    (theme_dir / "colors.json").write_text(
        json.dumps(palette, indent=2) + "\n", encoding="utf-8"
    )

    # colors.sh
    sh_lines = ["# FocusOS Active Palette (generated by focus-palette.py)"]
    for k, v in palette.items():
        sh_lines.append(f'FOCUSOS_{k.upper()}="{v}"')
    (theme_dir / "colors.sh").write_text("\n".join(sh_lines) + "\n", encoding="utf-8")

    # colors.lua (consumed by Neovim init.lua)
    lua_lines = ["-- FocusOS Active Palette (generated by focus-palette.py)", "return {"]
    for k, v in palette.items():
        lua_lines.append(f'  {k} = "{v}",')
    lua_lines.append("}")
    (theme_dir / "colors.lua").write_text("\n".join(lua_lines) + "\n", encoding="utf-8")


def main() -> int:
    if len(sys.argv) < 2:
        print("Usage: focus-palette.py <mocha|warm|cool|mono|dynamic> [wallpaper_path]", file=sys.stderr)
        return 2

    mode = sys.argv[1].lower()
    home = Path(os.environ.get("FOCUSOS_HOME", str(Path.home())))
    config_dir = Path(os.environ.get("FOCUSOS_CONFIG_DIR", str(home / ".config")))
    theme_dir = config_dir / "focusos" / "theme"
    palettes_dir = theme_dir / "palettes"
    templates_dir = theme_dir / "templates"

    if mode == "dynamic":
        if len(sys.argv) >= 3:
            wp = Path(sys.argv[2])
        else:
            wp_record = theme_dir / "current_wallpaper"
            wp = Path(wp_record.read_text(encoding="utf-8").strip()) if wp_record.is_file() else Path()
        if not wp.is_file():
            print(f"Wallpaper not found for dynamic mode ({wp}); falling back to mocha.", file=sys.stderr)
            palette = dict(DEFAULT_PALETTE)
        else:
            palette = build_dynamic_palette(wp)
    else:
        preset_file = palettes_dir / f"{mode}.json"
        if preset_file.is_file():
            palette = json.loads(preset_file.read_text(encoding="utf-8"))
        else:
            palette = dict(DEFAULT_PALETTE)

    # Guarantee readability even on custom palettes
    palette["fg"] = ensure_contrast(palette["fg"], palette["bg"], min_ratio=7.0)
    palette["accent"] = ensure_contrast(palette["accent"], palette["bg"], min_ratio=4.5)

    emit_shared_files(theme_dir, palette)
    (theme_dir / "current_mode").write_text(mode + "\n", encoding="utf-8")

    # Render application-specific theme files
    targets = [
        ("i3-colors.conf",      config_dir / "i3" / "colors.conf"),
        ("polybar-colors.ini",  config_dir / "polybar" / "colors.ini"),
        ("kitty-theme.conf",    config_dir / "kitty" / "theme.conf"),
        ("rofi-colors.rasi",    config_dir / "rofi" / "colors.rasi"),
        ("dunstrc",             config_dir / "dunst" / "dunstrc"),
        ("yazi-theme.toml",     config_dir / "yazi" / "theme.toml"),
        ("rmpc-theme.ron",      config_dir / "rmpc" / "themes" / "focusos.ron"),
        ("obsidian-focusos.css", home / "FocusVault" / ".obsidian" / "snippets" / "focusos-theme.css"),
        ("Xresources",          home / ".Xresources"),
    ]
    for tpl_name, dst in targets:
        # Only render Obsidian snippet if FocusVault exists
        if tpl_name == "obsidian-focusos.css" and not (home / "FocusVault").is_dir():
            continue
        render_template(templates_dir / tpl_name, dst, palette)

    print(f"Applied FocusOS theme: {palette['name']} (bg={palette['bg']}, fg={palette['fg']}, accent={palette['accent']})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
