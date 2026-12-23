"""Bake the mother's wall shadow being seized in the hallway plaque kill.

Input: the painter's PSD (妈妈影子.psd) with four keyframe layers named "1".."4"
(black silhouette, transparent ground) and a "boss手" guide layer that marks the
jiading's hand on key 4. The guide is only measured, never baked.

The four keys are one struggle cycle that the game loops (1 -> 2 -> 3 -> 4 -> 1),
so the 4 -> 1 gap is baked too.

Output: assets/art/backgrounds/hallway_chase/shadow/grab_sheet.png, an 8-column
grid of 512 x 568 frames in the same frame space as the other wall-shadow
sheets (L8, white = shadow). Key k sits in cell k * STEPS; every gap gets
STEPS - 1 in-betweens, so the sheet holds 4 * STEPS frames and cell 4 * STEPS
wraps to cell 0.

In-betweens: the candle hand travels up to ~170 PSD px between keys, too far for
a plain distance-field blend (the thin candle would fade out and back in). Each
gap fits a rigid transform to the candle (ICP), carries hand and candle along a
fraction of it with a falloff into the sleeve while the face stays put, warps
both keys to the same in-between pose and blends their signed distance fields.

Prints the boss-hand palm in shadow-local pixels; it must match GRIP_POINT in
scenes/levels/hallway_mother_shadow.gd.

Usage: python -I tools/build_mother_shadow_grab.py <妈妈影子.psd>
Needs psd-tools, Pillow, NumPy and SciPy.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image
from psd_tools import PSDImage
from scipy import ndimage
from scipy.spatial import cKDTree


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/art/backgrounds/hallway_chase/shadow/grab_sheet.png"
KEY_LAYERS = ("1", "2", "3", "4")
HAND_LAYER = "boss手"
STEPS = 10
COLUMNS = 8
FRAME = (512, 568)
# Frame px = PSD px * PSD_SCALE + PSD_OFFSET. Fitted on the skirt (below the
# waist, the part the painter traced) against chase_idle_right frame 0: the hem
# lands on the same line, so the in-game hem projection keeps working.
PSD_SCALE = 0.202
PSD_OFFSET = (67.0, 24.0)
# Shadow-local px = frame px - FRAME_ORIGIN + sprite offset of 丽娘 (0, -228).
LOCAL_FROM_FRAME = (-256.0, -540.0)
# All tuning below is in PSD px; the warp runs at WORK_SCALE of the PSD.
WORK_SCALE = 0.5
CANDLE_X_MIN = 1180.0     # right of the face: only the candle hand reaches here
CANDLE_LENGTH = 150.0     # flame + wax above the fist, the rigid part
HAND_REACH = 330.0        # candle axis extended through the fist
HAND_FULL, HAND_FADE = 90.0, 260.0
FACE_EDGE = (1140.0, 1230.0)
CHEST_TOP = (940.0, 1040.0)
CHEST_EDGE = (1000.0, 1150.0)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def layer_alpha(psd, name):
    for layer in psd.descendants():
        if layer.name == name:
            image = layer.composite(viewport=(0, 0, psd.width, psd.height))
            return np.asarray(image.convert("RGBA"))[..., 3]
    raise SystemExit("layer %r not found in the PSD" % name)


def key_mask(alpha):
    """Largest blob with its pinholes filled; brush specks are dropped."""
    small = np.asarray(Image.fromarray(alpha).resize(
        (round(alpha.shape[1] * WORK_SCALE), round(alpha.shape[0] * WORK_SCALE)),
        Image.LANCZOS)) > 127
    labels, count = ndimage.label(small)
    sizes = ndimage.sum(small, labels, range(1, count + 1))
    return ndimage.binary_fill_holes(labels == np.argmax(sizes) + 1)


def signed_distance(mask):
    return (ndimage.distance_transform_edt(~mask) - ndimage.distance_transform_edt(mask)
            + np.where(mask, 0.5, -0.5))


def candle_points(mask):
    """Flame and wax: the blob under the topmost pixel right of the face."""
    x_min = int(CANDLE_X_MIN * WORK_SCALE)
    ys, xs = np.nonzero(mask[:, x_min:])
    top = ys.min()
    region = np.zeros_like(mask)
    keep = ys < top + CANDLE_LENGTH * WORK_SCALE
    region[ys[keep], xs[keep] + x_min] = True
    labels, _ = ndimage.label(region)
    first = np.argmin(ys)
    ys, xs = np.nonzero(labels == labels[ys[first], xs[first] + x_min])
    return np.c_[xs, ys].astype(np.float64)


def main_axis(points):
    _, vectors = np.linalg.eigh(np.cov((points - points.mean(0)).T))
    d = vectors[:, 1] if vectors[1, 1] >= 0.0 else -vectors[:, 1]
    return np.arctan2(d[1], d[0])


def fit_rigid(src, dst, iterations=60):
    """T(p) = R(theta)(p - c) + c + tau, trimmed point-to-point ICP."""
    c = src.mean(0)
    theta = main_axis(dst) - main_axis(src)
    tau = dst.mean(0) - c
    tree = cKDTree(dst)
    picks = np.random.default_rng(0).choice(len(src), min(4000, len(src)), replace=False)
    points = src[picks]
    for _ in range(iterations):
        rot = np.array([[np.cos(theta), -np.sin(theta)], [np.sin(theta), np.cos(theta)]])
        dist, nearest = tree.query((points - c) @ rot.T + c + tau)
        good = dist < np.quantile(dist, 0.9)
        p, q = points[good], dst[nearest[good]]
        pc, qc = p.mean(0), q.mean(0)
        u, _, vt = np.linalg.svd((p - pc).T @ (q - qc))
        if np.linalg.det(vt.T @ u.T) < 0.0:
            vt[1] *= -1.0
        rot = vt.T @ u.T
        theta = np.arctan2(rot[1, 0], rot[0, 0])
        tau = qc - rot @ pc - c + rot @ c
    return c, theta, tau, float(dist[good].mean())


def hand_weight(candle):
    """1 on candle and fist, fading into the sleeve; 0 on the face and chest."""
    tip = candle[np.argmin(candle[:, 1])]
    axis = candle.mean(0) - tip
    end = tip + axis / np.linalg.norm(axis) * HAND_REACH * WORK_SCALE
    s = 1.0 / WORK_SCALE

    def weight(x, y):
        ab = end - tip
        t = np.clip(((x - tip[0]) * ab[0] + (y - tip[1]) * ab[1]) / (ab @ ab), 0.0, 1.0)
        dist = np.hypot(x - tip[0] - t * ab[0], y - tip[1] - t * ab[1]) * s
        px, py = x * s, y * s
        keep = smoothstep(*FACE_EDGE, px) + smoothstep(*CHEST_TOP, py) * smoothstep(*CHEST_EDGE, px)
        return (1.0 - smoothstep(HAND_FULL, HAND_FADE, dist)) * np.clip(keep, 0.0, 1.0)
    return weight


def pull_back(x, y, weight, c, theta, tau, t, iterations=8):
    """Source point s of the forward warp s + w(s) (T^t(s) - s) that lands on (x, y)."""
    sx, sy = x.copy(), y.copy()
    cos_a, sin_a = np.cos(theta * t), np.sin(theta * t)
    for _ in range(iterations):
        w = weight(sx, sy)
        dx, dy = sx - c[0], sy - c[1]
        tx = cos_a * dx - sin_a * dy + c[0] + t * tau[0]
        ty = sin_a * dx + cos_a * dy + c[1] + t * tau[1]
        sx = x - w * (tx - sx)
        sy = y - w * (ty - sy)
    return sx, sy


def to_frame(coverage):
    """Work-space coverage -> one 512 x 568 frame, area-filtered."""
    pad = 600
    canvas = np.zeros((coverage.shape[0] + 2 * pad, coverage.shape[1] + 2 * pad), np.uint8)
    canvas[pad:-pad, pad:-pad] = np.round(coverage * 255.0)
    k = WORK_SCALE / PSD_SCALE
    box = tuple(float(v) for v in (
        pad - PSD_OFFSET[0] * k, pad - PSD_OFFSET[1] * k,
        pad + (FRAME[0] - PSD_OFFSET[0]) * k, pad + (FRAME[1] - PSD_OFFSET[1]) * k))
    return Image.fromarray(canvas).resize(FRAME, Image.LANCZOS, box=box)


def inbetweens(masks):
    fields = [signed_distance(m) for m in masks]
    yy, xx = np.mgrid[0:masks[0].shape[0], 0:masks[0].shape[1]].astype(np.float64)
    frames = []
    for k in range(len(masks)):
        n = (k + 1) % len(masks)
        candle_a, candle_b = candle_points(masks[k]), candle_points(masks[n])
        c, theta, tau, error = fit_rigid(candle_a, candle_b)
        print("key %d -> %d: candle %.1f deg, (%.0f, %.0f) PSD px, ICP residual %.2f px" % (
            k + 1, n + 1, np.degrees(theta), tau[0] / WORK_SCALE, tau[1] / WORK_SCALE,
            error / WORK_SCALE))
        weight_a, weight_b = hand_weight(candle_a), hand_weight(candle_b)
        for step in range(STEPS):
            t = step / STEPS
            ax, ay = pull_back(xx, yy, weight_a, c, theta, tau, t)
            # The inverse transform, centred where the candle sits in the next key.
            bx, by = pull_back(xx, yy, weight_b, c + tau, -theta, -tau, 1.0 - t)
            field = (1.0 - t) * ndimage.map_coordinates(fields[k], [ay, ax], order=1, mode="nearest") \
                + t * ndimage.map_coordinates(fields[n], [by, bx], order=1, mode="nearest")
            frames.append(to_frame(np.clip(0.5 - field, 0.0, 1.0)))
    return frames


def grip_point(alpha):
    """Palm of the guide hand: centroid of its fingers-and-palm half."""
    ys, xs = np.nonzero(alpha > 40)
    palm = xs < xs.min() + 0.55 * (xs.max() - xs.min())
    psd = np.array([xs[palm].mean(), ys[palm].mean()])
    frame = psd * PSD_SCALE + np.array(PSD_OFFSET)
    return frame + np.array(LOCAL_FROM_FRAME)


def main():
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    psd = PSDImage.open(sys.argv[1])
    masks = [key_mask(layer_alpha(psd, name)) for name in KEY_LAYERS]
    frames = inbetweens(masks)
    rows = (len(frames) + COLUMNS - 1) // COLUMNS
    sheet = Image.new("L", (FRAME[0] * COLUMNS, FRAME[1] * rows), 0)
    for i, frame in enumerate(frames):
        sheet.paste(frame, ((i % COLUMNS) * FRAME[0], (i // COLUMNS) * FRAME[1]))
    sheet.save(OUT, optimize=True)
    print("%d frames (%d per gap) -> %s" % (len(frames), STEPS, OUT.relative_to(ROOT)))
    grip = grip_point(layer_alpha(psd, HAND_LAYER))
    print("GRIP_POINT := Vector2(%.1f, %.1f)" % (grip[0], grip[1]))


if __name__ == "__main__":
    main()
