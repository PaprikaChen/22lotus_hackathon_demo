"""Export the sealed medicine packet from 药包探索.psd (canvas 1846x1080).

- 药包 / 被隐藏药签 / 表层药签 / 绳子 are cropped to their ink bounds at the original
  resolution. The two slips share one crop so they stay registered.
- slip_top_back.png is derived, not painted: the back of the 安神花 slip for the peel
  shader. Same silhouette and outline, the writing filled in with the paper around
  it, leaving a faint trace of the strokes showing through.
- 背景 / 图层 9 (the desk, same art as medicine_desk.png) and 图层 19 (a black sheet
  at 72%) are not exported: the desk view stays open behind sealed_packet_view.tscn
  and its Backdrop does the darkening.

The printed boxes are PSD canvas pixels; the view places them at 0.6 plus the desk
view's Base offset (182.2, 0).

Usage: python -I tools/split_sealed_packet_psd.py <project_root> <药包探索.psd> [--overwrite]
"""
import os
import sys

import numpy as np
from PIL import Image
from psd_tools import PSDImage
from scipy import ndimage

OVERWRITE = "--overwrite" in sys.argv
args = [a for a in sys.argv[1:] if a != "--overwrite"]
ROOT, PSD_PATH = args[0], args[1]

OUT_DIR = "assets/art/sprites/interactables/interior_01/sealed_packet"
FILES = {
    "药包": "packet.png",
    "被隐藏药签": "slip_hidden.png",
    "表层药签": "slip_top.png",
    "绳子": "rope.png",
}
SLIPS = ("被隐藏药签", "表层药签")
MARGIN = 4
INK_LUMA = 95  # writing and creases are darker than this, the paper is not
OUTLINE_PX = 9  # the slip's own outline sits this close to the silhouette
STROKE_TRACE = 0.13
BACK_TONE = np.array([0.90, 0.88, 0.86])


def paper_back(front: Image.Image) -> Image.Image:
    art = np.asarray(front).astype(np.float64)
    rgb, alpha = art[..., :3], art[..., 3]
    solid = alpha > 200
    inner = ndimage.distance_transform_edt(solid) > OUTLINE_PX
    ink = inner & (rgb.mean(axis=2) < INK_LUMA)
    hole = ndimage.binary_dilation(ink, iterations=3) & inner
    known = (inner & ~hole).astype(np.float64)
    weight = ndimage.gaussian_filter(known, 9) + 1e-6
    fill = np.stack(
        [ndimage.gaussian_filter(rgb[..., c] * known, 9) / weight for c in range(3)], axis=2)
    soft = ndimage.gaussian_filter(hole.astype(np.float64), 1.2)[..., None]
    paper = rgb * (1 - soft) + fill * soft
    trace = ndimage.gaussian_filter(ink.astype(np.float64), 1.5)[..., None] * STROKE_TRACE
    paper = paper * (1 - trace) * BACK_TONE
    out = np.dstack([paper, alpha]).clip(0, 255).round().astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def main() -> None:
    psd = PSDImage.open(PSD_PATH)
    layers = {}
    for layer in psd.descendants():
        if layer.name in FILES:
            full = Image.new("RGBA", psd.size)
            full.paste(layer.topil().convert("RGBA"), layer.bbox[:2])
            layers[layer.name] = full
    missing = set(FILES) - set(layers)
    if missing:
        raise SystemExit(f"layers not found: {missing}")

    boxes = {name: art.getchannel("A").getbbox() for name, art in layers.items()}
    shared = [boxes[name] for name in SLIPS]
    for name in SLIPS:
        boxes[name] = (min(b[0] for b in shared), min(b[1] for b in shared),
                       max(b[2] for b in shared), max(b[3] for b in shared))

    images = {}
    for name, art in layers.items():
        x0, y0, x1, y1 = boxes[name]
        box = (x0 - MARGIN, y0 - MARGIN, x1 + MARGIN, y1 + MARGIN)
        images[FILES[name]] = art.crop(box)
        print(f"{name} box={box} size={images[FILES[name]].size} -> {FILES[name]}")
    images["slip_top_back.png"] = paper_back(images["slip_top.png"])

    os.makedirs(os.path.join(ROOT, OUT_DIR), exist_ok=True)
    for file, art in images.items():
        dst = os.path.join(ROOT, OUT_DIR, file)
        if os.path.exists(dst) and not OVERWRITE:
            raise SystemExit(f"{dst} exists; pass --overwrite to replace it")
        art.save(dst, optimize=True)


if __name__ == "__main__":
    main()
