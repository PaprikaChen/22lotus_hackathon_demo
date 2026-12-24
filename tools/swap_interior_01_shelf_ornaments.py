"""Swap the two ornaments on top of the interior_01 curio shelf.

shelf.png has the oval mirror stand (on the middle section) and the small
table screen (on the low left section) painted into the same layer as the
shelf itself. This script cuts both out, erases them, and paints each one
back on the other section's top. The source PNG is left untouched; the
result goes to shelf_ornaments_swapped.png next to it.

Each ornament is composited *behind* the shelf, so the board tops hide the
feet and the front posts hide whatever overhangs them.

Usage:  python tools/swap_interior_01_shelf_ornaments.py
"""

from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets/art/sprites/interactables/interior_01/shelf.png"
DST = ROOT / "assets/art/sprites/interactables/interior_01/shelf_ornaments_swapped.png"

EIGHT = np.ones((3, 3), dtype=bool)

# Source-pixel geometry, measured from shelf.png (9741x1080).
MID_TOP = 384    # first row of the middle section's top board
LEFT_TOP = 535   # first row of the low left section's top board (535-537, sloped)

# Mirror: everything above the middle board between the left section and the
# tall right column, minus the middle section's front post.
MIRROR_BOX = (8010, 100, 8217, MID_TOP)          # x0, y0, x1, y1 (exclusive)
MIDDLE_POST = (8030, 360, 8052, MID_TOP)          # stile that pokes above the board
# Screen: everything above the left board between its two posts.
SCREEN_BOX = (7845, 300, 8024, LEFT_TOP)

# Gap between the screen's feet whose board edge is clean, used to patch the
# board top where the feet used to stand.
BOARD_PATCH_ROWS = (LEFT_TOP - 4, LEFT_TOP + 3)
CLEAN_BOARD_X = 7900

# New placements (x of the left edge, row of the original bottom line).
MIRROR_NEW_RIGHT = 8024   # right arm stays clear of the middle section's stile
SCREEN_NEW_CENTER = 8134  # centre of the middle section's top
FOOT_EXTEND = 3           # rows repeated under each ornament, hidden by the board


def component_mask(alpha: np.ndarray, box, drop) -> np.ndarray:
    """Full-size mask of the alpha>0 components inside box, minus those drop() rejects."""
    x0, y0, x1, y1 = box
    sub = alpha[y0:y1, x0:x1] > 0
    lab, _ = ndimage.label(sub, structure=EIGHT)
    keep = np.zeros_like(sub)
    for i, sl in enumerate(ndimage.find_objects(lab), 1):
        bx0, bx1 = x0 + sl[1].start, x0 + sl[1].stop
        by0, by1 = y0 + sl[0].start, y0 + sl[0].stop
        if drop(bx0, by0, bx1, by1):
            continue
        keep |= lab == i
    mask = np.zeros(alpha.shape, dtype=bool)
    mask[y0:y1, x0:x1] = keep
    return mask


def drop_mirror_noise(bx0, by0, bx1, by1) -> bool:
    # Specks living only on the last row are the board's anti-aliased edge.
    if by0 == MID_TOP - 1:
        return True
    px0, py0, px1, py1 = MIDDLE_POST
    return bx0 >= px0 and bx1 <= px1 and by0 >= py0


def cut(rgba: np.ndarray, mask: np.ndarray):
    ys, xs = np.nonzero(mask)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    patch = rgba[y0:y1, x0:x1].copy()
    patch[~mask[y0:y1, x0:x1]] = 0
    # Repeat the bottom row so the feet run into the board after the move.
    patch = np.concatenate([patch, np.repeat(patch[-1:], FOOT_EXTEND, axis=0)])
    return patch, (x0, y0, x1, y1)


def paste_behind(canvas: Image.Image, patch: np.ndarray, left: int, bottom: int) -> Image.Image:
    """Composite patch under canvas; `bottom` is where the patch's original last row lands."""
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    h = patch.shape[0] - FOOT_EXTEND
    layer.paste(Image.fromarray(patch, "RGBA"), (left, bottom - h + 1))
    return Image.alpha_composite(layer, canvas)


def take_apart(rgba: np.ndarray):
    """Split the shelf into (bare shelf, mirror patch, screen patch).

    Also used by split_interior_01_room_psd.py, which keeps the three as
    separate sprites. Patches carry FOOT_EXTEND extra rows at the bottom.
    """
    alpha = rgba[:, :, 3]

    mirror_mask = component_mask(alpha, MIRROR_BOX, drop_mirror_noise)
    screen_mask = component_mask(alpha, SCREEN_BOX, lambda *_: False)

    mirror, mbox = cut(rgba, mirror_mask)
    screen, sbox = cut(rgba, screen_mask)
    print(f"mirror cut x{mbox[0]}-{mbox[2] - 1} y{mbox[1]}-{mbox[3] - 1}")
    print(f"screen cut x{sbox[0]}-{sbox[2] - 1} y{sbox[1]}-{sbox[3] - 1}")

    erased = rgba.copy()
    erased[mirror_mask | screen_mask] = 0

    # The screen's feet blend into the left board for a couple of rows below
    # the cut; replace those columns' board edge with a clean stretch of it.
    r0, r1 = BOARD_PATCH_ROWS
    foot_cols = np.nonzero(screen_mask[LEFT_TOP - 1])[0]
    for i, x in enumerate(foot_cols):
        src_x = CLEAN_BOARD_X + (i % 60)
        erased[r0:r1, x] = rgba[r0:r1, src_x]
    return erased, mirror, screen


def main() -> None:
    rgba = np.array(Image.open(SRC).convert("RGBA"))
    erased, mirror, screen = take_apart(rgba)

    out = Image.fromarray(erased, "RGBA")
    mirror_w = mirror.shape[1]
    screen_w = screen.shape[1]
    out = paste_behind(out, mirror, MIRROR_NEW_RIGHT - mirror_w + 1, LEFT_TOP - 1)
    out = paste_behind(out, screen, SCREEN_NEW_CENTER - screen_w // 2, MID_TOP - 1)

    out.save(DST, optimize=True)
    print(f"wrote {DST.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
