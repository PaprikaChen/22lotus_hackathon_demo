"""Bake the jiading's silhouette portrait for the c01 window-listening dialogue.

Input: the c03 jumpscare picture of the jiading (servant_face.png, 171 x 316).
It is only read, never changed.

Output: assets/art/sprites/jiading/jiading_silhouette_portrait.png, on the same
729 x 702 canvas as the visible part of the other dialogue portraits, so the
DialogueBox can show it without any layout change.

What it does, in order:
  1. enlarges the outline (the source is small, so the edge is rebuilt from a
     smoothed alpha and roughened with crayon grain instead of being scaled up);
  2. drops the face: only the pencil strokes of the clothes and the hat remain;
  3. grades it like the c01 hills: indigo on top, plum at the foot, with
     crayon flecks where the two meet;
  4. adds the pale mist rim the dialogue frame has, so the figure still reads in
     front of the black letterbox bar.

Usage: python -I tools/build_jiading_silhouette.py
Needs Pillow, NumPy and SciPy.
"""

from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/art/sprites/courtyard_03_loop2/jumpscare_servant/servant_face.png"
OUT = ROOT / "assets/art/sprites/jiading/jiading_silhouette_portrait.png"

CANVAS = (729, 702)
SCALE = 1.9
TOP = 78                       # canvas y of the hat knob
HEM = 288                      # source row above the ragged hem; repeated down to the canvas edge
SEED = 22

# Colours, sRGB 0-255. The box dims the world behind it by 55 %, so these are
# matched to the dimmed scene, not to the raw background art.
INDIGO = (23, 25, 40)
PLUM = (33, 25, 37)
FOOT = (58, 47, 62)
OUTLINE = (7, 6, 12)
FLECK_BLUE = (46, 55, 82)
FLECK_PINK = (82, 58, 76)
MIST = (176, 180, 194)

STROKE_CONTRAST = 0.42         # how much of the original pencil strokes shows
FACE = (0.50, 0.33, 0.27, 0.130)  # centre x, y, radii as fractions of the source


def smoothstep(low: float, high: float, value: np.ndarray) -> np.ndarray:
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def noise(rng: np.random.Generator, shape: tuple, sigma) -> np.ndarray:
    """Gaussian-filtered white noise, normalised to mean 0 and deviation 1."""
    field = ndimage.gaussian_filter(rng.standard_normal(shape), sigma, mode="wrap")
    return (field - field.mean()) / field.std()


def place(channel: np.ndarray) -> np.ndarray:
    """Source-resolution channel -> canvas, centred, hat knob at TOP, hem extended."""
    width, height = CANVAS
    left = (width - channel.shape[1] * SCALE) * 0.5
    ys, xs = np.mgrid[0:height, 0:width].astype(float)
    coords = [np.minimum((ys + 0.5 - TOP) / SCALE - 0.5, HEM), (xs + 0.5 - left) / SCALE - 0.5]
    return ndimage.map_coordinates(channel, coords, order=3, mode="constant", cval=0.0)


def main() -> None:
    rng = np.random.default_rng(SEED)
    source = np.asarray(Image.open(SOURCE).convert("RGBA")).astype(float) / 255.0
    alpha = source[..., 3]
    luma = source[..., :3] @ np.array([0.299, 0.587, 0.114])
    shape = (CANVAS[1], CANVAS[0])
    grain = noise(rng, shape, 0.9)
    tooth = noise(rng, shape, (3.2, 0.8))
    cloud = noise(rng, shape, 26.0)

    # 1. Outline: distance to the smoothed contour, roughened like a crayon edge.
    body = ndimage.gaussian_filter(place(alpha), 1.3)
    inside = body > 0.5
    distance = (ndimage.distance_transform_edt(inside)
                - ndimage.distance_transform_edt(~inside))
    rough = distance + 0.6 * tooth + 0.4 * grain
    cover = smoothstep(-1.0, 1.0, rough)

    # 2. Pencil strokes without the face.
    h, w = luma.shape
    ys, xs = np.mgrid[0:h, 0:w]
    face_r = np.hypot((xs / w - FACE[0]) / FACE[2], (ys / h - FACE[1]) / FACE[3])
    keep = smoothstep(0.86, 1.12, face_r)
    solid = np.maximum(ndimage.gaussian_filter(alpha, 14.0), 1e-3)
    flat = ndimage.gaussian_filter(luma * alpha, 14.0) / solid
    # Fade the strokes out before the repeated hem rows, or the seam shows.
    keep = keep * (1.0 - smoothstep(HEM - 62.0, HEM - 8.0, ys.astype(float)))
    strokes = place((luma - flat) * keep * alpha)
    strokes = np.clip(strokes / 0.12, -1.0, 1.0)

    # 3. Hill-like grade: indigo -> plum -> misty foot.
    down = np.linspace(0.0, 1.0, shape[0])[:, None] + 0.035 * cloud
    to_plum = smoothstep(0.34, 0.74, down + 0.05 * grain)[..., None]
    to_foot = smoothstep(0.70, 1.04, down + 0.02 * grain)[..., None]
    colour = np.array(INDIGO) * (1.0 - to_plum) + np.array(PLUM) * to_plum
    colour = colour * (1.0 - to_foot) + np.array(FOOT) * to_foot
    colour = colour * (1.0 + STROKE_CONTRAST * strokes + 0.10 * tooth)[..., None]

    band = np.exp(-((down - 0.50) / 0.20) ** 2)
    clump = noise(rng, shape, 9.0)
    blue = smoothstep(0.7, 1.6, noise(rng, shape, (2.0, 1.1)) + 0.35 * clump - 0.2) * band
    pink = smoothstep(0.8, 1.7, noise(rng, shape, (2.0, 1.1)) - 0.35 * clump - 0.2) * band
    for amount, tint in ((blue * 0.6, FLECK_BLUE), (pink * 0.5, FLECK_PINK)):
        amount = (amount * smoothstep(4.0, 14.0, distance))[..., None]
        colour = colour * (1.0 - amount) + np.array(tint) * amount

    line = (1.0 - smoothstep(2.2, 5.5, distance + 1.1 * tooth))[..., None] * 0.9
    colour = colour * (1.0 - line) + np.array(OUTLINE) * line

    # 4. Mist rim behind the figure: a tight glow plus a wide, uneven haze.
    away = np.maximum(-distance, 0.0)
    mist = 0.26 * np.exp(-away / 6.0) + 0.17 * np.exp(-((away / 34.0) ** 2))
    mist = np.clip(mist * (1.0 + 0.38 * cloud + 0.10 * tooth), 0.0, 1.0)
    edge = np.minimum.reduce([
        np.broadcast_to(np.arange(shape[1])[None, :], shape),
        np.broadcast_to(np.arange(shape[1])[::-1][None, :], shape),
        np.broadcast_to(np.arange(shape[0])[:, None], shape),
    ])
    mist = mist * smoothstep(0.0, 36.0, edge.astype(float))

    total = cover + mist * (1.0 - cover)
    weight = (cover / np.maximum(total, 1e-6))[..., None]
    rgb = colour * weight + np.array(MIST) * (1.0 - weight)
    result = np.dstack([np.clip(rgb, 0, 255), np.clip(total, 0, 1) * 255.0])

    OUT.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.rint(result).astype(np.uint8), "RGBA").save(OUT, optimize=True)
    print(f"{OUT.relative_to(ROOT)}  {CANVAS[0]}x{CANVAS[1]}")


if __name__ == "__main__":
    main()
