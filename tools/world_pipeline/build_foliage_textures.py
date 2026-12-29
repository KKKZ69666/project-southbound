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

    # Stamp 28 rotated/scaled leaf sub-clusters for thick, organic, non-flat foliage volume
    for i in range(28):
        src = sources[i % len(sources)]
        # Crop a rich quadrant or full leaf patch
        scale = rng.uniform(0.38, 0.62)
        nw = int(SIZE * scale)
        nh = int(SIZE * scale)
        patch = src.resize((nw, nh), Image.LANCZOS)
        # Subtle per-leaf brightness variation for natural depth
        enh = ImageEnhance.Brightness(patch)
        patch = enh.enhance(rng.uniform(0.76, 1.16))
        patch = patch.rotate(rng.uniform(0, 360), expand=True, resample=Image.BICUBIC)
        ang = rng.uniform(0, math.tau)
        rad = rng.uniform(0, SIZE * 0.27)
        cx = int(SIZE * 0.5 + math.cos(ang) * rad - patch.width * 0.5)
        cy = int(SIZE * 0.5 + math.sin(ang) * rad - patch.height * 0.5)
        canvas.alpha_composite(patch, (cx, cy))

    canvas.save(os.path.join(OUT_DIR, out_name))
    print(f"Saved {out_name}")


def make_pine_bough(out_name: str):
    """Feathery dark-emerald conifer pine bough card with central twig and dense needles."""
    rng = random.Random(77)
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)

    # Main woody branch + side sub-twigs
    draw.line([(SIZE * 0.5, SIZE * 0.96), (SIZE * 0.5, SIZE * 0.08)], fill=(68, 48, 34, 255), width=9)
    sub_twigs = []
    for y_t in range(18, 92, 9):
        y = SIZE * (y_t / 100.0)
        span = SIZE * 0.44 * math.sin((y_t / 100.0) * math.pi * 0.92)
        for side in (-1, 1):
            ex = SIZE * 0.5 + side * span
            ey = y - span * 0.28
            draw.line([(SIZE * 0.5, y), (ex, ey)], fill=(64, 46, 32, 255), width=4)
            sub_twigs.append((SIZE * 0.5, y, ex, ey))

    # Dense pine needle tufts radiating along every twig
    for x0, y0, x1, y1 in sub_twigs:
        steps = 22
        for s in range(steps):
            t = s / float(steps - 1)
            bx = x0 + (x1 - x0) * t
            by = y0 + (y1 - y0) * t
            for _ in range(4):
                ang = rng.uniform(0, math.tau)
                nlen = rng.uniform(14, 32) * (1.1 - 0.35 * t)
                nx = bx + math.cos(ang) * nlen
                ny = by + math.sin(ang) * nlen
                shade = rng.uniform(0.72, 1.18)
                col = (
                    int(min(255, 34 * shade)),
                    int(min(255, 76 * shade)),
                    int(min(255, 32 * shade)),
                    255,
                )
                draw.line([(bx, by), (nx, ny)], fill=col, width=3)

    canvas.save(os.path.join(OUT_DIR, out_name))
    print(f"Saved {out_name}")


def make_grass_tuft(out_name: str, base_col, tip_col, blade_count: int,
                    height_range, width_range, flowers: bool, seed_val: int):
    """Crisp multi-blade 3D grass tuft card (dark shaded roots -> sunlit tapered tips)."""
    rng = random.Random(seed_val)
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)

    for _ in range(blade_count):
        x0 = rng.uniform(SIZE * 0.06, SIZE * 0.94)
        y0 = SIZE - 2
        h = rng.uniform(height_range[0], height_range[1]) * SIZE
        lean = rng.uniform(-0.24, 0.24) * SIZE
        w_base = rng.uniform(width_range[0], width_range[1])
        shade = rng.uniform(0.76, 1.18)

        segs = 6
        prev_x, prev_y = x0, y0
        for s in range(1, segs + 1):
            t = s / float(segs)
            cx = x0 + lean * (t * t)
            cy = y0 - h * t
            w = max(1, int(round(w_base * (1.0 - 0.85 * t))))
            col = (
                int(min(255, (base_col[0] * (1.0 - t) + tip_col[0] * t) * shade)),
                int(min(255, (base_col[1] * (1.0 - t) + tip_col[1] * t) * shade)),
                int(min(255, (base_col[2] * (1.0 - t) + tip_col[2] * t) * shade)),
                255,
            )
            draw.line([(prev_x, prev_y), (cx, cy)], fill=col, width=w)
            prev_x, prev_y = cx, cy

        if flowers and rng.random() < 0.14:
            fcol = rng.choice([(245, 215, 78, 255), (246, 244, 232, 255), (235, 138, 62, 255)])
            r = rng.uniform(4.5, 8.5)
            draw.ellipse([(prev_x - r, prev_y - r), (prev_x + r, prev_y + r)], fill=fcol)

    canvas.save(os.path.join(OUT_DIR, out_name))
    print(f"Saved {out_name}")


def make_fern_frond(out_name: str):
    """Detailed tropical forest fern frond card matching Reference Photo 7."""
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
                draw.line([(px, py), (sx, sy)], fill=(54, 78, 30, 255), width=max(2, int(6 * (1.0 - t))))
            # Pinnae leaflets on both sides
            if i >= 3:
                span = 88.0 * scale * math.sin(t * math.pi * 0.94)
                for side in (-1, 1):
                    lx = sx + side * span
                    ly = sy - span * 0.22
                    sh = rng.uniform(0.80, 1.15)
                    col = (int(min(255, (64 + 34 * t) * sh)), int(min(255, (104 + 42 * t) * sh)), int(min(255, (32 + 12 * t) * sh)), 255)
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
    make_leaf_cluster("leaf_broadleaf.png", ["LeafSet019", "LeafSet024"], (0.82, 0.96, 0.72), 11)
    make_leaf_cluster("leaf_tropical.png", ["LeafSet010", "LeafSet029"], (0.76, 0.98, 0.68), 22)
    make_pine_bough("leaf_pine_bough.png")
    make_grass_tuft("grass_lush_tuft.png", (28, 56, 18), (82, 134, 44), 110, (0.38, 0.84), (5, 11), False, 33)
    make_grass_tuft("grass_dry_tall.png", (76, 66, 28), (176, 152, 78), 120, (0.42, 0.86), (4, 9), False, 44)
    make_grass_tuft("wildflower_tuft.png", (32, 62, 22), (86, 136, 48), 90, (0.42, 0.88), (5, 10), True, 55)
    make_fern_frond("fern_frond.png")
    print("All 7 Stage 2.2 alpha-cutout foliage & grass textures generated.")
