"""Export the interior_01 room PSD (妈妈房内（合并版.psd) as one cropped PNG per layer.

Every layer is cropped to its non-transparent bounds at the original resolution
(no scaling; layer opacity is NOT baked, it is recorded in the layout). Layers
that hold several unconnected objects (windows, wall scrolls, foreground) are
split into one PNG per object. The layout JSON records the PSD canvas position
of every piece: in interior_01.tscn the pieces sit under nodes scaled by 0.6,
so a sprite's `position` is exactly its `canvas_pos`.

Not exported: 背景 (plain white, completely covered by the opaque wall layer)
and 丽娘 (a size reference of the player).

Usage: python -I tools/split_interior_01_room_psd.py <project_root> <妈妈房内（合并版.psd> [--overwrite]
"""
import json
import os
import sys
from concurrent.futures import ProcessPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I leaves it out

import numpy as np
from PIL import Image
from psd_tools import PSDImage
from scipy import ndimage

BG = "assets/art/backgrounds/interior_01"
INT = "assets/art/sprites/interactables/interior_01/room"
LAYOUT = f"{BG}/interior_01_layout.json"
WORKERS = 6

# Shelf ornaments glow while the shelf puzzle runs; the glow shader draws
# outside the silhouette (18 px) and cannot leave the texture, so keep a margin.
GLOW_MARGIN = 22

FILES = {
    "中景-墙+地面": f"{BG}/wall_ground.png",
    "互动物-和离书": f"{INT}/letter.png",
    "中景-煮药区/屏风": f"{BG}/medicine_screen.png",
    "中景-煮药区/花瓶": f"{BG}/medicine_vase.png",
    "中景-煮药区/探索物-药炉": f"{INT}/medicine_stove.png",
    "中景-煮药区/椅子": f"{BG}/medicine_chair.png",
    "中景-煮药区/探索物-药碗": f"{INT}/medicine_bowl_table.png",
    "隔断": f"{BG}/partition.png",
    "书架/书架": f"{BG}/bookshelf.png",
    "书架/探索物-山河志": f"{INT}/bookshelf_books.png",
    "中景-衣架/衣架": f"{BG}/clothes_rack.png",
    "中景-衣架/探索物-蓑衣": f"{INT}/straw_cape.png",
    "中景-衣架/探索物-马鞭": f"{INT}/horsewhip.png",
    "探索物-四方石": f"{INT}/stones.png",
    "中景-妈妈画卷/屏风": f"{BG}/portrait_screen.png",
    "中景-妈妈画卷/互动物-妈妈画卷/探索后": f"{INT}/portrait_unrolled.png",
    "中景-妈妈画卷/互动物-妈妈画卷/未探索": f"{INT}/portrait_rolled.png",
    "中景-妈妈画卷/氛围光": f"{BG}/portrait_glow.png",
    "中景-妈妈画卷/氛围点": f"{BG}/portrait_sparkles.png",
    "中景-妈妈画卷/香炉": f"{INT}/censer.png",
    "中景-妈妈画卷/香炉烟雾": f"{BG}/censer_smoke.png",
    "中景-妈妈画卷/树枝": f"{BG}/portrait_branches.png",
    "中景-书桌/画中枝": f"{BG}/desk_painting_branch.png",
    "中景-书桌/书桌-探索物": f"{INT}/writing_desk.png",
    "中景-书桌/椅子": f"{BG}/desk_chair.png",
    "中景-博古架/机关/图层 99": f"{INT}/curio_item_1.png",
    "中景-博古架/机关/图层 95": f"{INT}/curio_item_2.png",
    "中景-博古架/机关/图层 97": f"{INT}/curio_item_3.png",
    "中景-博古架/机关/图层 98": f"{INT}/curio_item_4.png",
    "中景-博古架/机关/图层 96": f"{INT}/curio_item_5.png",
    "中景": f"{BG}/tall_vase.png",
    "中景-床/探索": f"{INT}/bedside_book_stool.png",
    "中景-床/床": f"{BG}/bed.png",
    "中前景": f"{BG}/front_partition.png",
}

