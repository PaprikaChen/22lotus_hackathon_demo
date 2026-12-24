"""Build the helper patches for courtyard_03's second-loop art.

courtyard_03's middle backdrop is one flattened texture, so two of the new
second-loop layers cannot be slotted between the PSD layers they sit between:

1. ribbon_clean_patch.png — the middle backdrop still has the old pale
   ribbons baked in. The new red ribbon frames sway, so on some frames the
   pale ribbons would peek out behind them. This patch repaints just the
   baked ribbon pixels with a ribbon-free plate rebuilt from the first-loop
   layers (courtyard_01_middle_noanim + smoke frame 0 + begonia branches),
   the same picture courtyard_03 was painted from. Drawn above Middle and
   below the red ribbons.
2. bridge_pond.png — original pond under the two clumps of grass, from the
   layer below the floating flowers. BridgePond limits it to those clumps.
   The former flowers_occluder.png is no longer used.
3. window_opening_mask.png — the PSD stacks rockery, servant face, wall, but
   the middle backdrop has rockery and wall flattened together. This mask is
   opaque exactly where the two rockery windows are open (no frame, no bars,
   no grass). The servant is drawn above Middle and clipped to it, so the
   rockery ends up behind the servant and the wall in front.

Usage: python -I tools/build_courtyard_03_loop2_patches.py <project_root> <第二次循环新增东西+突脸.psd> [--overwrite] [--only=<patch>]

--only builds one patch (ribbon_clean_patch, bridge_pond, window_opening_mask)
and leaves the other files and their JSON entries alone.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from psd_tools import PSDImage
from scipy import ndimage

OVERWRITE = "--overwrite" in sys.argv
ONLY = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--only=")), None)
sys.argv = [a for a in sys.argv if not a.startswith("--")]
ROOT = sys.argv[1]
PSD_PATH = sys.argv[2]

ART = os.path.join(ROOT, "assets/art")
OUT = "assets/art/sprites/courtyard_03_loop2"
CANVAS = (16366, 1080)
# Red ribbon sheet frame rect (first-loop white ribbons sit at x 9072, one px left).
RIBBON_RECT = (9072, 74, 942, 744)
# Top-level middle layer below 新增-桥前浮游花. Box in PSD canvas pixels.
POND_LAYER = 3
POND_BOX = (5040, 304, 5700, 630)
# Wall layer, and the grass layer above it that crosses the first window.
WALL_LAYER = 3
GRASS_LAYER = 5
# The two flower windows with the rockery behind them. Box in PSD canvas pixels.
WINDOW_BOX = (3280, 540, 4120, 750)
# Blur radius (px) of the colour offset field used to grade the ribbon patch.
SMOOTH_SIGMA = 12.0


def load(rel: str) -> Image.Image:
    return Image.open(os.path.join(ART, rel)).convert("RGBA")


def on_canvas(img: Image.Image, pos) -> Image.Image:
    canvas = Image.new("RGBA", CANVAS)
    canvas.paste(img, tuple(int(v) for v in pos))
    return canvas


def save(rel: str, arr: np.ndarray) -> None:
    path = os.path.join(ROOT, rel)
    if os.path.exists(path) and not OVERWRITE:
        raise SystemExit(f"{rel} exists; pass --overwrite to replace it")
    Image.fromarray(arr.astype(np.uint8), "RGBA").save(path, optimize=True)


def crop_to_alpha(arr: np.ndarray, origin):
    ys, xs = np.nonzero(arr[..., 3] > 0)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    return arr[y0:y1, x0:x1], (int(origin[0] + x0), int(origin[1] + y0))


def ribbon_patch():
    amb = json.load(open(os.path.join(ART, "sprites/ambient/courtyard_01/courtyard_01_ambient.json"),
                         encoding="utf-8"))
    anims = {a["name"]: a for a in amb["animations"]}
    statics = {s["name"]: s for s in amb["static"]}

    def frame0(name):
        a = anims[name]
        fw, fh = a["frame_size"]
        img = load(f"sprites/ambient/courtyard_01/{a['file']}").crop((0, 0, fw, fh))
        return on_canvas(img, a["canvas_pos"])

    x, y, w, h = RIBBON_RECT
    box = (x, y, x + w, y + h)
    plate = load("backgrounds/middle/courtyard_01_middle_noanim.png")
    plate.alpha_composite(frame0("smoke_behind_rock"))
    plate.alpha_composite(frame0("smoke_behind_tree"))
    s = statics["begonia_branches_rock"]
    plate.alpha_composite(on_canvas(load(f"sprites/ambient/courtyard_01/{s['file']}"), s["canvas_pos"]))
    clean = np.asarray(plate.crop(box)).astype(float)
    baked = np.asarray(frame0("tree_ribbons").crop(box))[..., 3] > 0
    mask = ndimage.binary_dilation(baked, iterations=2)
    c03 = np.asarray(load("backgrounds/middle/courtyard_03_middle.png").crop(box)).astype(float)
    # The first-loop plate is a slightly different grade than courtyard_03.
    # Measure the colour offset on the pixels both share (outside the ribbons)
    # and spread it smoothly into the ribbon area, so the patch blends in.
    known = ~mask & (c03[..., 3] > 250) & (clean[..., 3] > 250)
    weight = ndimage.gaussian_filter(known.astype(float), SMOOTH_SIGMA)
    corrected = clean.copy()
    for ch in range(3):
        diff = np.where(known, c03[..., ch] - clean[..., ch], 0.0)
        offset = ndimage.gaussian_filter(diff, SMOOTH_SIGMA) / np.maximum(weight, 1e-3)
        corrected[..., ch] = np.clip(clean[..., ch] + offset, 0, 255)
    out = corrected.copy()
    out[..., 3] = np.where(mask, clean[..., 3], 0)
    # How well the patch fits right outside its edge (seam check).
    ring = ndimage.binary_dilation(mask, iterations=3) & ~mask & (c03[..., 3] > 250) & (clean[..., 3] > 250)
    seam = np.abs(corrected[..., :3][ring] - c03[..., :3][ring]).mean()
    arr, pos = crop_to_alpha(out, (x, y))
    return arr, pos, seam


def bridge_pond():
    psd = PSDImage.open(PSD_PATH)
    layer = psd[POND_LAYER]
    if (psd.size != CANVAS or layer.name != "无用图层" or layer.is_group()
            or psd[POND_LAYER + 1].name != "新增-桥前浮游花"):
        raise SystemExit("Expected the original pond layer just below 新增-桥前浮游花")
    x0, y0, x1, y1 = POND_BOX
    box = (x0 - layer.left, y0 - layer.top, x1 - layer.left, y1 - layer.top)
    return np.asarray(layer.topil().crop(box)), (x0, y0)


def window_opening_mask():
    psd = PSDImage.open(PSD_PATH)
    if psd.size != CANVAS or psd[1].name != "前段家丁突脸" or psd[WALL_LAYER].is_group():
        raise SystemExit("Expected the wall layer above 前段家丁突脸")
    x0, y0, x1, y1 = WINDOW_BOX
    opening = np.ones((y1 - y0, x1 - x0))
    for index in (WALL_LAYER, GRASS_LAYER):
        layer = psd[index]
        box = (x0 - layer.left, y0 - layer.top, x1 - layer.left, y1 - layer.top)
        opening *= 1.0 - np.asarray(layer.topil().convert("RGBA").crop(box))[..., 3] / 255.0
    out = np.full(opening.shape + (4,), 255.0)
    out[..., 3] = np.round(opening * 255.0)
    return crop_to_alpha(out, (x0, y0))


# name -> (output file, builder returning (pixels, canvas position[, seam diff]))
PATCHES = {
    "ribbon_clean_patch": (f"{OUT}/red_ribbons/ribbon_clean_patch.png", ribbon_patch),
    "bridge_pond": (f"{OUT}/floating_flowers/bridge_pond.png", bridge_pond),
    "window_opening_mask": (f"{OUT}/jumpscare_servant/window_opening_mask.png", window_opening_mask),
}


def main():
    if ONLY is not None and ONLY not in PATCHES:
        raise SystemExit(f"Unknown patch {ONLY}; pick one of {', '.join(PATCHES)}")
    meta = os.path.join(ROOT, OUT, "derived_patches.json")
    written = {}
    if ONLY is not None and os.path.exists(meta):
        written = json.load(open(meta, encoding="utf-8"))["patches"]
    for name, (rel, build) in PATCHES.items():
        if ONLY is not None and name != ONLY:
            continue
        arr, pos, *seam = build()
        save(rel, arr)
        written[name] = {"file": rel, "canvas_pos": list(pos),
                         "size": [arr.shape[1], arr.shape[0]]}
        note = f"  seam diff {seam[0]:.1f}" if seam else ""
        print(f"{rel}  {arr.shape[1]}x{arr.shape[0]} at {pos}{note}")
    with open(meta, "w", encoding="utf-8", newline="\n") as fh:
        json.dump({"note": "由 tools/build_courtyard_03_loop2_patches.py 生成；canvas_pos 是 PSD 画布坐标。",
                   "patches": written}, fh, ensure_ascii=False, indent=2)
        fh.write("\n")


if __name__ == "__main__":
    main()
