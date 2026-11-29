"""Generate SoundBloom branding assets from references/logo.png.

Creates:
- Transparent PNG variants (16..1024 px)
- Windows multi-size ICO (16, 24, 32, 48, 64, 128, 256)
- Monochrome light and dark PNG variants (for tray/small sizes)
- Android adaptive icon foreground & background layers
- Desktop/mobile splash screens (light and dark)
"""

from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
SRC_LOGO = ROOT / "references" / "logo.png"
OUT_DIR = ROOT / "assets" / "branding"


def extract_transparent_logo(img: Image.Image) -> Image.Image:
    """Preserve existing alpha if present; otherwise trim connected near-white background."""
    rgba = img.convert("RGBA")
    min_alpha, _ = rgba.split()[3].getextrema()
    if min_alpha < 10:
        bbox = rgba.getbbox()
        return rgba.crop(bbox) if bbox else rgba

    w, h = rgba.size
    px = rgba.load()

    visited = bytearray(w * h)
    stack: list[tuple[int, int]] = []

    def is_bg(r: int, g: int, b: int) -> bool:
        return r >= 242 and g >= 242 and b >= 242 and max(r, g, b) - min(r, g, b) <= 14

    for x in range(w):
        stack.append((x, 0))
        stack.append((x, h - 1))
    for y in range(h):
        stack.append((0, y))
        stack.append((w - 1, y))

    while stack:
        cx, cy = stack.pop()
        if cx < 0 or cy < 0 or cx >= w or cy >= h:
            continue
        idx = cy * w + cx
        if visited[idx]:
            continue
        visited[idx] = 1
        r, g, b, _ = px[cx, cy]
        if is_bg(r, g, b):
            px[cx, cy] = (r, g, b, 0)
            stack.append((cx + 1, cy))
            stack.append((cx - 1, cy))
            stack.append((cx, cy + 1))
            stack.append((cx, cy - 1))

    bbox = rgba.getbbox()
    return rgba.crop(bbox) if bbox else rgba


def make_square(img: Image.Image, size: int, padding_ratio: float = 0.08) -> Image.Image:
    """Center image cleanly inside a square canvas of `size` x `size`."""
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    usable = int(round(size * (1.0 - 2.0 * padding_ratio)))
    scale = min(usable / img.width, usable / img.height)
    nw = max(1, int(round(img.width * scale)))
    nh = max(1, int(round(img.height * scale)))
    resized = img.resize((nw, nh), Image.Resampling.LANCZOS)
    ox = (size - nw) // 2
    oy = (size - nh) // 2
    canvas.paste(resized, (ox, oy), resized)
    return canvas


def make_monochrome(img: Image.Image, color: tuple[int, int, int]) -> Image.Image:
    """Create a crisp silhouette + highlight monochrome variant from alpha & luminance."""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    src_px = rgba.load()
    dst_px = out.load()
    cr, cg, cb = color
    for y in range(h):
        for x in range(w):
            r, g, b, a = src_px[x, y]
            if a == 0:
                continue
            # Preserve internal glass shading contrast slightly in alpha
            lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            mono_a = int(a * (0.55 + 0.45 * (1.0 - lum * 0.65)))
            dst_px[x, y] = (cr, cg, cb, min(255, max(0, mono_a)))
    return out


def make_splash(logo_square: Image.Image, size: tuple[int, int], dark: bool) -> Image.Image:
    """Generate clean minimal Liquid Glass splash screen."""
    w, h = size
    bg = Image.new("RGBA", (w, h), (9, 14, 26, 255) if dark else (244, 248, 255, 255))
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    cx, cy = w // 2, h // 2
    r1 = int(min(w, h) * 0.32)
    r2 = int(min(w, h) * 0.28)
    if dark:
        draw.ellipse((cx - r1 - 90, cy - r1, cx + r1 - 90, cy + r1), fill=(14, 165, 233, 42))
        draw.ellipse((cx - r2 + 90, cy - r2, cx + r2 + 90, cy + r2), fill=(139, 92, 246, 42))
    else:
        draw.ellipse((cx - r1 - 90, cy - r1, cx + r1 - 90, cy + r1), fill=(56, 189, 248, 36))
        draw.ellipse((cx - r2 + 90, cy - r2, cx + r2 + 90, cy + r2), fill=(167, 139, 250, 36))
    overlay = overlay.filter(ImageFilter.GaussianBlur(radius=max(16, min(w, h) // 14)))
    bg = Image.alpha_composite(bg, overlay)

    mark_size = int(min(w, h) * 0.26)
    mark = logo_square.resize((mark_size, mark_size), Image.Resampling.LANCZOS)
    bg.paste(mark, ((w - mark_size) // 2, (h - mark_size) // 2), mark)
    return bg


def main() -> None:
    if not SRC_LOGO.exists():
        raise FileNotFoundError(f"Missing approved logo at {SRC_LOGO}")

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    raw = Image.open(SRC_LOGO)
    trimmed = extract_transparent_logo(raw)
    trimmed.save(OUT_DIR / "soundbloom_logo_trimmed.png")

    master_1024 = make_square(trimmed, 1024, padding_ratio=0.07)
    master_1024.save(OUT_DIR / "soundbloom_logo_1024.png")

    for sz in (16, 24, 32, 48, 64, 128, 256, 512):
        make_square(trimmed, sz, padding_ratio=0.07).save(OUT_DIR / f"soundbloom_logo_{sz}.png")

    # Windows multi-resolution ICO
    ico_sizes = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    master_1024.save(OUT_DIR / "soundbloom.ico", format="ICO", sizes=ico_sizes)

    # Monochrome variants (light ink for light backgrounds, white ink for dark/tray)
    mono_light = make_monochrome(master_1024, (248, 250, 252))
    mono_dark = make_monochrome(master_1024, (15, 23, 42))
    for sz in (24, 32, 64, 256):
        mono_light.resize((sz, sz), Image.Resampling.LANCZOS).save(
            OUT_DIR / f"soundbloom_mono_white_{sz}.png"
        )
        mono_dark.resize((sz, sz), Image.Resampling.LANCZOS).save(
            OUT_DIR / f"soundbloom_mono_dark_{sz}.png"
        )

    # Android Adaptive Icon layers (432x432 xxxhdpi canvas with safe-zone padding)
    adaptive_fg = make_square(trimmed, 432, padding_ratio=0.22)
    adaptive_fg.save(OUT_DIR / "android_adaptive_foreground.png")
    adaptive_bg = Image.new("RGBA", (432, 432), (11, 18, 34, 255))
    adaptive_bg.save(OUT_DIR / "android_adaptive_background.png")

    # Splash screens
    make_splash(master_1024, (1920, 1080), dark=True).save(OUT_DIR / "splash_desktop_dark.png")
    make_splash(master_1024, (1920, 1080), dark=False).save(OUT_DIR / "splash_desktop_light.png")
    make_splash(master_1024, (1080, 2400), dark=True).save(OUT_DIR / "splash_mobile_dark.png")

    print(f"Generated branding assets in {OUT_DIR}")


if __name__ == "__main__":
    main()
