"""Horizontally re-center each frame of a sprite sheet on its head.

For every cell of a horizontal strip, find opaque, non-white pixels, take the
top ~60px of the figure (the head), and shift the whole cell so the head's
horizontal center sits on the cell's midline. Vertical position is untouched.
Shifts are whole pixels (no resampling). Vacated pixels are filled with the
sheet's own background pixel (top-left corner), so transparency/white is kept.

With --ref, the shifts are measured on REF.png instead of IN.png and applied
to IN.png. Use it for a variant sheet painted over the same body (e.g. the
candle walk is the original walk with redrawn arms), so both sheets get
identical per-frame shifts and stay aligned when the game swaps between them.

Usage:
    python tools/center_sprite_frames.py IN.png OUT.png [--frame-w 512] [--head-h 60]
    python tools/center_sprite_frames.py IN.png OUT.png --ref REF.png
    python tools/center_sprite_frames.py IN.png --check   # only print centers
"""
from __future__ import annotations

import argparse
import sys

import numpy as np
from PIL import Image

ALPHA_MIN = 16      # alpha above this counts as visible
WHITE_MIN = 235     # all RGB channels above this counts as white background


def figure_mask(cell: np.ndarray) -> np.ndarray:
    visible = cell[..., 3] > ALPHA_MIN
    white = (cell[..., 0] > WHITE_MIN) & (cell[..., 1] > WHITE_MIN) & (cell[..., 2] > WHITE_MIN)
    return visible & ~white


def head_center_x(cell: np.ndarray, head_h: int) -> float:
    mask = figure_mask(cell)
    ys = np.nonzero(mask.any(axis=1))[0]
    if ys.size == 0:
        raise ValueError("empty frame")
    top = ys[0]
    xs = np.nonzero(mask[top:top + head_h].any(axis=0))[0]
    return (xs[0] + xs[-1]) / 2.0


def shift_x(cell: np.ndarray, dx: int, fill: np.ndarray) -> np.ndarray:
    out = np.empty_like(cell)
    out[...] = fill
    w = cell.shape[1]
    if dx >= 0:
        out[:, dx:] = cell[:, :w - dx]
    else:
        out[:, :w + dx] = cell[:, -dx:]
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("dst", nargs="?")
    ap.add_argument("--frame-w", type=int, default=512)
    ap.add_argument("--head-h", type=int, default=60)
    ap.add_argument("--check", action="store_true", help="only report head centers")
    ap.add_argument("--ref", help="measure head centers on this sheet instead of IN")
    args = ap.parse_args()

    img = Image.open(args.src).convert("RGBA")
    sheet = np.array(img)
    ref = np.array(Image.open(args.ref).convert("RGBA")) if args.ref else sheet
    if ref.shape != sheet.shape:
        print(f"--ref size {ref.shape} differs from {sheet.shape}", file=sys.stderr)
        return 1
    fw = args.frame_w
    n = sheet.shape[1] // fw
    mid = fw / 2.0
    fill = sheet[0, 0].copy()

    out = sheet.copy()
    for i in range(n):
        cell = sheet[:, i * fw:(i + 1) * fw]
        cx = head_center_x(ref[:, i * fw:(i + 1) * fw], args.head_h)
        dx = int(round(mid - cx))
        if args.check or args.dst is None:
            print(f"frame {i + 1}: head cx = {cx:.1f}  (off {cx - mid:+.1f})")
            continue
        m = figure_mask(cell)
        cols = np.nonzero(m.any(axis=0))[0]
        if cols[0] + dx < 0 or cols[-1] + dx >= fw:
            print(f"frame {i + 1}: shift {dx:+d} would clip the figure", file=sys.stderr)
            return 1
        out[:, i * fw:(i + 1) * fw] = shift_x(cell, dx, fill)
        print(f"frame {i + 1}: head cx {cx:.1f} -> shift {dx:+d}px")

    if args.dst and not args.check:
        Image.fromarray(out, "RGBA").save(args.dst)
        print(f"wrote {args.dst}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
