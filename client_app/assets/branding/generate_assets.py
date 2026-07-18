#!/usr/bin/env python3
"""
Quiz App BD — branding asset generator.

Generates the master app icon (1024x1024), the round variant, the
Play Store / bdapps Store feature graphic banner (1024x500), an Open
Graph social-share image (1200x630), and all derived Android + Web
PWA sizes.

Design language:
  - Brand gradient: blue (#1E40AF) -> emerald (#10B981), 135 deg.
  - Foreground glyph: a stylised white "Q" with a small dot accent,
    drawn entirely with PIL geometry (no font dependency for the
    glyph itself, so it stays crisp at every size).
  - Banner typography: Arial Black for "Quiz App BD", Arial Bold for
    the tagline.

Re-runnable: just `python3 generate_assets.py` from this directory.

Output files (relative to this script's directory):
    assets/branding/app_icon_master.png                1024x1024
    assets/branding/app_icon_master_round.png          1024x1024
    assets/branding/feature_graphic_1024x500.png       1024x500
    assets/branding/social_share_1200x630.png          1200x630
    android/app/src/main/res/mipmap-*dpi/ic_launcher*.png
    web/icons/Icon-{192,512}.png
    web/icons/Icon-maskable-{192,512}.png
"""

from __future__ import annotations

import math
import os
import sys
from pathlib import Path
from typing import Iterable

from PIL import Image, ImageDraw, ImageFilter, ImageFont

# -----------------------------------------------------------------------------
# Brand
# -----------------------------------------------------------------------------

BRAND_BLUE = (30, 64, 175, 255)       # #1E40AF
BRAND_EMERALD = (16, 185, 129, 255)   # #10B981
WHITE = (255, 255, 255, 255)
WHITE_SOFT = (255, 255, 255, 230)
DARK = (15, 23, 42, 255)              # slate-900 — for OG image text

# macOS system fonts we use for the banner / OG image.
FONT_BLACK = "/System/Library/Fonts/Supplemental/Arial Black.ttf"
FONT_BOLD = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"
FONT_REGULAR = "/System/Library/Fonts/Supplemental/Arial.ttf"

ROOT = Path(__file__).resolve().parent
CLIENT_APP = ROOT.parent
ANDROID_RES = CLIENT_APP / "android" / "app" / "src" / "main" / "res"
WEB_ICONS = CLIENT_APP / "web" / "icons"


# -----------------------------------------------------------------------------
# Drawing primitives
# -----------------------------------------------------------------------------


def _diagonal_gradient(size: tuple[int, int]) -> Image.Image:
    """Returns a 135-degree diagonal gradient blue->emerald at the given size."""
    w, h = size
    grad = Image.new("RGBA", size, BRAND_BLUE)
    px = grad.load()
    # Diagonal axis: (0,0) -> (w,h). Project each pixel onto the axis.
    denom = (w * w + h * h) ** 0.5 or 1.0
    for y in range(h):
        for x in range(w):
            t = (x * w + y * h) / (denom * denom)  # 0..1
            r = int(BRAND_BLUE[0] * (1 - t) + BRAND_EMERALD[0] * t)
            g = int(BRAND_BLUE[1] * (1 - t) + BRAND_EMERALD[1] * t)
            b = int(BRAND_BLUE[2] * (1 - t) + BRAND_EMERALD[2] * t)
            px[x, y] = (r, g, b, 255)
    return grad


def _draw_q_glyph(canvas: Image.Image, center: tuple[int, int],
                  radius: int, color: tuple[int, int, int, int]) -> None:
    """Draws a stylised "Q" — a thick ring + a tail — at the given centre.

    The ring is the main letter; the tail is a short angled stroke that
    exits the ring at the bottom-right. This reads as "Q" instantly at
    every size from 48px upward.
    """
    cx, cy = center
    d = ImageDraw.Draw(canvas)
    ring_w = max(4, int(radius * 0.32))
    # Outer ring
    d.ellipse(
        [cx - radius, cy - radius, cx + radius, cy + radius],
        outline=color,
        width=ring_w,
    )
    # Inner subtle dot accent (the quiz "knowledge dot")
    inner_r = max(2, int(radius * 0.10))
    d.ellipse(
        [cx - inner_r, cy - inner_r, cx + inner_r, cy + inner_r],
        fill=color,
    )
    # Tail (angled stroke from bottom-right out and down)
    tail_thickness = max(3, int(radius * 0.28))
    tail_inner = int(radius * 0.45)
    tail_outer = int(radius * 0.95)
    x0 = cx + int(tail_inner * math.cos(math.radians(40)))
    y0 = cy + int(tail_inner * math.sin(math.radians(40)))
    x1 = cx + int(tail_outer * math.cos(math.radians(40)))
    y1 = cy + int(tail_outer * math.sin(math.radians(40)))
    d.line([(x0, y0), (x1, y1)], fill=color, width=tail_thickness)
    # Rounded tail cap
    cap_r = tail_thickness // 2
    d.ellipse(
        [x1 - cap_r, y1 - cap_r, x1 + cap_r, y1 + cap_r],
        fill=color,
    )


