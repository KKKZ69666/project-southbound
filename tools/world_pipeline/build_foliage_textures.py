#!/usr/bin/env python3
"""Generate crisp 512x512 RGBA alpha-cutout foliage, pine bough, fern, and 3D grass textures
for MILESTONE 87 Stage 2.2 from cached CC0 LeafSet photography + procedural botanical detail.
"""
import math
import os
import random
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

RAW_DIR = os.path.expanduser("~/tools/tex_raw")
OUT_DIR = "/home/antigravity/project-southbound/assets/textures/foliage"
os.makedirs(OUT_DIR, exist_ok=True)
SIZE = 512


def load_leafset_rgba(name: str, tint=(1.0, 1.0, 1.0)) -> Image.Image:
    d = os.path.join(RAW_DIR, name)
    col = Image.open(os.path.join(d, f"{name}_1K-PNG_Color.png")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    op = Image.open(os.path.join(d, f"{name}_1K-PNG_Opacity.png")).convert("L").resize((SIZE, SIZE), Image.LANCZOS)
    # Apply subtle color tint
    r, g, b = col.split()
    r = r.point(lambda v: min(255, int(v * tint[0])))
    g = g.point(lambda v: min(255, int(v * tint[1])))
    b = b.point(lambda v: min(255, int(v * tint[2])))
    out = Image.merge("RGBA", (r, g, b, op))
    return out


def make_leaf_cluster(out_name: str, sets, tint_base, seed_val: int):
    """Stamp dense overlapping real CC0 leaf clusters onto a 512x512 RGBA canopy card."""
    rng = random.Random(seed_val)
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    sources = [load_leafset_rgba(s, tint_base) for s in sets]
    # Draw subtle dark central twigs
    draw = ImageDraw.Draw(canvas)
    for ang_deg in range(-55, 65, 22):
        ang = math.radians(ang_deg - 90)
        x1 = SIZE * 0.5 + math.cos(ang) * 195
        y1 = SIZE * 0.88 + math.sin(ang) * 230
        draw.line([(SIZE * 0.5, SIZE * 0.92), (x1, y1)], fill=(62, 46, 32, 255), width=6)

    # Stamp 44 rotated/scaled leaf sub-clusters (dark inner core -> lush mid -> sunlit outer crown)
    for i in range(44):
        src = sources[i % len(sources)]
        layer_t = i / 43.0
        scale = rng.uniform(0.32, 0.56) * (1.08 - 0.18 * layer_t)
        nw = max(48, int(SIZE * scale))
        nh = max(48, int(SIZE * scale))
        patch = src.resize((nw, nh), Image.LANCZOS)
        # Inner leaves darker for natural canopy occlusion, outer leaves sunlit
        bright = rng.uniform(0.62, 0.84) if layer_t < 0.35 else rng.uniform(0.84, 1.16)
        patch = ImageEnhance.Brightness(patch).enhance(bright)
        patch = patch.rotate(rng.uniform(0, 360), expand=True, resample=Image.BICUBIC)
        ang = rng.uniform(0, math.tau)
        max_rad = SIZE * (0.18 if layer_t < 0.35 else 0.29)
        rad = rng.uniform(0, max_rad)
        cx = int(SIZE * 0.5 + math.cos(ang) * rad - patch.width * 0.5)
        cy = int(SIZE * 0.5 + math.sin(ang) * rad - patch.height * 0.5)
        canvas.alpha_composite(patch, (cx, cy))

    canvas.save(os.path.join(OUT_DIR, out_name))
    print(f"Saved {out_name}")


def make_pine_bough(out_name: str):
    """Feathery dark-emerald conifer pine bough card with central twig and rich layered needles."""
    rng = random.Random(77)
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)

    # Main woody branch + side sub-twigs
    draw.line([(SIZE * 0.5, SIZE * 0.96), (SIZE * 0.5, SIZE * 0.06)], fill=(64, 44, 30, 255), width=10)
    sub_twigs = []
    for y_t in range(14, 92, 7):
        y = SIZE * (y_t / 100.0)
        span = SIZE * 0.45 * math.sin((y_t / 100.0) * math.pi * 0.94)
        for side in (-1, 1):
            ex = SIZE * 0.5 + side * span
            ey = y - span * 0.26
            draw.line([(SIZE * 0.5, y), (ex, ey)], fill=(58, 40, 28, 255), width=4)
            sub_twigs.append((SIZE * 0.5, y, ex, ey))

    # Dense pine needle tufts radiating along every twig
    for x0, y0, x1, y1 in sub_twigs:
        steps = 24
        for s in range(steps):
            t = s / float(steps - 1)
            bx = x0 + (x1 - x0) * t
            by = y0 + (y1 - y0) * t
            for _ in range(6):
                ang = rng.uniform(0, math.tau)
                nlen = rng.uniform(15, 34) * (1.12 - 0.32 * t)
                nx = bx + math.cos(ang) * nlen
                ny = by + math.sin(ang) * nlen
                shade = rng.uniform(0.68, 1.18) * (0.84 + 0.22 * t)
                col = (
                    int(min(255, 30 * shade)),
                    int(min(255, 72 * shade)),
                    int(min(255, 28 * shade)),
                    255,
                )
                draw.line([(bx, by), (nx, ny)], fill=col, width=3)

    canvas.save(os.path.join(OUT_DIR, out_name))
    print(f"Saved {out_name}")


