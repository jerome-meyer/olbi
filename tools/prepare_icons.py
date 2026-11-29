#!/usr/bin/env python3
"""Prépare les icônes officielles d'OLBI pour Godot 4, Linux (hicolor) et Windows (NSIS/.ico).

- Si assets/branding/olbi_logo.png existe : le convertit proprement (recadrage carré + anti-aliasing).
- Sinon : génère une icône Pure-ASCII haute résolution (512x512) bleu nuit polaire + lanterne ambre
  + flocons & lune minimaliste, fidèle à la direction artistique d'OLBI.

Génère :
  - assets/icons/olbi_512.png
  - assets/icons/olbi_256.png
  - assets/icons/olbi.ico (multi-résolutions 16, 32, 48, 64, 128, 256 px)
"""

from __future__ import annotations

import math
import os
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BRANDING_CANDIDATES = [
    os.path.join(ROOT_DIR, "assets", "branding", "olbi_logo.jpeg"),
    os.path.join(ROOT_DIR, "assets", "branding", "olbi_logo.jpg"),
    os.path.join(ROOT_DIR, "assets", "branding", "olbi_logo.png"),
]
ICONS_DIR = os.path.join(ROOT_DIR, "assets", "icons")

ICO_SIZES = [(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
BG_POLAR_NIGHT = (5, 9, 22, 255)  # #050916


def _find_monospace_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        "/usr/share/fonts/jetbrains-mono-fonts/JetBrainsMono-Bold.ttf",
        "/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-Bold.ttf",
        "/usr/share/fonts/dejavu-sans-mono-fonts/DejaVuSansMono-Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf",
        "/usr/share/fonts/liberation-mono/LiberationMono-Bold.ttf",
        "/usr/share/fonts/gnu-free/FreeMonoBold.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                continue
    return ImageFont.load_default()


def _generate_fallback_icon(size: int = 512) -> Image.Image:
    """Icône Pure-ASCII nuit polaire (#050916 -> #0d1830) avec lanterne ambre rayonnante."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = img.load()

    cx, cy = size * 0.5, size * 0.54
    margin = int(size * 0.045)
    radius = int(size * 0.19)

    # 1. Fond arrondi nuit polaire avec dégradé vertical et doux halo ambre au centre
    mask = Image.new("L", (size, size), 0)
    mdraw = ImageDraw.Draw(mask)
    mdraw.rounded_rectangle([margin, margin, size - margin, size - margin], radius=radius, fill=255)
    mpx = mask.load()

    for y in range(size):
        ty = y / float(size)
        # Ciel nuit polaire -> neige nocturne subtile en bas
        r0 = 6.0 + 12.0 * (ty ** 1.3)
        g0 = 11.0 + 21.0 * (ty ** 1.3)
        b0 = 24.0 + 36.0 * (ty ** 1.2)
        for x in range(size):
            a = mpx[x, y]
            if a == 0:
                continue
            dx = (x - cx) / (size * 0.34)
            dy = (y - cy) / (size * 0.34)
            d2 = dx * dx + dy * dy
            glow = math.exp(-d2 * 1.65)
            core = math.exp(-d2 * 6.5)

            r = r0 + 145.0 * glow + 100.0 * core
            g = g0 + 82.0 * glow + 92.0 * core
            b = b0 + 16.0 * glow + 34.0 * core
            px[x, y] = (
                max(0, min(255, int(r))),
                max(0, min(255, int(g))),
                max(0, min(255, int(b))),
                a,
            )

    draw = ImageDraw.Draw(img)

    # 2. Cadre terminal fin bleu-glace
    draw.rounded_rectangle(
        [margin + 6, margin + 6, size - margin - 6, size - margin - 6],
        radius=max(8, radius - 6),
        outline=(116, 154, 206, 195),
        width=max(2, size // 110),
    )

    # 3. Croissant de lune & étoiles Pure-ASCII discrètes en haut
    font_small = _find_monospace_font(int(size * 0.068))
    stars = [
        (0.18, 0.16, ".", (148, 184, 232, 200)),
        (0.32, 0.12, "*", (188, 218, 255, 225)),
        (0.68, 0.14, ".", (140, 176, 226, 190)),
        (0.79, 0.21, "'", (184, 214, 252, 215)),
        (0.21, 0.78, ".", (124, 162, 214, 175)),
        (0.77, 0.76, "*", (166, 200, 245, 195)),
    ]
    for sx, sy, ch, col in stars:
        draw.text((int(size * sx), int(size * sy)), ch, fill=col, font=font_small, anchor="mm")

    # 4. Lanterne Pure-ASCII lumineuse (couche glow + couche nette)
    font_art = _find_monospace_font(int(size * 0.105))
    lantern_lines = [
        "  .-.  ",
        " _|=|_ ",
        " | * | ",
        " |(*)| ",
        " '===' ",
    ]

    glow_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(glow_layer)
    line_step = int(size * 0.092)
    start_y = int(size * 0.34)

    for idx, line in enumerate(lantern_lines):
        ly = start_y + idx * line_step
        is_flame = idx in (2, 3)
        gcol = (255, 184, 72, 230) if is_flame else (210, 148, 72, 165)
        gdraw.text((int(cx), ly), line, fill=gcol, font=font_art, anchor="mm")

    glow_layer = glow_layer.filter(ImageFilter.GaussianBlur(radius=size * 0.022))
    img = Image.alpha_composite(img, glow_layer)
    draw = ImageDraw.Draw(img)

    for idx, line in enumerate(lantern_lines):
        ly = start_y + idx * line_step
        if idx in (2, 3):
            col = (255, 228, 148, 255)
        elif idx == 0:
            col = (182, 212, 248, 255)
        else:
            col = (224, 172, 102, 255)
        draw.text((int(cx), ly), line, fill=col, font=font_art, anchor="mm")

    # 5. Signature discrète "OLBI" en bas
    font_title = _find_monospace_font(int(size * 0.105))
    draw.text((int(cx), int(size * 0.85)), "OLBI", fill=(214, 232, 255, 245), font=font_title, anchor="mm")

    # Appliquer le masque arrondi final proprement
    final = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    final.paste(img, (0, 0), mask)
    return final


def _square_frame(src: Image.Image, pad_ratio: float = 0.06) -> Image.Image:
    """Met au carré sans déformation (recadrage centré + fine marge nuit polaire #050916 si besoin)."""
    w, h = src.size
    if w == h:
        return src
    # Recadrage carré centré sur le sujet principal ("OLBI" + voyageur + lune)
    # avec une légère marge latérale de sécurité si la largeur du logo dépasse h.
    crop_w = min(w, int(round(h * (1.0 + pad_ratio * 2.0))))
    crop_h = min(h, crop_w)
    left = (w - crop_w) // 2
    top = (h - crop_h) // 2
    cropped = src.crop((left, top, left + crop_w, top + crop_h))

    if crop_w == crop_h:
        return cropped

    # Complète en carré parfait avec des bandes nuit polaire #050916 (zéro écrasement)
    side = max(crop_w, crop_h)
    canvas = Image.new("RGBA", (side, side), BG_POLAR_NIGHT)
    canvas.paste(cropped, ((side - crop_w) // 2, (side - crop_h) // 2), cropped)
    return canvas


def _apply_rounded_icon_mask(img: Image.Image, radius_ratio: float = 0.14) -> Image.Image:
    size = img.width
    mask = Image.new("L", (size, size), 0)
    mdraw = ImageDraw.Draw(mask)
    rad = int(round(size * radius_ratio))
    mdraw.rounded_rectangle([0, 0, size - 1, size - 1], radius=rad, fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    return out


def _load_or_build_master() -> tuple[Image.Image, str]:
    for candidate in BRANDING_CANDIDATES:
        if os.path.isfile(candidate):
            src = Image.open(candidate).convert("RGBA")
            squared = _square_frame(src, pad_ratio=0.06)
            resized = squared.resize((512, 512), Image.Resampling.LANCZOS)
            return _apply_rounded_icon_mask(resized, radius_ratio=0.14), candidate
    return _generate_fallback_icon(512), "fallback Pure-ASCII généré"


def main() -> int:
    os.makedirs(ICONS_DIR, exist_ok=True)
    master, source_label = _load_or_build_master()

    path_512 = os.path.join(ICONS_DIR, "olbi_512.png")
    path_256 = os.path.join(ICONS_DIR, "olbi_256.png")
    path_ico = os.path.join(ICONS_DIR, "olbi.ico")

    master.save(path_512, format="PNG")
    master.resize((256, 256), Image.Resampling.LANCZOS).save(path_256, format="PNG")
    master.save(path_ico, format="ICO", sizes=ICO_SIZES)

    print(f"[prepare_icons] Source : {source_label}")
    print(f"[prepare_icons] Générés : {path_512}, {path_256}, {path_ico} ({len(ICO_SIZES)} tailles)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
