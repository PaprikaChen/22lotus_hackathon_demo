"""Split 妈妈跳墙假回忆.psd (17 full-screen frames, 2944x1296) into light layers.

All frames share one sunset backdrop (frame 12 is that backdrop with nothing on it):
  backdrop.png   frame 12 at 1472x648 (soft picture, no line art)
  figure_NN.png  frames 1-6, 8-11: only the pixels that differ from the backdrop, cropped
  smile.png      frame 7 = frame 6 + the mouth
  tree_wall.png  what frames 13-17 share; leaf_NN.png = the falling leaf of each frame
Line art is stored on a 2453x1080 grid (1080 high, like the level art). Prints the FRAMES
rectangles (in 1472x648 game pixels) for mother_wall_memory_cutscene.gd and the texture memory of every layer.

Usage: python -I tools/split_wall_memory_psd.py <project_root> <psd> [--overwrite]
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter
from psd_tools import PSDImage

OVERWRITE = "--overwrite" in sys.argv
args = [a for a in sys.argv[1:] if a != "--overwrite"]
OUT = os.path.join(args[0], "assets/art/cg/wall_memory")
GAME, ART = (1472, 648), (2453, 1080)
THRESHOLD = 6
LEAF_LEFT = 900  # the leaf always falls right of this PSD x


def diff_mask(a: np.ndarray, b: np.ndarray) -> Image.Image:
    changed = np.abs(a.astype(np.int16) - b.astype(np.int16)).max(-1) > THRESHOLD
    # Grow a little: at the rim both pictures are equal, so the cut edge is invisible.
    return Image.fromarray((changed * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(7))


def main() -> None:
    psd = PSDImage.open(args[1])
    frames = {int(l.name): np.asarray(l.topil().convert("RGB")) for l in psd if l.name.isdigit()}
    os.makedirs(OUT, exist_ok=True)
    memory = {}

    def save(image: Image.Image, name: str) -> None:
        path = os.path.join(OUT, name + ".png")
        if os.path.exists(path) and not OVERWRITE:
            raise SystemExit(f"{path} exists; pass --overwrite to replace it")
        image.save(path, optimize=True)
        memory[name] = image.width * image.height * 4 / 2**20

    def cut(frame: np.ndarray, below: np.ndarray, name: str) -> None:
        rgb = Image.fromarray(frame).resize(ART, Image.LANCZOS)
        mask = diff_mask(frame, below).resize(ART, Image.BILINEAR)
        box = mask.getbbox()
        rgb.putalpha(mask)
        save(rgb.crop(box), name)
        kx, ky = GAME[0] / ART[0], GAME[1] / ART[1]
        print(f'\t"{name}": Rect2({box[0]*kx:.2f}, {box[1]*ky:.2f}, '
              f'{(box[2]-box[0])*kx:.2f}, {(box[3]-box[1])*ky:.2f}),  # {memory[name]:.1f} MB')

    backdrop = frames[12]
    save(Image.fromarray(backdrop).resize(GAME, Image.LANCZOS), "backdrop")
    for n in (1, 2, 3, 4, 5, 6, 8, 9, 10, 11):
        cut(frames[n], backdrop, f"figure_{n:02d}")
    cut(frames[7], frames[6], "smile")
    tree = np.median(np.stack([frames[n] for n in range(13, 18)]), axis=0).astype(np.uint8)
    cut(tree, backdrop, "tree_wall")
    for n in range(13, 18):
        # The trunk has a few stray strokes that differ per frame; keep only the leaf.
        frames[n] = np.concatenate([tree[:, :LEAF_LEFT], frames[n][:, LEAF_LEFT:]], axis=1)
        cut(frames[n], tree, f"leaf_{n}")
    print(f"backdrop {memory['backdrop']:.1f} MB, all layers {sum(memory.values()):.1f} MB, "
          f"17 full frames {17 * psd.width * psd.height * 4 / 2**20:.1f} MB")


if __name__ == "__main__":
    main()
