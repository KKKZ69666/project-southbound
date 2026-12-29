#!/usr/bin/env python3
"""
Generates high-detail textures for MILESTONE 87 Comprehensive Graphics Enhancement:
1. assets/textures/foliage/leaf_palm_frond.png  (512x512 crisp serrated pinnate palm frond)
2. assets/textures/building_windows/albedo.png  (512x512 architectural glass + dark mullions + interior curtains/rooms)
3. assets/textures/building_windows/emission.png (512x512 randomized warm interior lit-room night mask)
4. Refines leaf_broadleaf.png & leaf_tropical.png to rich natural olive-forest tones (never neon lime)
"""

import os
import math
import random
from PIL import Image, ImageDraw, ImageFilter

ROOT = "/home/antigravity/project-southbound"
FOLIAGE_DIR = os.path.join(ROOT, "assets/textures/foliage")
WIN_DIR = os.path.join(ROOT, "assets/textures/building_windows")
os.makedirs(FOLIAGE_DIR, exist_ok=True)
os.makedirs(WIN_DIR, exist_ok=True)


def make_palm_frond():
    """Crisp 512x512 pinnate tropical palm frond with slender leaflets along an arched central rachis."""
    size = 512
    rng = random.Random(8710)
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    # Central rachis (stem) running from bottom center (y=504) to top center (y=18)
    cx = size * 0.5
    for i in range(60):
        t0 = i / 60.0
        t1 = (i + 1) / 60.0
        y0 = size * (0.98 - 0.94 * t0)
        y1 = size * (0.98 - 0.94 * t1)
        w = max(2, int(round(10 * (1.0 - 0.78 * t0))))
        col = (int(78 - 18 * t0), int(94 - 16 * t0), int(38 - 10 * t0), 255)
        draw.line([(cx, y0), (cx, y1)], fill=col, width=w)

    # 34 pairs of slender serrated palm leaflets sweeping outward & slightly upward toward tip
    pairs = 34
    for i in range(pairs):
        t = (i + 1.0) / (pairs + 1.5)
        y_base = size * (0.95 - 0.90 * t)
        # Envelope widest near mid-lower frond, tapering smoothly at base and tip
        env = math.sin(math.pow(t, 0.78) * math.pi)
        span = 228.0 * env * rng.uniform(0.92, 1.06)
        if span < 18.0:
            continue
        for side in (-1, 1):
            sweep_up = span * (0.28 + 0.34 * t) + rng.uniform(-6.0, 6.0)
            droop_tip = span * 0.14 * (1.0 - t)
            x_mid = cx + side * span * 0.54
            y_mid = y_base - sweep_up * 0.62
            x_tip = cx + side * span
            y_tip = y_base - sweep_up + droop_tip

            shade = rng.uniform(0.76, 1.14)
            # Grounded deep tropical olive-emerald palm tone (matching Refs 1, 2, 4, 5, 10)
            r = int(min(255, (42 + 22 * t) * shade))
            g = int(min(255, (74 + 30 * t) * shade))
            b = int(min(255, (28 + 10 * t) * shade))
            half_w = max(2.2, 6.8 * (0.45 + 0.55 * env))

            poly = [
                (cx, y_base - half_w * 0.55),
                (x_mid, y_mid - half_w),
                (x_tip, y_tip),
                (x_mid, y_mid + half_w * 0.75),
                (cx, y_base + half_w * 0.55),
            ]
            draw.polygon(poly, fill=(r, g, b, 255))
            # Subtle central vein highlight on each leaflet
            vr = int(min(255, r * 1.18))
            vg = int(min(255, g * 1.20))
            vb = int(min(255, b * 1.12))
            draw.line([(cx, y_base), (x_mid, y_mid), (x_tip, y_tip)], fill=(vr, vg, vb, 255), width=1)

    out_path = os.path.join(FOLIAGE_DIR, "leaf_palm_frond.png")
    img.save(out_path)
    print(f"Saved {out_path}")