# layer -> [(file, bounds of the object's main connected piece)]
SPLIT = {
    "背景-窗户": [
        (f"{BG}/window_01.png", (0, 0, 202, 349)),
        (f"{BG}/window_02.png", (1866, 0, 2705, 434)),
        (f"{BG}/window_03.png", (4378, 0, 5123, 347)),
    ],
    "背景-画卷": [
        (f"{BG}/wall_scroll_01.png", (1631, 19, 1886, 537)),
        (f"{BG}/wall_scroll_02.png", (2723, 26, 2978, 544)),
        (f"{BG}/wall_scroll_03.png", (6795, 0, 7521, 342)),
        (f"{BG}/wall_scroll_04.png", (7573, 4, 7828, 584)),
        (f"{BG}/wall_scroll_05.png", (8710, 0, 8962, 555)),
    ],
    "前景": [
        (f"{BG}/front_vase_01.png", (0, 673, 381, 1080)),
        (f"{BG}/front_branch_01.png", (401, 776, 1215, 1080)),
        (f"{BG}/front_vase_02.png", (1491, 755, 1760, 1080)),
        (f"{BG}/front_branch_02.png", (2314, 708, 4338, 1080)),
        (f"{BG}/front_stand_01.png", (4214, 749, 4853, 1080)),
        (f"{BG}/front_vase_03.png", (4862, 68, 5515, 1080)),
        (f"{BG}/front_boots_chest.png", (5046, 742, 5884, 1080)),
        (f"{BG}/front_tea_table.png", (7411, 760, 8219, 1080)),
        (f"{BG}/front_bonsai.png", (8385, 652, 8763, 1080)),
        (f"{BG}/front_branch_03.png", (7574, 0, 9741, 665)),
        (f"{BG}/front_vase_04.png", (9515, 234, 9741, 1080)),
    ],
}

SHELF_LAYER = "中景-博古架/博古架"
SHELF_FILES = (f"{INT}/curio_shelf.png", f"{INT}/curio_mirror.png", f"{INT}/curio_table_screen.png")
DARK_LAYER = "黑暗覆盖"
DARK_FILE = f"{BG}/darken_overlay.png"
DARK_COLUMN = 8  # the overlay only changes with y; keep a strip, stretch it in the scene
SKIPPED = {"背景", "丽娘"}


def walk(group, prefix=""):
    for layer in group:
        path = prefix + layer.name
        if layer.is_group():
            yield from walk(layer, path + "/")
        else:
            yield path, layer


def full_canvas(layer, size) -> np.ndarray:
    image = layer.topil().convert("RGBA")
    if layer.bbox == (0, 0, *size):
        return np.array(image)
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    canvas.paste(image, (layer.left, layer.top))
    return np.array(canvas)


def bounds(alpha: np.ndarray, margin: int = 0):
    ys = np.nonzero(alpha.any(axis=1))[0]
    xs = np.nonzero(alpha.any(axis=0))[0]
    h, w = alpha.shape
    return (max(int(xs[0]) - margin, 0), max(int(ys[0]) - margin, 0),
            min(int(xs[-1]) + 1 + margin, w), min(int(ys[-1]) + 1 + margin, h))


def save(root: str, name: str, rgba: np.ndarray, pos, layer, path: str) -> dict:
    dst = os.path.join(root, name)
    Image.fromarray(rgba, "RGBA").save(dst)
    return {"file": name, "psd_layer": path, "canvas_pos": [int(pos[0]), int(pos[1])],
            "size": [rgba.shape[1], rgba.shape[0]], "opacity": layer.opacity}


def crop_save(root, name, rgba, layer, path, margin=0) -> dict:
    x0, y0, x1, y1 = bounds(rgba[..., 3], margin)
    return save(root, name, rgba[y0:y1, x0:x1], (x0, y0), layer, path)


def box_distance(a, b) -> float:
    dx = max(b[0] - a[2], a[0] - b[2], 0)
    dy = max(b[1] - a[3], a[1] - b[3], 0)
    return float(dx * dx + dy * dy)


