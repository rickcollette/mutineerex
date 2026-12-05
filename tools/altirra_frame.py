"""Save Altirra's real emulator frame to a PNG.

Runs Altirra's own "Copy Frame to Clipboard" menu command (Edit.CopyFrame) by
posting its menu ID to the main window, so the emulator on the private test
desktop is never activated, then reads the bitmap back from the clipboard.
The clipboard is shared with the user's desktop: its previous contents are
replaced.
"""
from __future__ import annotations

import ctypes
import time
from ctypes import wintypes
from pathlib import Path

from PIL import ImageGrab

WM_COMMAND = 0x0111
MF_BYPOSITION = 0x0400

user32 = ctypes.windll.user32
user32.GetMenu.argtypes = [wintypes.HWND]
user32.GetMenu.restype = wintypes.HMENU
user32.GetMenuItemCount.argtypes = [wintypes.HMENU]
user32.GetSubMenu.argtypes = [wintypes.HMENU, ctypes.c_int]
user32.GetSubMenu.restype = wintypes.HMENU
user32.GetMenuItemID.argtypes = [wintypes.HMENU, ctypes.c_int]
user32.GetMenuItemID.restype = wintypes.UINT
user32.GetMenuStringW.argtypes = [wintypes.HMENU, wintypes.UINT, wintypes.LPWSTR, ctypes.c_int, wintypes.UINT]
user32.PostMessageW.argtypes = [wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM]


def _find_item(menu, wanted: str) -> int | None:
    count = user32.GetMenuItemCount(menu)
    for index in range(max(count, 0)):
        buffer = ctypes.create_unicode_buffer(256)
        user32.GetMenuStringW(menu, index, buffer, 256, MF_BYPOSITION)
        text = buffer.value.replace("&", "").split("\t")[0].strip()
        sub = user32.GetSubMenu(menu, index)
        if sub:
            found = _find_item(sub, wanted)
            if found is not None:
                return found
        elif text == wanted:
            return user32.GetMenuItemID(menu, index)
    return None


def main_window(proc) -> int:
    for window in proc.window_snapshot():
        if window["class"] == "AltirraMainWindow":
            return int(window["handle"])
    raise RuntimeError("no Altirra main window")


def save_frame(proc, target: Path, timeout: float = 5.0) -> Path:
    """Copy the current emulator frame and save it as PNG at target."""
    hwnd = main_window(proc)
    menu = user32.GetMenu(hwnd)
    if not menu:
        raise RuntimeError("Altirra main window has no menu")
    item = _find_item(menu, "Copy Frame to Clipboard")
    if item is None:
        raise RuntimeError("Altirra has no 'Copy Frame to Clipboard' menu item")
    # Clear first so a stale clipboard image cannot be mistaken for the frame.
    if user32.OpenClipboard(None):
        user32.EmptyClipboard()
        user32.CloseClipboard()
    user32.PostMessageW(hwnd, WM_COMMAND, item, 0)
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        time.sleep(0.2)
        try:
            image = ImageGrab.grabclipboard()
        except OSError:
            continue
        if image is not None and not isinstance(image, list):
            target.parent.mkdir(parents=True, exist_ok=True)
            image.convert("RGB").save(target)
            return target
    raise RuntimeError("Altirra did not put a frame on the clipboard")