def make_grass_tuft(out_name: str, base_col, tip_col, blade_count: int,
                    height_range, width_range, flowers: bool, seed_val: int):
    """Lush 195-blade 3D grass tuft with smooth curved tapered polygon blades (shaded roots -> sunlit tips)."""
    rng = random.Random(seed_val)
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)

    # Sort back-to-front by shade so darker background blades sit behind bright sunlit foreground blades
    blades = []
    for _ in range(blade_count):
        x0 = rng.uniform(SIZE * 0.05, SIZE * 0.95)
        h = rng.uniform(height_range[0], height_range[1]) * SIZE
        lean = rng.uniform(-0.28, 0.28) * SIZE
        w_base = rng.uniform(width_range[0], width_range[1])
        shade = rng.uniform(0.66, 1.20)
        blades.append((shade, x0, h, lean, w_base))
    blades.sort(key=lambda b: b[0])

    for shade, x0, h, lean, w_base in blades:
        y0 = SIZE - 1
        segs = 7
        left_pts = []
        right_pts = []
        tip_x, tip_y = x0, y0 - h
        for s in range(segs + 1):
            t = s / float(segs)
            # Natural gravity arch curve
            cx = x0 + lean * (t * t)
            cy = y0 - h * t + abs(lean) * 0.14 * (t * t * t)
            hw = max(0.4, w_base * 0.5 * math.pow(1.0 - t, 0.82))
            left_pts.append((cx - hw, cy))
            right_pts.append((cx + hw, cy))
            if s == segs:
                tip_x, tip_y = cx, cy

        # Draw each tapered quad segment with smooth root-to-tip color gradient
        for s in range(segs):
            t_mid = (s + 0.5) / float(segs)
            col = (
                int(min(255, (base_col[0] * (1.0 - t_mid) + tip_col[0] * t_mid) * shade)),
                int(min(255, (base_col[1] * (1.0 - t_mid) + tip_col[1] * t_mid) * shade)),
                int(min(255, (base_col[2] * (1.0 - t_mid) + tip_col[2] * t_mid) * shade)),
                255,
            )
            poly = [left_pts[s], right_pts[s], right_pts[s + 1], left_pts[s + 1]]
            draw.polygon(poly, fill=col)

        if flowers and rng.random() < 0.11:
            fcol = rng.choice([(245, 212, 74, 255), (246, 244, 232, 255), (235, 134, 62, 255)])
            r = rng.uniform(4.2, 7.8)
            draw.ellipse([(tip_x - r, tip_y - r), (tip_x + r, tip_y + r)], fill=fcol)

    canvas.save(os.path.join(OUT_DIR, out_name))
    print(f"Saved {out_name}")


def make_fern_frond(out_name: str):
    """Detailed tropical forest fern frond card with grounded olive-emerald shading."""
    rng = random.Random(99)
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)

    # Draw 3 overlapping arching fern fronds per card
    for cx_off, tilt, scale in [(-65, -0.35, 0.88), (0, 0.0, 1.0), (65, 0.35, 0.88)]:
        bx = SIZE * 0.5 + cx_off * 0.35
        by = SIZE * 0.96
        length = SIZE * 0.86 * scale
        steps = 26
        for i in range(steps):
            t = i / float(steps - 1)
            sx = bx + math.sin(tilt) * length * t + tilt * 65 * (t * t)
            sy = by - math.cos(tilt) * length * t
            if i > 0:
                draw.line([(px, py), (sx, sy)], fill=(44, 66, 24, 255), width=max(2, int(6 * (1.0 - t))))
            if i >= 3:
                span = 88.0 * scale * math.sin(t * math.pi * 0.94)
                for side in (-1, 1):
                    lx = sx + side * span
                    ly = sy - span * 0.22
                    sh = rng.uniform(0.76, 1.12)
                    col = (int(min(255, (50 + 28 * t) * sh)), int(min(255, (86 + 34 * t) * sh)), int(min(255, (24 + 10 * t) * sh)), 255)
                    draw.polygon([
                        (sx, sy - 3),
                        (sx + side * span * 0.55, sy - span * 0.24 - 6),
                        (lx, ly),
                        (sx + side * span * 0.55, sy - span * 0.10 + 5),
                        (sx, sy + 3),
                    ], fill=col)
            px, py = sx, sy

    canvas.save(os.path.join(OUT_DIR, out_name))
    print(f"Saved {out_name}")


if __name__ == "__main__":
    make_leaf_cluster("leaf_broadleaf.png", ["LeafSet019", "LeafSet024"], (0.64, 0.78, 0.52), 11)
    make_leaf_cluster("leaf_tropical.png", ["LeafSet010", "LeafSet029"], (0.58, 0.76, 0.48), 22)
    make_pine_bough("leaf_pine_bough.png")
    make_grass_tuft("grass_lush_tuft.png", (22, 42, 14), (74, 112, 34), 195, (0.30, 0.84), (4.5, 9.5), False, 33)
    make_grass_tuft("grass_dry_tall.png", (62, 52, 22), (168, 142, 68), 205, (0.34, 0.86), (3.8, 8.2), False, 44)
    make_grass_tuft("wildflower_tuft.png", (24, 46, 16), (76, 114, 38), 165, (0.30, 0.82), (4.2, 8.8), True, 55)
    make_fern_frond("fern_frond.png")
    print("All 7 upgraded alpha-cutout foliage & lush 195-blade grass textures generated.")