def split_objects(root, rgba, layer, path) -> list:
    """Give every connected piece to its object; loose specks go to the nearest one."""
    parts = SPLIT[path]
    labels, count = ndimage.label(rgba[..., 3] > 0, structure=np.ones((3, 3)))
    boxes = [(s[1].start, s[0].start, s[1].stop, s[0].stop) for s in ndimage.find_objects(labels)]
    owner = np.zeros(count + 1, dtype=np.int16)
    for i, box in enumerate(boxes, 1):
        exact = [k for k, (_, seed) in enumerate(parts) if seed == box]
        owner[i] = 1 + (exact[0] if exact else min(range(len(parts)), key=lambda k: (
            box_distance(box, parts[k][1]),
            (parts[k][1][2] - parts[k][1][0]) * (parts[k][1][3] - parts[k][1][1]))))
    missing = [name for name, seed in parts if seed not in boxes]
    if missing:
        raise SystemExit(f"{path}: the drawing changed, re-measure {missing}")
    owned = owner[labels]
    out = []
    for k, (name, _) in enumerate(parts, 1):
        x0, y0, x1, y1 = bounds(owned == k)
        piece = rgba[y0:y1, x0:x1].copy()
        piece[owned[y0:y1, x0:x1] != k] = 0
        out.append(save(root, name, piece, (x0, y0), layer, path))
    return out


def split_shelf(root, rgba, layer, path) -> list:
    """Bare shelf + the two ornaments on top, already swapped (see swap_interior_01_shelf_ornaments.py)."""
    import swap_interior_01_shelf_ornaments as swap

    bare, mirror, screen = swap.take_apart(rgba)
    mirror_pos = (swap.MIRROR_NEW_RIGHT - mirror.shape[1] + 1,
                  swap.LEFT_TOP - (mirror.shape[0] - swap.FOOT_EXTEND))
    screen_pos = (swap.SCREEN_NEW_CENTER - screen.shape[1] // 2,
                  swap.MID_TOP - (screen.shape[0] - swap.FOOT_EXTEND))
    return [crop_save(root, SHELF_FILES[0], bare, layer, path),
            save(root, SHELF_FILES[1], mirror, mirror_pos, layer, path),
            save(root, SHELF_FILES[2], screen, screen_pos, layer, path)]


def export(job) -> list:
    root, psd_path, paths = job
    psd = PSDImage.open(psd_path)
    out = []
    for path, layer in walk(psd):
        if path not in paths:
            continue
        rgba = full_canvas(layer, psd.size)
        if path in SPLIT:
            out += split_objects(root, rgba, layer, path)
        elif path == SHELF_LAYER:
            out += split_shelf(root, rgba, layer, path)
        elif path == DARK_LAYER:
            if np.ptp(rgba.astype(np.int16), axis=1).max() != 0:
                raise SystemExit(f"{path} is no longer a pure vertical gradient")
            out.append(save(root, DARK_FILE, rgba[:, :DARK_COLUMN], (0, 0), layer, path))
        else:
            margin = GLOW_MARGIN if "/机关/" in path else 0
            out.append(crop_save(root, FILES[path], rgba, layer, path, margin))
    return out


def main() -> None:
    overwrite = "--overwrite" in sys.argv
    root, psd_path = [a for a in sys.argv[1:] if a != "--overwrite"]
    psd = PSDImage.open(psd_path)
    order = [path for path, _ in walk(psd)]
    known = set(FILES) | set(SPLIT) | {SHELF_LAYER, DARK_LAYER} | SKIPPED
    if set(order) != known or len(order) != len(known):
        raise SystemExit(f"layers changed: {sorted(set(order) ^ known)}")
    names = list(FILES.values()) + [n for v in SPLIT.values() for n, _ in v] + [*SHELF_FILES, DARK_FILE, LAYOUT]
    existing = [n for n in names if os.path.exists(os.path.join(root, n))]
    if existing and not overwrite:
        raise SystemExit(f"{len(existing)} files exist (e.g. {existing[0]}); pass --overwrite to replace them")
    for folder in (BG, INT):
        os.makedirs(os.path.join(root, folder), exist_ok=True)

    todo = [p for p in order if p not in SKIPPED]
    jobs = [(root, psd_path, set(todo[i::WORKERS])) for i in range(WORKERS)]
    with ProcessPoolExecutor(WORKERS) as pool:
        pieces = [piece for result in pool.map(export, jobs) for piece in result]
    pieces.sort(key=lambda p: (order.index(p["psd_layer"]), names.index(p["file"])))
    layout = {"source": os.path.basename(psd_path), "canvas": list(psd.size), "pieces": pieces}
    with open(os.path.join(root, LAYOUT), "w", encoding="utf-8", newline="\n") as f:
        json.dump(layout, f, ensure_ascii=False, indent=1)
        f.write("\n")
    for p in pieces:
        print(f"{p['psd_layer']} -> {os.path.basename(p['file'])} {p['canvas_pos']} {p['size']}")


if __name__ == "__main__":
    main()
