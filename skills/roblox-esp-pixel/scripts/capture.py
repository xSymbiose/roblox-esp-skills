"""Lossless capture of the Roblox window's client area, from roblox-esp-skills.

    python capture.py out.png

Windows only. Screenshots shared as JPEG blur every edge into gray, so a pixel audit needs a PNG
taken straight from the window. Uses PrintWindow (PW_RENDERFULLCONTENT), which reads the window
even when another window covers it; falls back to a screen grab. Not minimized.
"""
import ctypes
import ctypes.wintypes as wt
import sys

from PIL import ImageGrab

user32 = ctypes.windll.user32
try:
    ctypes.windll.shcore.SetProcessDpiAwareness(2)  # per-monitor aware: real pixels, no scaling
except Exception:
    user32.SetProcessDPIAware()


def find_roblox():
    found = []
    proc = ctypes.WINFUNCTYPE(ctypes.c_bool, wt.HWND, wt.LPARAM)

    def callback(hwnd, _):
        if user32.IsWindowVisible(hwnd):
            buf = ctypes.create_unicode_buffer(256)
            user32.GetWindowTextW(hwnd, buf, 256)
            if buf.value == "Roblox":
                found.append(hwnd)
        return True

    user32.EnumWindows(proc(callback), 0)
    return found[0] if found else None


def print_window(hwnd, width, height):
    gdi32 = ctypes.windll.gdi32
    window_dc = user32.GetDC(hwnd)
    memory_dc = gdi32.CreateCompatibleDC(window_dc)
    bitmap = gdi32.CreateCompatibleBitmap(window_dc, width, height)
    gdi32.SelectObject(memory_dc, bitmap)
    ok = user32.PrintWindow(hwnd, memory_dc, 1 | 2)  # PW_CLIENTONLY | PW_RENDERFULLCONTENT

    class BITMAPINFOHEADER(ctypes.Structure):
        _fields_ = [
            ("biSize", wt.DWORD), ("biWidth", ctypes.c_long), ("biHeight", ctypes.c_long),
            ("biPlanes", wt.WORD), ("biBitCount", wt.WORD), ("biCompression", wt.DWORD),
            ("biSizeImage", wt.DWORD), ("biXPelsPerMeter", ctypes.c_long),
            ("biYPelsPerMeter", ctypes.c_long), ("biClrUsed", wt.DWORD), ("biClrImportant", wt.DWORD),
        ]

    header = BITMAPINFOHEADER()
    header.biSize = ctypes.sizeof(BITMAPINFOHEADER)
    header.biWidth, header.biHeight = width, -height  # top-down rows
    header.biPlanes, header.biBitCount = 1, 32
    buffer = ctypes.create_string_buffer(width * height * 4)
    gdi32.GetDIBits(memory_dc, bitmap, 0, height, buffer, ctypes.byref(header), 0)
    gdi32.DeleteObject(bitmap)
    gdi32.DeleteDC(memory_dc)
    user32.ReleaseDC(hwnd, window_dc)
    if not ok:
        return None
    from PIL import Image

    image = Image.frombuffer("RGBA", (width, height), buffer, "raw", "BGRA", 0, 1).convert("RGB")
    if image.getextrema() == ((0, 0), (0, 0), (0, 0)):
        return None  # an all-black frame: the window did not render into the bitmap
    return image


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "capture.png"
    hwnd = find_roblox()
    if not hwnd:
        sys.exit("no visible window titled Roblox")
    rect = wt.RECT()
    user32.GetClientRect(hwnd, ctypes.byref(rect))
    if rect.right == 0 or rect.bottom == 0 or user32.IsIconic(hwnd):
        sys.exit("the Roblox window is minimized: restore it (it can stay behind other windows)")
    origin = wt.POINT(0, 0)
    user32.ClientToScreen(hwnd, ctypes.byref(origin))
    image = print_window(hwnd, rect.right, rect.bottom)
    source = "PrintWindow"
    if image is None:
        box = (origin.x, origin.y, origin.x + rect.right, origin.y + rect.bottom)
        image = ImageGrab.grab(bbox=box, all_screens=True)
        source = "screen grab (the window must be uncovered)"
    image.save(out)
    print(f"{out}: {rect.right}x{rect.bottom} client pixels, {source}")


if __name__ == "__main__":
    main()
