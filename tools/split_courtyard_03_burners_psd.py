"""Export the two extra censers of courtyard_03 from 香炉.psd (canvas 1176x1057).

The PSD is a crop of the courtyard_03 painting: its (0, 0) sits at (6799, 20) of the
16366x1080 level canvas. 互动物-香炉 is the same picture as xianglu.png (the censer on the
reference photo) and 背景 / 前景 / 黑暗覆盖 are already in the level, so only 互动物-香炉2
and 互动物-香炉3 are exported, cropped to their ink bounds and not scaled.

Printed for each censer: its place on the level canvas (courtyard_03.tscn uses it times 0.6,
lantern_riddle.gd uses it as is) and a traced outline in close-up pixels for the
*_outline properties of lantern_riddle.tscn.

Usage: python -I tools/split_courtyard_03_burners_psd.py <project_root> <香炉.psd> [--overwrite]
"""
import math
import os
import sys

import numpy as np
from PIL import Image
from psd_tools import PSDImage
from scipy import ndimage

OVERWRITE = "--overwrite" in sys.argv
ROOT, PSD_PATH = [a for a in sys.argv[1:] if a != "--overwrite"]
OUT_DIR = "assets/art/sprites/interactables/courtyard_03"
FILES = {"互动物-香炉2": "xianglu_2.png", "互动物-香炉3": "xianglu_3.png"}
PSD_ORIGIN = (6799, 20)
CLOSEUP_ORIGIN = (6980, 543)  # CROP in scripts/ui/lantern_riddle.gd
STEPS = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]


def trace(mask: np.ndarray) -> list[tuple[int, int]]:
    """Clockwise boundary of the only solid piece in the mask (Moore neighbour tracing)."""
    y, x = np.argwhere(mask)[0]
    start, at, look, path = (x, y), (x, y), 6, []
    while True:
        path.append(at)
        for turn in range(8):
            way = (look + turn) % 8
            nxt = (at[0] + STEPS[way][0], at[1] + STEPS[way][1])
            if mask[nxt[1], nxt[0]]:
                at, look = nxt, (way + 6) % 8 if way % 2 == 0 else (way + 5) % 8
                break
        if at == start:
            return path


def simplify(path: list, slack: float) -> list:
    (x0, y0), (x1, y1) = path[0], path[-1]
    length = math.hypot(x1 - x0, y1 - y0)
    far, worst = 0, 0.0
    for i, (x, y) in enumerate(path[1:-1], 1):
        off = (abs((x1 - x0) * (y0 - y) - (x0 - x) * (y1 - y0)) / length
               if length else math.hypot(x - x0, y - y0))
        if off > worst:
            far, worst = i, off
    if worst <= slack:
        return [path[0], path[-1]]
    return simplify(path[:far + 1], slack)[:-1] + simplify(path[far:], slack)


def outline(art: Image.Image) -> list[tuple[int, int]]:
    solid = np.pad(np.asarray(art.getchannel("A")) > 110, 20)
    # Join the incense sticks into one silhouette, then keep the biggest piece.
    solid = ndimage.binary_closing(solid, ndimage.generate_binary_structure(2, 2), iterations=8)
    solid = ndimage.binary_fill_holes(solid)
    labels, _ = ndimage.label(solid)
    solid = labels == np.argmax(np.bincount(labels.ravel())[1:]) + 1
    path = trace(solid)
    half = len(path) // 2
    points = simplify(path[:half + 1], 2.0)[:-1] + simplify(path[half:] + path[:1], 2.0)[:-1]
    return [(int(x) - 20, int(y) - 20) for x, y in points]


def main() -> None:
    psd = PSDImage.open(PSD_PATH)
    found = 0
    for layer in psd.descendants():
        if layer.name not in FILES:
            continue
        found += 1
        full = Image.new("RGBA", psd.size)
        full.paste(layer.topil().convert("RGBA"), layer.bbox[:2])
        box = full.getchannel("A").getbbox()
        art = full.crop(box)
        dst = os.path.join(ROOT, OUT_DIR, FILES[layer.name])
        if os.path.exists(dst) and not OVERWRITE:
            raise SystemExit(f"{dst} exists; pass --overwrite to replace it")
        art.save(dst, optimize=True)
        x, y = box[0] + PSD_ORIGIN[0], box[1] + PSD_ORIGIN[1]
        dx, dy = x - CLOSEUP_ORIGIN[0], y - CLOSEUP_ORIGIN[1]
        points = ", ".join(f"{px + dx}, {py + dy}" for px, py in outline(art))
        print(f"{layer.name} -> {FILES[layer.name]} level=({x}, {y}) size={art.size}")
        print(f"  PackedVector2Array({points})")
    if found != len(FILES):
        raise SystemExit("censer layers not found")


if __name__ == "__main__":
    main()
