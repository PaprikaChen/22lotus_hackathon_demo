"""Build the hallway wall-shadow art (needs Pillow, NumPy and SciPy).

- Per-frame silhouettes of 丽娘 with the mother's low bun, rebuilt from each
  frame's own skull so the bun and the nape follow every head bob and turn.
- The cutscene rig: five overlapping parts cut from chase_idle_right frame 0.
  At rest they add up to exactly that frame; the torso hidden behind the near
  sleeve is filled so the arm can swing away. Pivots are printed and must match
  RIG_PIVOTS in scenes/levels/hallway_mother_shadow.gd.
- Wall receiver masks.

Frame space: every silhouette frame is 512 x (512 + HEAD_PAD); sprite texture
pixel (x, y) sits at frame (x, y + HEAD_PAD).
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage
from scipy.spatial import ConvexHull


ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets/art"
OUT = ART / "backgrounds/hallway_chase/shadow"
HEAD_PAD = 56
FRAME = (512, 512 + HEAD_PAD)
SHEETS = {
    "chase_idle_right": 1, "chase_idle_left": -1,
    "run_right": 1, "run_left": -1,
    "jump_right": 1, "jump_left": -1,
    "walk_centered": 0, "idle": 0,
}
# Low bun at the nape, in skull radii: direction (deg, y down), distance, radii.
BUN_DEG, BUN_DIST, BUN_RX, BUN_RY = 134.0, 1.06, 0.40, 0.33
# Rig seeds inside the ink outlines of chase_idle_right frame 0 (texture px).
NEAR_SLEEVE_SEED = (255, 250)
NEAR_HAND_SEED = (258, 305)
FAR_SLEEVE_SEED = (320, 228)
WAIST_Y = 278
TORSO_BAND = (172, 342)


def fit_circle(points):
    x, y = points[:, 0], points[:, 1]
    a = np.c_[2 * x, 2 * y, np.ones(len(x))]
    cx, cy, c = np.linalg.lstsq(a, x * x + y * y, rcond=None)[0]
    return np.array([cx, cy]), float(np.sqrt(c + cx * cx + cy * cy))


def disc(r):
    yy, xx = np.mgrid[-r:r + 1, -r:r + 1]
    return xx * xx + yy * yy <= r * r


def poly_mask(points, shape):
    img = Image.new("L", (shape[1], shape[0]))
    ImageDraw.Draw(img).polygon([(float(x), float(y)) for x, y in points], fill=255)
    return np.asarray(img) > 127


def circle_mask(center, radius, shape):
    yy, xx = np.mgrid[0:shape[0], 0:shape[1]]
    return np.hypot(xx - center[0], yy - center[1]) <= radius


def ellipse_alpha(center, rx, ry, angle, shape):
    yy, xx = np.mgrid[0:shape[0], 0:shape[1]]
    dx, dy = xx - center[0], yy - center[1]
    u = (dx * np.cos(angle) + dy * np.sin(angle)) / rx
    v = (-dx * np.sin(angle) + dy * np.cos(angle)) / ry
    return np.clip((1.0 - np.sqrt(u * u + v * v)) * min(rx, ry) / 1.2 + 0.5, 0.0, 1.0)


def silhouette_alpha(rgba):
    # The painted braid on the left-facing sheets is half transparent; a cast
    # shadow has no such holes.
    return np.clip((rgba[..., 3].astype(np.float32) / 255.0 - 0.1) / 0.4, 0.0, 1.0)


def mother_head(rgba, facing):
    """Return (alpha, info): the frame's silhouette with Liniang's bob and braid
    replaced by hair pulled tight into a low bun. facing: 1 right, -1 left, 0 front."""
    if facing < 0:
        alpha, info = mother_head(rgba[:, ::-1], 1)
        for key in ("center", "bun"):
            info[key] = np.array([rgba.shape[1] - 1 - info[key][0], info[key][1]])
        return alpha[:, ::-1].copy(), info
    f = rgba.astype(np.float32) / 255.0
    r, g, b = f[..., 0], f[..., 1], f[..., 2]
    alpha = silhouette_alpha(rgba)
    solid = alpha > 0.5
    lum = 0.3 * r + 0.59 * g + 0.11 * b
    hair = solid & (lum < 0.36) & (b > r - 0.02)
    h, w = solid.shape
    yy, xx = np.mgrid[0:h, 0:w]
    top = int(np.where(solid.any(1))[0][0])
    # Skull: crown top edge plus the rear edge (both edges seen from the front).
    points = []
    for y in range(top, top + 78):
        xs = np.where(solid[y])[0]
        if len(xs):
            points.append((xs[0], y))
            if not facing:
                points.append((xs[-1], y))
    for x in np.where(solid[top:top + 30].any(0))[0]:
        ys = np.where(solid[top:top + 40, x])[0]
        if len(ys):
            points.append((x, top + ys[0]))
    center, radius = fit_circle(np.array(points, dtype=np.float32))
    dist = np.hypot(xx - center[0], yy - center[1])
    body = ndimage.binary_opening(ndimage.binary_dilation(solid & ~hair, disc(3)), disc(2))
    if facing:
        back = np.full(h, w, dtype=np.float32)
        for y in range(h):
            xs = np.where(body[y, : int(center[0] + radius)])[0]
            if len(xs):
                back[y] = xs[0]
        back = ndimage.median_filter(back, size=9)
        # Hair pulled tight: behind the ear the head follows the skull, not the bob.
        rear = (xx < center[0] + radius * 0.05) & (yy > center[1] - radius * 0.35)
        cut = solid & (dist > radius * 0.97) & rear & (yy < center[1] + radius * 1.05)
        cut |= hair & (dist > radius * 0.97) & (yy >= center[1] + radius * 1.05) & (xx < back[:, None] - 1)
        cut &= ~(body & (xx > center[0] - radius * 0.25))
        alpha[cut] = 0.0
        # Nape from the occiput down into the jacket collar.
        collar_y = int(center[1] + radius * 1.18)
        collar_x = back[collar_y] if back[collar_y] < w else center[0] - radius * 0.3
        neck = poly_mask([
            center + radius * np.array([-0.52, 0.80]),
            (collar_x + 2.0, collar_y + 6.0),
            (center[0] + radius * 0.25, collar_y + 6.0),
            center + radius * np.array([0.10, 0.70]),
        ], solid.shape)
        alpha = np.maximum(alpha, neck.astype(np.float32))
        angle = np.deg2rad(BUN_DEG)
        bun_center = center + radius * BUN_DIST * np.array([np.cos(angle), np.sin(angle)])
        bun = ellipse_alpha(bun_center, radius * BUN_RX, radius * BUN_RY, angle - np.pi / 2, solid.shape)
        zone = (dist < radius * 1.5) & (xx < center[0] + radius * 0.1)
    else:
        # Front view: drop the curls beside the neck; the bun peeks out behind it.
        band = (yy > center[1] + radius * 0.45) & (yy < center[1] + radius * 1.16)
        alpha[band & (np.abs(xx - center[0]) > radius * 0.30) & (dist > radius * 0.93)] = 0.0
        bun_center = center + radius * np.array([0.0, 0.93])
        bun = ellipse_alpha(bun_center, radius * 0.50, radius * 0.24, 0.0, solid.shape)
        zone = (dist < radius * 1.6) & (yy > center[1])
    alpha = np.maximum(alpha, bun)
    # Soften only the rebuilt contour; small fillets where the bun meets skull and nape.
    shape = alpha > 0.5
    closed = ndimage.binary_closing(np.pad(shape, 12), disc(3))[12:-12, 12:-12]
    alpha[closed & ~shape & (np.hypot(xx - bun_center[0], yy - bun_center[1]) < radius * 1.1)] = 1.0
    smooth = ndimage.gaussian_filter((alpha > 0.5).astype(np.float32), 1.6)
    alpha = np.where(zone, np.clip((smooth - 0.5) * 3.0 + 0.5, 0.0, 1.0), alpha)
    return alpha, {"center": center, "radius": radius, "bun": bun_center, "top": top}


def to_frame(alpha):
    frame = np.zeros((FRAME[1], FRAME[0]), dtype=np.float32)
    frame[HEAD_PAD:] = alpha
    return frame


def blurred(alpha, radius=1.5):
    img = Image.fromarray((np.clip(alpha, 0, 1) * 255).astype(np.uint8))
    return img.filter(ImageFilter.GaussianBlur(radius))


def shadow_sheet(name, facing):
    source = np.asarray(Image.open(ART / f"sprites/liniang/liniang_{name}.png").convert("RGBA"))
    count = source.shape[1] // 512
    atlas = np.zeros((FRAME[1], source.shape[1]), dtype=np.float32)
    first = None
    for index in range(count):
        frame = source[:, index * 512:(index + 1) * 512]
        alpha, info = mother_head(frame, facing)
        atlas[HEAD_PAD:, index * 512:(index + 1) * 512] = alpha
        if index == 0:
            first = (frame, alpha, info)
    blurred(atlas).save(OUT / f"{name}.png")
    return first


def hull_mask(mask):
    ys, xs = np.nonzero(mask)
    points = np.c_[xs, ys].astype(np.float64)
    hull = ConvexHull(points)
    return poly_mask(points[hull.vertices], mask.shape) | mask


def neck_line(info):
    """Straight cut under the bun and the chin: (x0, y0, x1, y1) in texture px."""
    c, r = info["center"], info["radius"]
    return c[0] - 1.4 * r, c[1] + 1.27 * r, c[0] + 0.8 * r, c[1] + 0.98 * r


def below_line(line, shape, margin):
    x0, y0, x1, y1 = line
    yy, xx = np.mgrid[0:shape[0], 0:shape[1]]
    return yy >= y0 + (xx - x0) * (y1 - y0) / (x1 - x0) + margin


def rig_parts(frame, alpha):
    """Cut chase_idle_right frame 0 into skirt, torso, head, near arm, far forearm."""
    info = mother_head(frame, 1)[1]
    f = frame.astype(np.float32) / 255.0
    lum = 0.3 * f[..., 0] + 0.59 * f[..., 1] + 0.11 * f[..., 2]
    sil = alpha > 0.5
    shape = sil.shape
    yy, xx = np.mgrid[0:shape[0], 0:shape[1]]
    labels, _ = ndimage.label(sil & (lum >= 0.48))

    def region(seed):
        return labels == labels[seed[1], seed[0]]

    sleeve = region(NEAR_SLEEVE_SEED)
    hand = region(NEAR_HAND_SEED)
    near = ndimage.binary_closing(np.pad(sleeve | hand, 8), disc(6))[8:-8, 8:-8]
    near = ndimage.binary_fill_holes(near | hull_mask((sleeve | hand) & (yy > 268) & (yy < 300)))
    near = ndimage.binary_dilation(near, disc(3)) & sil
    far = ndimage.binary_dilation(region(FAR_SLEEVE_SEED), disc(3))
    far |= (xx > 336) & (yy > 148) & (yy < 264)
    far &= sil & ~near

    near_top = np.where(near.any(1))[0][0]
    shoulder = np.array([np.where(near[near_top + 12])[0].mean(), near_top + 12.0])
    elbow_rows = far[:, 300:306].any(1)
    elbow = np.array([301.0, np.where(elbow_rows)[0].mean()])
    waist_cols = np.where(sil[WAIST_Y])[0]
    waist = np.array([(waist_cols[0] + 300.0) * 0.5, float(WAIST_Y)])
    line = neck_line(info)
    neck = np.array([info["center"][0] - 0.05 * info["radius"],
                     (line[1] + line[3]) * 0.5 - 2.0])
    hem_rows = np.where(sil.any(1))[0]
    hem_cols = np.where(sil[hem_rows[-1] - 4])[0]
    hem = np.array([hem_cols.mean(), float(hem_rows[-1])])

    band = (yy >= TORSO_BAND[0]) & (yy <= TORSO_BAND[1])
    core = sil & ~near & ~far
    # What the near sleeve and hand hide: the jacket and the skirt front.
    fill = hull_mask(core & band & below_line(line, shape, 6)) & near & band
    body = core | fill
    body |= ndimage.binary_dilation(body, disc(4)) & far & (xx < elbow[0] + 4)
    head = sil & ~below_line(line, shape, 9) & ~near & ~far
    head |= sil & circle_mask(neck, 12, shape)
    # Below the waist the torso keeps only a half disc round its pivot, so a lean
    # turns it inside the skirt top instead of swinging a square shelf out.
    half_waist = 0.5 * (300.0 - waist_cols[0]) + 2.0
    torso = body & below_line(line, shape, -9) & ((yy <= waist[1]) | circle_mask(waist, half_waist, shape))
    torso |= sil & circle_mask(neck, 12, shape)
    skirt = body & ((yy >= waist[1]) | circle_mask(waist, half_waist, shape))
    near |= sil & circle_mask(shoulder, 14, shape)
    far |= sil & circle_mask(elbow, 9, shape)
    parts = {"skirt": skirt, "torso": torso, "head": head, "near_arm": near, "far_arm": far}

    rest = np.zeros(shape, dtype=np.float32)
    for part_name, mask in parts.items():
        soft = np.asarray(blurred(mask.astype(np.float32), 1.2)).astype(np.float32) / 255.0
        rest = 1.0 - (1.0 - rest) * (1.0 - soft)
        canvas = to_frame(soft)
        la = np.stack([np.full_like(canvas, 255), canvas * 255], -1).astype(np.uint8)
        Image.fromarray(la, "LA").save(OUT / f"rig_{part_name}.png")
    reference = np.asarray(blurred(alpha.astype(np.float32), 1.2)).astype(np.float32) / 255.0
    error = np.abs(rest - reference)
    pivots = {"hem": hem, "waist": waist, "neck": neck, "shoulder": shoulder, "elbow": elbow}
    print("rig rest error: max %.3f, mean %.5f" % (error.max(), error.mean()))
    for key, value in pivots.items():
        print("  %-8s frame (%.1f, %.1f)" % (key, value[0], value[1] + HEAD_PAD))


def receiver(index, exclusions):
    image = Image.open(ART / f"backgrounds/hallway_chase/mid_wall_0{index}.png").convert("RGBA")
    # Step the receiver in from the painted lips of the window holes.
    half = image.getchannel("A").resize((image.width // 2, image.height // 2))
    mask = half.filter(ImageFilter.MinFilter(11)).resize(image.size, Image.Resampling.BILINEAR)
    draw = ImageDraw.Draw(mask)
    for polygon in exclusions:
        draw.polygon(polygon, fill=0)
    mask.save(OUT / f"wall_0{index}.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for sheet_name, sheet_facing in SHEETS.items():
        first_frame = shadow_sheet(sheet_name, sheet_facing)
        if sheet_name == "chase_idle_right":
            rig_parts(first_frame[0], first_frame[1])
    receiver(1, [
        [(744, 0), (847, 0), (846, 536), (865, 583), (728, 584), (740, 541)],
        [(2868, 0), (2913, 0), (2913, 744), (2867, 744)],
    ])
    receiver(2, [
        [(87, 0), (126, 0), (126, 241), (88, 244)],
        [(87, 369), (127, 370), (127, 744), (87, 744)],
        [(1081, 0), (1140, 0), (1140, 477), (1067, 484), (1080, 451)],
    ])
