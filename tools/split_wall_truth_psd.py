"""Split 妈妈跳墙真回忆.psd (25 full-screen frames, 2944x1296) into light layers.

Frame 1 is frame 7 of 妈妈跳墙假回忆.psd and frame 9 is its frame 1, pixel for pixel, so both are
drawn from assets/art/cg/wall_memory/ and not exported again. Frame 24 is plain black.
  glitch_NN.png  frames 2-5, 7, 10-15 at 1472x648 (each shows for a few hundredths of a second);
                 frame 6 is frame 3 again
  bleeding.png   frame 8, grey, blood at the corner of the mouth; full picture, line-art size
  wall_empty.png frame 23, the grey wall with nobody on it; full picture, line-art size
  slump_NN.png   frames 16-22: only the pixels that differ from wall_empty, cropped
  mourning.png   frame 25, the funeral hall; full picture, line-art size
Line art is stored on a 2453x1080 grid, like the false memory. Prints the rectangles (in 1472x648
game pixels) for mother_wall_truth_cutscene.gd and the texture memory of every layer.

Usage: python -I tools/split_wall_truth_psd.py <project_root> <true_psd> <false_psd> [--overwrite]
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter
from psd_tools import PSDImage

OVERWRITE = "--overwrite" in sys.argv
args = [a for a in sys.argv[1:] if a != "--overwrite"]
OUT = os.path.join(args[0], "assets/art/cg/wall_truth")
GAME, ART = (1472, 648), (2453, 1080)
THRESHOLD = 6


def load(path: str) -> dict:
    return {int(l.name): np.asarray(l.topil().convert("RGB"))
            for l in PSDImage.open(path) if l.name.isdigit()}


def main() -> None:
    frames, false = load(args[1]), load(args[2])
    assert (frames[1] == false[7]).all() and (frames[9] == false[1]).all(), "shared frames changed"
    assert (frames[3] == frames[6]).all() and frames[24].max() == 0, "repeated frames changed"
    os.makedirs(OUT, exist_ok=True)
    memory = {}

    def save(image: Image.Image, name: str) -> None:
        path = os.path.join(OUT, name + ".png")
        if os.path.exists(path) and not OVERWRITE:
            raise SystemExit(f"{path} exists; pass --overwrite to replace it")
        image.save(path, optimize=True)
        memory[name] = image.width * image.height * 4 / 2**20

    for n in (2, 3, 4, 5, 7, 10, 11, 12, 13, 14, 15):
        save(Image.fromarray(frames[n]).resize(GAME, Image.LANCZOS), f"glitch_{n:02d}")
    for n, name in ((8, "bleeding"), (23, "wall_empty"), (25, "mourning")):
        save(Image.fromarray(frames[n]).resize(ART, Image.LANCZOS), name)
    for n in range(16, 23):
        changed = np.abs(frames[n].astype(np.int16) - frames[23].astype(np.int16)).max(-1) > THRESHOLD
        # Grow a little: at the rim both pictures are equal, so the cut edge is invisible.
        mask = Image.fromarray((changed * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(7))
        mask = mask.resize(ART, Image.BILINEAR)
        box = mask.getbbox()
        rgb = Image.fromarray(frames[n]).resize(ART, Image.LANCZOS)
        rgb.putalpha(mask)
        name = f"slump_{n}"
        save(rgb.crop(box), name)
        kx, ky = GAME[0] / ART[0], GAME[1] / ART[1]
        print(f'\t"{name}": Rect2({box[0]*kx:.2f}, {box[1]*ky:.2f}, '
              f'{(box[2]-box[0])*kx:.2f}, {(box[3]-box[1])*ky:.2f}),  # {memory[name]:.1f} MB')
    print({k: round(v, 1) for k, v in memory.items()})


if __name__ == "__main__":
    main()
