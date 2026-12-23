"""Export the interior_01 examine art from 物品探索.psd (canvas 1472x648).

- "药草" and the note under the stone replace medicine.png / stone2.png and stay
  full-canvas, because MedicineOverlay / StoneOverlay centre the whole canvas.
- 四方石 and the three bowl views are the same art as stone1 / bowl1-3.png and are
  not exported again.
- The portrait and the click icons are cropped to their layer bounds and go to
  inspect_inset/. The printed positions are used in the *_inspect_view.tscn scenes.
- 院子香炉纸条 belongs to courtyard_01 and is skipped.

Usage: python -I tools/split_interior_01_inspect_psd.py <project_root> <物品探索.psd> [--overwrite]
"""
import os
import sys

from PIL import Image
from psd_tools import PSDImage

OVERWRITE = "--overwrite" in sys.argv
args = [a for a in sys.argv[1:] if a != "--overwrite"]
ROOT, PSD_PATH = args[0], args[1]

OUT_DIR = "assets/art/sprites/interactables/interior_01"
FULL_CANVAS = {"字条探索": "stone2.png", "图层 44": "medicine.png"}
CROPPED = {
    "画卷合上": "inspect_inset/portrait_closed.png",
    "画卷展开": "inspect_inset/portrait_open.png",
    "簪子探索": "inspect_inset/portrait_hairpin.png",
    "衣服探索": "inspect_inset/portrait_clothes.png",
    "落款探索": "inspect_inset/portrait_inscription.png",
    "ui图标": "inspect_inset/icon_hand.png",
    "ui图标3": "inspect_inset/icon_eye.png",
}


def main() -> None:
    psd = PSDImage.open(PSD_PATH)
    os.makedirs(os.path.join(ROOT, OUT_DIR, "inspect_inset"), exist_ok=True)
    for layer in psd.descendants():
        name = FULL_CANVAS.get(layer.name) or CROPPED.get(layer.name)
        if name is None or layer.is_group():
            continue
        dst = os.path.join(ROOT, OUT_DIR, name)
        if os.path.exists(dst) and not OVERWRITE:
            raise SystemExit(f"{dst} exists; pass --overwrite to replace it")
        full = Image.new("RGBA", psd.size)
        full.paste(layer.topil().convert("RGBA"), layer.bbox[:2])
        box = full.getbbox()
        (full if layer.name in FULL_CANVAS else full.crop(box)).save(dst, optimize=True)
        print(f"{layer.name} box={box} -> {name}")


if __name__ == "__main__":
    main()
