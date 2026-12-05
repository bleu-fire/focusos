#!/usr/bin/env python3
"""FocusOS Polybar Animated Brand GIF Overlay (GTK3 transparent popup)."""

from __future__ import annotations

import os
import signal
import subprocess
import sys
from pathlib import Path

try:
    import cairo
    import gi

    gi.require_version("Gdk", "3.0")
    gi.require_version("Gtk", "3.0")
    from gi.repository import Gdk, GdkPixbuf, GLib, Gtk
except Exception:
    sys.exit(0)


GIF_PATH = Path(os.environ.get("FOCUSOS_BRAND_GIF", str(Path.home() / ".config/polybar/brand.gif")))
SIZE = int(os.environ.get("FOCUSOS_BRAND_SIZE", "32"))
POS_X = int(os.environ.get("FOCUSOS_BRAND_X", "8"))
POS_Y = int(os.environ.get("FOCUSOS_BRAND_Y", "5"))


class BrandGifOverlay(Gtk.Window):
    def __init__(self, gif_path: Path) -> None:
        super().__init__(type=Gtk.WindowType.POPUP)
        self.set_type_hint(Gdk.WindowTypeHint.DOCK)
        self.set_decorated(False)
        self.set_resizable(False)
        self.set_skip_taskbar_hint(True)
        self.set_skip_pager_hint(True)
        self.set_accept_focus(False)
        self.set_keep_above(False)
        self.set_app_paintable(True)
        self.set_default_size(SIZE, SIZE)
        self.set_size_request(SIZE, SIZE)
        self.resize(SIZE, SIZE)
        geom = Gdk.Geometry()
        geom.min_width = SIZE
        geom.min_height = SIZE
        geom.max_width = SIZE
        geom.max_height = SIZE
        self.set_geometry_hints(
            None,
            geom,
            Gdk.WindowHints.MIN_SIZE | Gdk.WindowHints.MAX_SIZE,
        )

        screen = self.get_screen()
        visual = screen.get_rgba_visual()
        if visual is not None and screen.is_composited():
            self.set_visual(visual)

        self.anim = GdkPixbuf.PixbufAnimation.new_from_file(str(gif_path))
        self.iter = self.anim.get_iter(None)
        self.current_pb = self._scaled_frame()

        area = Gtk.DrawingArea()
        area.set_size_request(SIZE, SIZE)
        area.connect("draw", self.on_draw)
        self.add(area)

        self.add_events(Gdk.EventMask.BUTTON_PRESS_MASK)
        self.connect("button-press-event", self.on_click)
        self.connect("destroy", Gtk.main_quit)

        self.move(POS_X, POS_Y)
        self.show_all()
        self.resize(SIZE, SIZE)
        self._schedule_next()

    def _scaled_frame(self) -> GdkPixbuf.Pixbuf:
        pb = self.iter.get_pixbuf()
        return pb.scale_simple(SIZE, SIZE, GdkPixbuf.InterpType.BILINEAR)

    def _schedule_next(self) -> None:
        delay = self.iter.get_delay_time()
        if delay < 0:
            return
        GLib.timeout_add(max(20, delay), self._advance)

    def _advance(self) -> bool:
        if self.iter.advance(None):
            self.current_pb = self._scaled_frame()
            self.queue_draw()
        self._schedule_next()
        return False

    def on_draw(self, _widget: Gtk.Widget, cr: cairo.Context) -> bool:
        cr.save()
        cr.set_operator(cairo.OPERATOR_CLEAR)
        cr.paint()
        cr.restore()
        if self.current_pb is not None:
            Gdk.cairo_set_source_pixbuf(cr, self.current_pb, 0, 0)
            cr.paint()
        return False

    def on_click(self, _widget: Gtk.Widget, event: Gdk.EventButton) -> bool:
        if event.button == 1:
            subprocess.Popen(["rofi", "-show", "drun"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return True


def main() -> int:
    if not GIF_PATH.is_file() or not os.environ.get("DISPLAY"):
        return 0
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    signal.signal(signal.SIGTERM, signal.SIG_DFL)
    BrandGifOverlay(GIF_PATH)
    Gtk.main()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
