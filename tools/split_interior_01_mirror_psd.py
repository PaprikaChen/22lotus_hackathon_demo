"""Export the two keyframes of the interior_01 bronze-mirror inset (铜镜画中画.psd).

The PSD holds a reference screenshot (背景), an unused gradient (无用) and the
two inset frames "1" / "2" (same bounds). Only the two frames are exported, at
their original resolution, cropped to the layer bounds. Their canvas position
is printed so the view's `source_top_y` can match the PSD.

Usage: python -I tools/split_interior_01_mirror_psd.py <project_root> <铜镜画中画.psd> [--overwrite]
"""
import os
import sys

from psd_tools import PSDImage

OVERWRITE = "--overwrite" in sys.argv
args = [a for a in sys.argv[1:] if a != "--overwrite"]
ROOT, PSD_PATH = args[0], args[1]

OUT_DIR = "assets/art/sprites/interactables/interior_01/mirror_inset"
FILES = {"1": "mirror_inset_1.png", "2": "mirror_inset_2.png"}


def main() -> None:
    psd = PSDImage.open(PSD_PATH)
    print(f"canvas {psd.size}")
    os.makedirs(os.path.join(ROOT, OUT_DIR), exist_ok=True)
    for layer in psd:
        name = FILES.get(layer.name)
        if name is None:
            continue
        dst = os.path.join(ROOT, OUT_DIR, name)
        if os.path.exists(dst) and not OVERWRITE:
            raise SystemExit(f"{dst} exists; pass --overwrite to replace it")
        layer.topil().convert("RGBA").save(dst, optimize=True)
        print(f"{layer.name} bbox={layer.bbox} -> {OUT_DIR}/{name}")


if __name__ == "__main__":
    main()
