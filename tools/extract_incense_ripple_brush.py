"""Cut the pencil outline brush out of the incense-memory map for the water ripples.

The wall base line in far_wall.png (canvas rows ~840-845) is one long stroke of the
same pencil brush the painter used for every outline: black ink whose grain lives
in the alpha channel. This script lifts that stroke (only the dark ink pixels, not
the pink wall above it) into a white + alpha strip that tiles along its length, so
a shader can tint it and run it around a ripple ring.

The source PNG is only read. Output:
    assets/art/sprites/ambient/incense_memory/ripple_brush.png  (2208 x 16)

Usage: python -I tools/extract_incense_ripple_brush.py [--overwrite]
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets/art/backgrounds/incense_memory/far_wall.png")
DST = os.path.join(ROOT, "assets/art/sprites/ambient/incense_memory/ripple_brush.png")

ROWS = (835, 851)        # 16 rows centred on the stroke (ink at 840-845)
COLS = (256, 2560)       # steady middle stretch of the line
INK_LUMA = 90.0          # darker than this = pencil ink; the wall paint is ~204
BLEND = 96               # px cross-faded at the ends so the strip tiles


def main() -> None:
    if os.path.exists(DST) and "--overwrite" not in sys.argv:
        raise SystemExit(f"refusing to overwrite {DST} (pass --overwrite)")
    rgba = np.asarray(Image.open(SRC).convert("RGBA")).astype(np.float64)
    band = rgba[ROWS[0]:ROWS[1], COLS[0]:COLS[1]]
    luma = band[..., :3] @ np.array([0.3, 0.59, 0.11])
    alpha = np.where(luma < INK_LUMA, band[..., 3], 0.0)

    # Make the strip tile: blend its last BLEND columns into the first ones.
    w = alpha.shape[1]
    ramp = np.linspace(0.0, 1.0, BLEND)[None, :]
    head = alpha[:, :BLEND].copy()
    tail = alpha[:, w - BLEND:]
    alpha[:, :BLEND] = head * ramp + tail * (1.0 - ramp)
    alpha = alpha[:, :w - BLEND]

    out = np.zeros(alpha.shape + (4,), dtype=np.uint8)
    out[..., :3] = 255
    out[..., 3] = np.clip(alpha, 0, 255).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(DST)
    print("wrote", os.path.relpath(DST, ROOT), out.shape[1], "x", out.shape[0])


if __name__ == "__main__":
    main()
