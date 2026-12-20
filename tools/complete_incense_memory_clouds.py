"""Complete the incense-memory map clouds that the PSD canvas cut off.

Every cloud layer in 香炉回忆地图.psd touches at least one canvas edge, so the
cloud stops in a straight line there. Once the clouds drift, that line would
slide into view. For each cut edge this script mirrors the band next to the
cut outward and fades the mirrored part with a wavy, rounded falloff, so the
cloud ends in a soft billow instead of a straight edge. A transparent margin
is added all round so the billow shader never samples the texture border.

Originals are left untouched; results are written next to them as
<name>_full.png plus clouds_full_layout.json (canvas positions of the new
images, PSD canvas pixels, same coordinate system as the map layout).

Usage: python -I tools/complete_incense_memory_clouds.py <project_root> [--overwrite]
"""
import json
import os
import sys

import numpy as np
from PIL import Image

OVERWRITE = "--overwrite" in sys.argv
sys.argv = [a for a in sys.argv if a != "--overwrite"]
ROOT = sys.argv[1]
MAP_LAYOUT = "assets/art/backgrounds/incense_memory/incense_memory_map_layout.json"
OUT_DIR = "assets/art/sprites/ambient/incense_memory"
CANVAS = (2944, 1296)
PAD = 24
CUT_ALPHA = 40       # an edge counts as cut when its pixels are this opaque...
CUT_FRACTION = 0.05  # ...over at least this share of the edge
CLOUD_STEMS = ("mid_cloud", "cloud_01", "cloud_02", "cloud_03", "cloud_04", "cloud_06")


def smooth_noise_1d(n, bumps, seed):
    """Smooth 0..1 noise of length n with roughly `bumps` undulations."""
    rng = np.random.default_rng(seed)
    knots = rng.random(bumps + 3)
    x = np.linspace(0, bumps + 1, n)
    i = np.floor(x).astype(int)
    f = x - i
    f = f * f * (3 - 2 * f)
    return knots[i] * (1 - f) + knots[i + 1] * f


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / np.maximum(e1 - e0, 1e-6), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def extend_left(img, ext, seed):
    """Mirror the leftmost `ext` columns outward and fade them away."""
    h = img.shape[0]
    band = img[:, :ext][:, ::-1].copy()
    # distance from the seam, 0 at the seam column, 1 at the new outer edge
    u = (np.arange(ext)[::-1] / max(ext - 1, 1))[None, :]
    wobble = smooth_noise_1d(h, max(3, h // 140), seed)[:, None]
    end = 0.45 + 0.4 * wobble
    mask = 1.0 - smoothstep(end * 0.2, end, u)
    band[..., 3] *= mask
    return np.concatenate([band, img], axis=1)


def extend(img, edge, ext, seed):
    """Extend any edge by rotating it to the left, extending, rotating back."""
    k = {"left": 0, "top": 1, "right": 2, "bottom": 3}[edge]
    # rot90 with k=1 turns the array counter-clockwise: top edge -> left edge.
    r = np.rot90(img, k=k) if k else img
    r = extend_left(r, ext, seed)
    return np.rot90(r, k=-k) if k else r


def cut_edges(alpha, pos, size):
    x0, y0 = pos
    w, h = size
    edges = []
    checks = {
        "left": (x0 == 0, alpha[:, 0]),
        "right": (x0 + w == CANVAS[0], alpha[:, -1]),
        "top": (y0 == 0, alpha[0, :]),
        "bottom": (y0 + h == CANVAS[1], alpha[-1, :]),
    }
    for name, (on_canvas_edge, line) in checks.items():
        if on_canvas_edge and (line > CUT_ALPHA).mean() >= CUT_FRACTION:
            edges.append(name)
    return edges


def main():
    with open(os.path.join(ROOT, MAP_LAYOUT), encoding="utf-8") as fh:
        layout = json.load(fh)
    results = []
    for seed, entry in enumerate(layout["entries"]):
        stem = os.path.splitext(os.path.basename(entry["file"]))[0]
        if stem not in CLOUD_STEMS:
            continue
        src = os.path.join(ROOT, entry["file"][len("res://"):])
        img = np.asarray(Image.open(src).convert("RGBA"), dtype=np.float64)
        img[..., 3] /= 255.0
        edges = cut_edges(img[..., 3] * 255.0, entry["canvas_pos"], entry["size"])
        added = {"left": 0, "top": 0, "right": 0, "bottom": 0}
        for edge in edges:
            span = img.shape[1] if edge in ("left", "right") else img.shape[0]
            lo, hi = (160, 520) if edge in ("left", "right") else (120, 360)
            ext = int(min(max(0.45 * span, lo), hi, span))
            img = extend(img, edge, ext, seed * 7 + len(edges))
            added[edge] = ext
        img = np.pad(img, ((PAD, PAD), (PAD, PAD), (0, 0)))
        out = img.copy()
        out[..., 3] = np.round(out[..., 3] * 255.0)
        out = np.clip(out, 0, 255).astype(np.uint8)
        rel = f"{OUT_DIR}/{stem}_full.png"
        dst = os.path.join(ROOT, rel)
        if os.path.exists(dst) and not OVERWRITE:
            raise SystemExit(f"refusing to overwrite {rel} (pass --overwrite)")
        Image.fromarray(out, "RGBA").save(dst)
        pos = [entry["canvas_pos"][0] - added["left"] - PAD, entry["canvas_pos"][1] - added["top"] - PAD]
        results.append({
            "file": "res://" + rel,
            "source": entry["file"],
            "psd_layer": entry["psd_layer"],
            "cut_edges": edges,
            "extended_px": added,
            "padding_px": PAD,
            "canvas_pos": pos,
            "size": [out.shape[1], out.shape[0]],
            "psd_opacity": entry["psd_opacity"],
        })
        print(f"{stem}: cut {edges} -> {rel} pos={pos} size={out.shape[1]}x{out.shape[0]}")
    layout_rel = f"{OUT_DIR}/clouds_full_layout.json"
    if os.path.exists(os.path.join(ROOT, layout_rel)) and not OVERWRITE:
        raise SystemExit(f"refusing to overwrite {layout_rel} (pass --overwrite)")
    with open(os.path.join(ROOT, layout_rel), "w", encoding="utf-8", newline="\n") as fh:
        json.dump({
            "source_layout": "res://" + MAP_LAYOUT,
            "coordinate_system": "PSD canvas pixels (top-left origin), same as the map layout.",
            "note": "补齐后的云：被画布切掉的边向外镜像延伸并柔化收边，四周留透明边。原图未改动。",
            "entries": results,
        }, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    print("layout ->", layout_rel)


main()
