"""Build the signed distance field behind the boss (家丁) dialogue frame.

The boss variant of the dialogue box is drawn by
assets/shaders/boss_dialogue_frame.gdshader: it starts from the outline of the
regular frame (assets/art/sprites/ui/对话框.png) and lets lumps swell out of it,
so it needs distances on both sides of that outline, plus room around it.

Output: assets/art/sprites/ui/dialogue_frame_sdf.png, grayscale, a quarter of the
frame's resolution with PAD texels of margin on every side. Value 0.5 is the
outline, brighter is inside; one level of the 0..1 range spans 2 * RANGE texels.
PAD and RANGE must match BOSS_FRAME_PAD / sdf_range in scenes/ui/dialogue_box.gd
and the shader.  Needs Pillow, NumPy and SciPy.
"""

from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/art/sprites/ui/对话框.png"
OUT = ROOT / "assets/art/sprites/ui/dialogue_frame_sdf.png"
SCALE = 4
PAD = 48
RANGE = 48.0
# The frame is soft white at most ~59 % opaque; its visible edge is half of that.
EDGE_ALPHA = 75


def main() -> None:
    alpha = np.asarray(Image.open(SOURCE).convert("RGBA"))[..., 3]
    inside = np.pad(alpha >= EDGE_ALPHA, PAD * SCALE)
    inside = ndimage.binary_fill_holes(inside)
    signed = ndimage.distance_transform_edt(~inside) - ndimage.distance_transform_edt(inside)
    h, w = signed.shape
    h, w = h - h % SCALE, w - w % SCALE
    texels = signed[:h, :w].reshape(h // SCALE, SCALE, w // SCALE, SCALE).mean((1, 3)) / SCALE
    value = np.clip(0.5 - texels / (2.0 * RANGE), 0.0, 1.0)
    Image.fromarray(np.round(value * 255).astype(np.uint8), "L").save(OUT)
    print("%s: %d x %d, frame %d x %d, pad %d" % (
        OUT.name, value.shape[1], value.shape[0], alpha.shape[1], alpha.shape[0], PAD))


if __name__ == "__main__":
    main()