def make_building_window_maps():
    """Architectural glass curtain-wall albedo + warm randomized interior night emission mask."""
    size = 512
    rng = random.Random(8787)
    albedo = Image.new("RGB", (size, size), (28, 32, 36))
    emiss = Image.new("RGB", (size, size), (0, 0, 0))
    da = ImageDraw.Draw(albedo)
    de = ImageDraw.Draw(emiss)

    cols = 8
    rows = 4
    cw = size // cols
    rh = size // rows

    for r in range(rows):
        for c in range(cols):
            x0 = c * cw + 4
            y0 = r * rh + 6
            x1 = (c + 1) * cw - 4
            y1 = (r + 1) * rh - 6

            # Dark metallic mullion frame border
            da.rectangle([c * cw, r * rh, (c + 1) * cw - 1, (r + 1) * rh - 1], fill=(32, 35, 39))

            # Glass pane interior with subtle vertical sky/room gradient & blinds
            tone = rng.uniform(0.78, 1.16)
            base_r = int(min(255, 38 * tone))
            base_g = int(min(255, 52 * tone))
            base_b = int(min(255, 64 * tone))
            da.rectangle([x0, y0, x1, y1], fill=(base_r, base_g, base_b))

            # Upper subtle sky reflection band
            da.rectangle([x0 + 2, y0 + 2, x1 - 2, y0 + (y1 - y0) // 3],
                         fill=(int(base_r * 1.25), int(base_g * 1.28), int(base_b * 1.32)))

            # Horizontal venetian blind / interior divider hints
            if rng.random() < 0.65:
                blind_h = int((y1 - y0) * rng.uniform(0.25, 0.62))
                da.rectangle([x0 + 2, y0 + 2, x1 - 2, y0 + blind_h],
                             fill=(int(base_r * 0.85 + 18), int(base_g * 0.85 + 16), int(base_b * 0.80 + 10)))

            # Vertical center sash
            mx = (x0 + x1) // 2
            da.line([(mx, y0), (mx, y1)], fill=(24, 27, 31), width=2)

            # ~52% of rooms lit at night with warm golden/amber/fluorescent variation (like Ref 1 & Ref 10)
            lit_roll = rng.random()
            if lit_roll < 0.52:
                if lit_roll < 0.36:
                    # Warm amber-gold tungsten interior
                    ec = (rng.randint(220, 255), rng.randint(155, 198), rng.randint(68, 108))
                elif lit_roll < 0.46:
                    # Soft cream office light
                    ec = (rng.randint(215, 245), rng.randint(196, 224), rng.randint(135, 165))
                else:
                    # Cool teal-white fluorescent office
                    ec = (rng.randint(160, 195), rng.randint(195, 220), rng.randint(205, 235))
                intensity = rng.uniform(0.55, 1.0)
                ec = (int(ec[0] * intensity), int(ec[1] * intensity), int(ec[2] * intensity))
                de.rectangle([x0 + 2, y0 + 3, x1 - 2, y1 - 3], fill=ec)
                # Subtle dark blind silhouette across top of lit window
                if rng.random() < 0.45:
                    bh = int((y1 - y0) * rng.uniform(0.18, 0.42))
                    de.rectangle([x0 + 2, y0 + 3, x1 - 2, y0 + bh],
                                 fill=(int(ec[0] * 0.42), int(ec[1] * 0.42), int(ec[2] * 0.42)))
                de.line([(mx, y0), (mx, y1)], fill=(0, 0, 0), width=2)

    emiss = emiss.filter(ImageFilter.GaussianBlur(radius=0.6))
    albedo.save(os.path.join(WIN_DIR, "albedo.png"))
    emiss.save(os.path.join(WIN_DIR, "emission.png"))
    print(f"Saved building_windows albedo.png and emission.png")


def deepen_foliage_tones():
    """Ground overly bright green foliage textures to natural olive-emerald tones (Refs 1, 3, 4, 6)."""
    targets = [
        ("leaf_broadleaf.png", (0.78, 0.80, 0.72)),
        ("leaf_tropical.png",  (0.76, 0.80, 0.70)),
        ("grass_lush_tuft.png", (0.86, 0.84, 0.74)),
        ("fern_frond.png",     (0.80, 0.82, 0.72)),
    ]
    for fname, mul in targets:
        p = os.path.join(FOLIAGE_DIR, fname)
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGBA")
        px = im.load()
        w, h = im.size
        for y in range(h):
            for x in range(w):
                r, g, b, a = px[x, y]
                if a > 0:
                    px[x, y] = (
                        int(min(255, r * mul[0])),
                        int(min(255, g * mul[1])),
                        int(min(255, b * mul[2])),
                        a,
                    )
        im.save(p)
        print(f"Color-graded {fname} to grounded olive-emerald")


if __name__ == "__main__":
    make_palm_frond()
    make_building_window_maps()
    deepen_foliage_tones()
    print("Done generating Stage 2.2 graphics reference enhancement textures.")
