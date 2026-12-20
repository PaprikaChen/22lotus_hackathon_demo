"""Give the incense-memory mid cloud (中景-云雾（可运动）) a whole, closed shape.

The PSD canvas cut the cloud's big head off on the left, so it could only sway
in place. To let it travel across the screen and loop, the missing left part is
rebuilt as a real cloud: the rest of the head, a smaller shoulder and a rounded
tail tip on a flat base, built as a smooth union of round puffs. The edge is
rendered like the painter's airbrush: a ~50 px soft ramp broken up by 2-4 px
clumpy grain, white with alpha. Where the new part meets the original, pixels
switch from new to original with a dithered (per-pixel random) crossfade, so the
grain keeps its texture across the seam.

The original PNG is untouched. Writes mid_cloud_whole.png next to it plus
mid_cloud_whole_layout.json (where the original sits inside the new image, so
the level can start the cloud exactly where the painter put it).

Usage: python -I tools/complete_incense_mid_cloud.py <project_root> [--overwrite] [--preview <png>]
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

args = sys.argv[1:]
OVERWRITE = "--overwrite" in args
PREVIEW = None
if "--preview" in args:
    PREVIEW = args[args.index("--preview") + 1]
ROOT = args[0]
SRC = "assets/art/sprites/ambient/incense_memory/mid_cloud.png"
OUT = "assets/art/sprites/ambient/incense_memory/mid_cloud_whole.png"
OUT_LAYOUT = "assets/art/sprites/ambient/incense_memory/mid_cloud_whole_layout.json"
SRC_CANVAS_POS = (0, 484)   # where mid_cloud.png sits on the PSD canvas (map layout)

LEFT_EXT = 460     # new columns added on the left
PAD = 48           # transparent margin all round (billow shader samples past the edge)
EDGE = 50.0        # width of the airbrush ramp (px)
GRAIN = 0.85       # grain strength inside the ramp
SEAM = 70          # crossfade width into the original (px)
SMOOTH_K = 40.0    # smooth-union radius between puffs (small keeps notches between them)
SEED = 22

# Puffs in ORIGINAL image coordinates (x < 0 is the rebuilt part).
CIRCLES = [
    (70.0, 205.0, 185.0),     # the big head (its visible half fixes centre / radius)
    (-175.0, 318.0, 108.0),   # medium puff, a notch below the head
    (-305.0, 398.0, 72.0),    # small puff
    (-385.0, 452.0, 40.0),    # rounded tip on the base
]
# x0, y0, x1, y1: the flat underside. A tall box fills the body under the head and medium
# puff; a low one under the small puffs, so the left end steps down instead of ending square.
BASE_BOXES = [
    (-235.0, 300.0, 160.0, 489.0),
    (-395.0, 425.0, -200.0, 489.0),
]
WOBBLE = 11.0      # low-frequency outline wobble (px), so puffs are lumpy rather than round
WOBBLE_CELL = 70   # wobble feature size (px)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b * (1.0 - h) + a * h - k * h * (1.0 - h)


def box_sdf(x, y, x0, y0, x1, y1):
    cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
    hx, hy = (x1 - x0) * 0.5, (y1 - y0) * 0.5
    dx = np.abs(x - cx) - hx
    dy = np.abs(y - cy) - hy
    outside = np.hypot(np.maximum(dx, 0.0), np.maximum(dy, 0.0))
    inside = np.minimum(np.maximum(dx, dy), 0.0)
    return outside + inside


def value_noise(shape, cell, rng):
    """Smooth -1..1 noise with features about `cell` px across."""
    gh, gw = shape[0] // cell + 3, shape[1] // cell + 3
    grid = Image.fromarray((rng.random((gh, gw)) * 255).astype(np.uint8), "L")
    big = grid.resize((gw * cell, gh * cell), Image.BICUBIC)
    a = np.asarray(big).astype(np.float32)[: shape[0], : shape[1]] / 255.0
    return a * 2.0 - 1.0


def clumpy_grain(shape, rng):
    """0..1 noise with 2-4 px clumps, roughly uniform distribution."""
    g = rng.random(shape).astype(np.float32)
    img = Image.fromarray((g * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(1.1))
    g = np.asarray(img).astype(np.float32)
    # rank-normalise back to a flat 0..1 distribution so the ramp sets the density
    order = g.ravel().argsort(kind="stable")
    ranks = np.empty_like(order)
    ranks[order] = np.arange(order.size)
    return (ranks.reshape(shape) / float(order.size - 1)).astype(np.float32)


def main():
    src = np.asarray(Image.open(os.path.join(ROOT, SRC)).convert("RGBA")).astype(np.float32) / 255.0
    sh, sw = src.shape[:2]
    H, W = sh + 2 * PAD, sw + LEFT_EXT + 2 * PAD
    ox, oy = LEFT_EXT + PAD, PAD   # original's top-left inside the new image
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    x = xx - ox   # original coordinates
    y = yy - oy

    d = None
    for cx, cy, r in CIRCLES:
        di = np.hypot(x - cx, y - cy) - r
        d = di if d is None else smin(d, di, SMOOTH_K)
    for box in BASE_BOXES:
        d = smin(d, box_sdf(x, y, *box), SMOOTH_K)

    rng = np.random.default_rng(SEED)
    d = d + value_noise((H, W), WOBBLE_CELL, rng) * WOBBLE
    grain = clumpy_grain((H, W), rng)
    ramp = np.clip(0.5 - d / EDGE, 0.0, 1.0)
    # grain only inside the ramp: solid interior, clean outside
    amp = GRAIN * np.clip(2.5 * np.minimum(ramp, 1.0 - ramp), 0.0, 1.0)
    synth = np.clip(ramp + (grain - 0.5) * amp, 0.0, 1.0)
    synth[ramp <= 0.0] = 0.0

    orig = np.zeros((H, W), np.float32)
    orig[oy:oy + sh, ox:ox + sw] = src[:, :, 3]
    # dithered switch: new → original across SEAM px right of the cut
    t = np.clip(x / SEAM, 0.0, 1.0)
    t = t * t * (3.0 - 2.0 * t)
    pick_orig = rng.random((H, W)) < t
    alpha = np.where(x < 0.0, synth, np.where(pick_orig, orig, synth))
    # beyond the seam the original rules alone (its own right part / tail)
    alpha = np.where(x >= SEAM, orig, alpha)

    out = np.zeros((H, W, 4), np.uint8)
    out[:, :, :3] = 255
    out[:, :, 3] = np.round(alpha * 255.0).astype(np.uint8)
    out_path = os.path.join(ROOT, OUT)
    if os.path.exists(out_path) and not OVERWRITE:
        sys.exit("%s exists; pass --overwrite" % OUT)
    Image.fromarray(out, "RGBA").save(out_path)
    layout = {
        "source": "res://" + SRC,
        "file": "res://" + OUT,
        "note": "中景云补成一整朵：左边被画布切掉的云头按原图边缘质感补全（圆形云团平滑合并 + 喷枪颗粒边），"
                "接缝处逐像素随机过渡。原图未改动。",
        "source_offset_px": [ox, oy],
        "size": [W, H],
        "source_canvas_pos": list(SRC_CANVAS_POS),
        "canvas_pos": [SRC_CANVAS_POS[0] - ox, SRC_CANVAS_POS[1] - oy],
    }
    with open(os.path.join(ROOT, OUT_LAYOUT), "w", encoding="utf-8") as f:
        json.dump(layout, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("wrote", OUT, (W, H), "source offset", (ox, oy))
    if PREVIEW:
        im = Image.fromarray(out, "RGBA")
        bg = Image.new("RGBA", im.size, (70, 90, 110, 255))
        bg.alpha_composite(im)
        bg.save(PREVIEW)


if __name__ == "__main__":
    main()