def _draw_round_icon(canvas: Image.Image) -> None:
    """A perfectly round icon — gradient circle + white Q centred."""
    w, h = canvas.size
    # Background is a circle filled with the diagonal gradient.
    bg = _diagonal_gradient((w, h))
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, w - 1, h - 1], fill=255)
    canvas.paste(bg, (0, 0), mask)
    _draw_q_glyph(canvas, (w // 2, h // 2), int(min(w, h) * 0.34), WHITE)


def _draw_square_icon(canvas: Image.Image) -> None:
    """A square icon — full-bleed gradient + white Q centred.

    For Android adaptive icons, Android clips the foreground to a
    circle automatically when the icon is rendered on the home
    launcher; we therefore keep the gradient rectangular for the
    legacy bitmap and the adaptive-icon background vector already
    handles the bleed.
    """
    w, h = canvas.size
    bg = _diagonal_gradient((w, h))
    canvas.paste(bg, (0, 0))
    _draw_q_glyph(canvas, (w // 2, h // 2), int(min(w, h) * 0.34), WHITE)


def _draw_maskable_icon(canvas: Image.Image, size: tuple[int, int]) -> None:
    """Maskable icon: 1024x1024 with the glyph safely inside the inner
    66% safe-zone (Android Web maskable spec)."""
    bg = _diagonal_gradient(size)
    canvas.paste(bg, (0, 0))
    _draw_q_glyph(canvas, (size[0] // 2, size[1] // 2), int(size[0] * 0.22), WHITE)


# -----------------------------------------------------------------------------
# Banner / OG image
# -----------------------------------------------------------------------------


def _safe_font(path: str, size: int) -> ImageFont.FreeTypeFont:
    """Load a font, falling back to PIL default if the system font is missing."""
    if os.path.exists(path):
        try:
            return ImageFont.truetype(path, size=size)
        except Exception:
            pass
    return ImageFont.load_default()


def _draw_centered_text(d: ImageDraw.ImageDraw, text: str,
                        font: ImageFont.ImageFont,
                        center: tuple[int, int],
                        fill: tuple[int, int, int, int],
                        max_width: int | None = None) -> None:
    """Draw `text` horizontally centred at (cx,cy), shrinking if needed."""
    bbox = d.textbbox((0, 0), text, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    if max_width and tw > max_width:
        # Simple iterative shrink until it fits.
        cur = font
        for trial in range(40):
            sh = int(cur.size * (max_width / tw))
            if sh >= cur.size:
                break
            cur = _safe_font(FONT_BLACK, max(8, sh))
            bbox = d.textbbox((0, 0), text, font=cur)
            tw = bbox[2] - bbox[0]
            if tw <= max_width:
                font = cur
                break
        bbox = d.textbbox((0, 0), text, font=font)
        tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    x = int(center[0] - tw / 2 - bbox[0])
    y = int(center[1] - th / 2 - bbox[1])
    d.text((x, y), text, font=font, fill=fill)


def _draw_left_aligned(d: ImageDraw.ImageDraw, text: str,
                       font: ImageFont.ImageFont,
                       left_xy: tuple[int, int],
                       fill: tuple[int, int, int, int]) -> None:
    """Draw `text` with its top-left at (x,y)."""
    d.text(left_xy, text, font=font, fill=fill)


def draw_feature_graphic(out_path: Path) -> None:
    """1024x500 banner for Play / bdapps Store."""
    W, H = 1024, 500
    img = _diagonal_gradient((W, H))
    d = ImageDraw.Draw(img)

    # ----- Left: Q logo on a slightly darker translucent circle (depth)
    logo_cx, logo_cy = 200, H // 2
    logo_r = 130
    halo = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    hd = ImageDraw.Draw(halo)
    hd.ellipse(
        [logo_cx - logo_r - 12, logo_cy - logo_r - 12,
         logo_cx + logo_r + 12, logo_cy + logo_r + 12],
        fill=(255, 255, 255, 36),
    )
    halo = halo.filter(ImageFilter.GaussianBlur(8))
    img.alpha_composite(halo)
    _draw_q_glyph(img, (logo_cx, logo_cy), int(logo_r * 0.78), WHITE)

    # ----- Center-left: app name + tagline
    title_font = _safe_font(FONT_BLACK, 78)
    sub_font = _safe_font(FONT_BOLD, 30)
    small_font = _safe_font(FONT_BOLD, 22)

    title_x = 360
    title_y = 170
    _draw_left_aligned(d, "Quiz App BD", title_font, (title_x, title_y), WHITE)
    _draw_left_aligned(d, "Daily quizzes, billed to your mobile account.",
                       sub_font, (title_x, title_y + 92), WHITE_SOFT)
    _draw_left_aligned(d, "Built for Bangladesh  -  bdapps Carrier Billing",
                       small_font, (title_x, title_y + 138), WHITE_SOFT)

    # ----- Right edge: bdapps badge pill
    pill_w, pill_h = 200, 56
    pill_x2 = W - 50
    pill_x1 = pill_x2 - pill_w
    pill_y1 = H - 90
    pill_y2 = pill_y1 + pill_h
    d.rounded_rectangle(
        [pill_x1, pill_y1, pill_x2, pill_y2],
        radius=pill_h // 2,
        fill=(255, 255, 255, 36),
    )
    pill_font = _safe_font(FONT_BLACK, 26)
    pill_text = "bdapps"
    bbox = d.textbbox((0, 0), pill_text, font=pill_font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    cx = (pill_x1 + pill_x2) // 2
    cy = (pill_y1 + pill_y2) // 2
    d.text(
        (int(cx - tw / 2 - bbox[0]), int(cy - th / 2 - bbox[1])),
        pill_text, font=pill_font, fill=WHITE,
    )

    img.save(out_path, "PNG", optimize=True)
    print(f"  wrote {out_path.relative_to(ROOT)} ({W}x{H})")


def draw_social_share(out_path: Path) -> None:
    """1200x630 Open Graph share card — light theme for sharing."""
    W, H = 1200, 630
    img = Image.new("RGBA", (W, H), (255, 255, 255, 255))

    # Hero panel (left half) with the gradient
    panel_w = 540
    panel = _diagonal_gradient((panel_w, H))
    img.paste(panel, (0, 0))
    _draw_q_glyph(img, (panel_w // 2, H // 2), int(min(panel_w, H) * 0.30), WHITE)

    # Right side: copy
    d = ImageDraw.Draw(img)
    title_font = _safe_font(FONT_BLACK, 84)
    sub_font = _safe_font(FONT_BOLD, 36)
    small_font = _safe_font(FONT_BOLD, 26)

    text_x = 600
    _draw_left_aligned(d, "Quiz App BD", title_font, (text_x, 200), DARK)
    _draw_left_aligned(d, "Daily trivia. One quiz a day.",
                       sub_font, (text_x, 320), (71, 85, 105, 255))
    _draw_left_aligned(d, "Subscribed via bdapps carrier billing -",
                       small_font, (text_x, 410), (71, 85, 105, 255))
    _draw_left_aligned(d, "BDT 2.00 / day, charged to your mobile account.",
                       small_font, (text_x, 446), (71, 85, 105, 255))

    # Bottom: small URL-ish badge
    badge_font = _safe_font(FONT_BOLD, 22)
    _draw_left_aligned(d, "Quiz App BD  -  made for Bangladesh",
                       badge_font, (text_x, 540), (148, 163, 184, 255))

    img.save(out_path, "PNG", optimize=True)
    print(f"  wrote {out_path.relative_to(ROOT)} ({W}x{H})")


# -----------------------------------------------------------------------------
# Master icon
# -----------------------------------------------------------------------------


def draw_master_icons() -> None:
    """Draw the two 1024x1024 master copies (square + round)."""
    # Square master
    img = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    _draw_square_icon(img)
    out = ROOT / "app_icon_master.png"
    img.save(out, "PNG", optimize=True)
    print(f"  wrote {out.relative_to(ROOT)} (1024x1024 square)")

    # Round master
    img = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    _draw_round_icon(img)
    out = ROOT / "app_icon_master_round.png"
    img.save(out, "PNG", optimize=True)
    print(f"  wrote {out.relative_to(ROOT)} (1024x1024 round)")


# -----------------------------------------------------------------------------
# Android mipmaps
# -----------------------------------------------------------------------------


ANDROID_DENSITIES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

# Adaptive-icon foreground PNG is always 108x108 — the OS handles
# scaling relative to the device's density bucket. Reference:
# https://developer.android.com/develop/ui/views/launch/icon_design_adaptive
ADAPTIVE_FOREGROUND_SIZE = 108


def draw_android_icons() -> None:
    """Write ic_launcher.png + ic_launcher_round.png at 5 densities,
    and ic_launcher_foreground.png (108x108) at the same densities."""
    for folder, size in ANDROID_DENSITIES.items():
        target_dir = ANDROID_RES / folder
        target_dir.mkdir(parents=True, exist_ok=True)

        # Square launcher icon
        img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        _draw_square_icon(img)
        img.save(target_dir / "ic_launcher.png", "PNG", optimize=True)
        print(f"  wrote android/.../{folder}/ic_launcher.png ({size}x{size})")

        # Round launcher icon
        img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        _draw_round_icon(img)
        img.save(target_dir / "ic_launcher_round.png", "PNG", optimize=True)
        print(f"  wrote android/.../{folder}/ic_launcher_round.png ({size}x{size})")

        # Adaptive-icon foreground (always 108x108 regardless of density)
        img = Image.new("RGBA", (ADAPTIVE_FOREGROUND_SIZE, ADAPTIVE_FOREGROUND_SIZE),
                        (0, 0, 0, 0))
        # Foreground lives inside the safe-zone: 66% of the 108x108
        # canvas, centred. We render the Q at ~34% of canvas radius.
        _draw_q_glyph(
            img,
            (ADAPTIVE_FOREGROUND_SIZE // 2, ADAPTIVE_FOREGROUND_SIZE // 2),
            int(ADAPTIVE_FOREGROUND_SIZE * 0.34),
            WHITE,
        )
        img.save(target_dir / "ic_launcher_foreground.png", "PNG", optimize=True)
        print(
            f"  wrote android/.../{folder}/ic_launcher_foreground.png "
            f"({ADAPTIVE_FOREGROUND_SIZE}x{ADAPTIVE_FOREGROUND_SIZE})"
        )


# -----------------------------------------------------------------------------
# Web PWA icons
# -----------------------------------------------------------------------------


WEB_ICON_SIZES = [
    (192, "Icon-192.png", False),
    (512, "Icon-512.png", False),
    (192, "Icon-maskable-192.png", True),
    (512, "Icon-maskable-512.png", True),
]


def draw_web_icons() -> None:
    """Write the PWA icons referenced by web/manifest.json."""
    WEB_ICONS.mkdir(parents=True, exist_ok=True)
    for size, filename, maskable in WEB_ICON_SIZES:
        img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        if maskable:
            _draw_maskable_icon(img, (size, size))
        else:
            _draw_square_icon(img)
        out = WEB_ICONS / filename
        img.save(out, "PNG", optimize=True)
        print(f"  wrote web/icons/{filename} ({size}x{size}{' maskable' if maskable else ''})")


# -----------------------------------------------------------------------------
# Entry point
# -----------------------------------------------------------------------------


def main() -> int:
    print("Quiz App BD - branding asset generator")
    print("=" * 50)

    print("\n[1/4] Master icons...")
    draw_master_icons()

    print("\n[2/4] Banner / OG share images...")
    draw_feature_graphic(ROOT / "feature_graphic_1024x500.png")
    draw_social_share(ROOT / "social_share_1200x630.png")

    print("\n[3/4] Android mipmap icons (5 densities)...")
    draw_android_icons()

    print("\n[4/4] Web PWA icons...")
    draw_web_icons()

    print("\nDone.")
    return 0


if __name__ == "__main__":
    sys.exit(main())