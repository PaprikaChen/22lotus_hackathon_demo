"""Split the second-loop corridor PSD (第二次循环新增东西+突脸.psd) into PNGs.

The corridor map is shared by courtyard_01 (first pass) and courtyard_03
(second pass); this PSD is the courtyard_03 version. Only the layers that
change on the second pass are exported; every layer whose own name or group
name contains 无用图层 is skipped, except the red head lanterns (灯笼（无用图层),
which the user asked for later and which GROUPS lists by name. Each piece is cropped to its
non-transparent bounds at the original resolution (no scaling, layer opacity
NOT baked) and grouped into one
sub-folder per gameplay group. A layout JSON records the PSD canvas position,
stacking order, opacity and visibility so the pieces can be re-stacked in
Godot.

Layers that hold the same picture at several positions (the servant face,
the statue pupils) are exported once; the JSON lists every placement.
In-place animations (the red ribbons) become one horizontal sheet whose
frames share the union bounds, like the first-loop tree_ribbons sheet.
The head-lantern layer holds six lanterns and is cut into one PNG each.

Usage: python -I tools/split_courtyard_03_loop2_psd.py <project_root> <第二次循环新增东西+突脸.psd> [--overwrite]

Without --overwrite the script refuses to replace files that already exist.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from psd_tools import PSDImage

OVERWRITE = "--overwrite" in sys.argv
sys.argv = [a for a in sys.argv if a != "--overwrite"]
ROOT = sys.argv[1]
PSD_PATH = sys.argv[2]

OUT = "assets/art/sprites/courtyard_03_loop2"
SKIP_MARK = "无用图层"
# Shared sprites may differ by a few levels of noise between copies.
SHARED_TOLERANCE = 8

# kind: single = one layer -> one file; shared = same picture at several
# positions -> one file, many placements; sheet = in-place frames -> one
# horizontal sheet. Keys are "group/.../layer#occurrence" (occurrence counts
# duplicate paths from the bottom of the stack).
GROUPS = [
    {"name": "jumpscare_servant", "label": "家丁突脸", "sprites": [
        {"kind": "shared", "file": "servant_face.png", "layers": [
            "前段家丁突脸/1#0", "前段家丁突脸/2#0", "前段家丁突脸/3#0",
            "前段家丁突脸/4#0", "前段家丁突脸/5#0", "后段家丁突脸#0"]},
    ]},
    {"name": "jumpscare_mother", "label": "妈妈突脸", "sprites": [
        {"kind": "single", "file": "mother_willow.png", "layers": ["柳树妈妈突脸#0"]},
        {"kind": "single", "file": "mother_tomb.png", "layers": ["墓碑妈妈突脸#0"]},
    ]},
    {"name": "statue_eyes", "label": "石像眼睛跟随", "sprites": [
        {"kind": "single", "file": "statue_front.png", "layers": ["石像眼睛跟随/前景-石像#0"]},
        {"kind": "shared", "file": "statue_eye.png", "layers": [
            "石像眼睛跟随/石像眼睛-左/左眼#0", "石像眼睛跟随/石像眼睛-左/右眼#0",
            "石像眼睛跟随/石像眼睛-右/左眼#0", "石像眼睛跟随/石像眼睛-右/右眼#0"]},
    ]},
    {"name": "red_ribbons", "label": "布条动效（变红）", "sprites": [
        {"kind": "sheet", "file": "red_ribbons.png", "layers": [
            "布条动效（变红了/1#0", "布条动效（变红了/2#0",
            "布条动效（变红了/3#0", "布条动效（变红了/4#0"]},
    ]},
    {"name": "lantern_light", "label": "灯笼光", "sprites": [
        {"kind": "single", "file": "lantern_light_01.png", "layers": ["灯笼光（移动/图层 52#0"]},
        {"kind": "single", "file": "lantern_light_02.png", "layers": ["灯笼光（移动/图层 52#1"]},
        {"kind": "single", "file": "lantern_light_03.png", "layers": ["灯笼光（移动/图层 52#2"]},
        {"kind": "single", "file": "lantern_light_04.png", "layers": ["灯笼光（移动/图层 52#3"]},
        {"kind": "single", "file": "lantern_light_05.png", "layers": ["灯笼光（移动/图层 52#4"]},
        {"kind": "single", "file": "corridor_lantern_glow.png", "layers": ["回廊灯笼光#0"]},
    ]},
    # The head lanterns sit in a group marked 无用图层, but the user asked for
    # them (they replace the blue lanterns once the incense memory is over).
    # One layer holds six lanterns; "pieces" cuts it by canvas column ranges.
    {"name": "head_lanterns", "label": "人头灯笼（回忆后替换）", "sprites": [
        {"kind": "pieces", "layers": ["灯笼（无用图层/图层 49#0"], "pieces": [
            {"file": "head_lantern_01.png", "x_range": [11000, 11205]},
            {"file": "head_lantern_02.png", "x_range": [11205, 11474]},
            {"file": "head_lantern_03.png", "x_range": [11474, 11720]},
            {"file": "head_lantern_04.png", "x_range": [11720, 11926]},
            {"file": "head_lantern_05.png", "x_range": [11926, 12167]},
            {"file": "head_lantern_06.png", "x_range": [12167, 12420]},
        ]},
    ]},
    {"name": "darkness", "label": "黑暗覆盖", "sprites": [
        {"kind": "single", "file": "darkness_overlay.png", "layers": ["黑暗覆盖#0"]},
    ]},
    {"name": "floating_flowers", "label": "桥前浮游花", "sprites": [
        {"kind": "single", "file": "bridge_floating_flowers.png", "layers": ["新增-桥前浮游花#0"]},
    ]},
    {"name": "fallen_horse", "label": "倒地木马", "sprites": [
        {"kind": "single", "file": "horse_fallen.png", "layers": ["倒地木马（需替换原来的#0"]},
    ]},
]


def collect(psd):
    """Flat bottom-to-top list of pixel layers with path key and visibility."""
    out = []
    seen = {}

    def walk(layers, path, parent_visible):
        for layer in layers:
            names = path + [layer.name]
            visible = parent_visible and layer.visible
            if layer.is_group():
                walk(layer, names, visible)
                continue
            path_key = "/".join(names)
            occ = seen.get(path_key, 0)
            seen[path_key] = occ + 1
            out.append({
                "key": f"{path_key}#{occ}",
                "names": names,
                "layer": layer,
                "visible": visible,
                "stack_index": len(out),
            })

    walk(psd, [], True)
    return out


def crop(info):
    layer = info["layer"]
    arr = np.asarray(layer.topil().convert("RGBA"))
    ys, xs = np.nonzero(arr[..., 3] > 0)
    if len(xs) == 0:
        raise SystemExit(f"layer {info['key']} is empty")
    x0, x1, y0, y1 = int(xs.min()), int(xs.max()) + 1, int(ys.min()), int(ys.max()) + 1
    ox, oy = layer.offset
    return arr[y0:y1, x0:x1].copy(), (ox + x0, oy + y0)


def placement(info, pos):
    return {
        "psd_layer": "/".join(info["names"]),
        "canvas_pos": [int(pos[0]), int(pos[1])],
        "stack_index": info["stack_index"],
        "opacity": round(info["layer"].opacity / 255.0, 3),
        "visible": info["visible"],
    }


def save(rel, arr, written):
    path = os.path.join(ROOT, rel)
    if os.path.exists(path) and not OVERWRITE:
        raise SystemExit(f"{rel} exists; pass --overwrite to replace it")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    Image.fromarray(arr, "RGBA").save(path, optimize=True)
    written.append((rel, arr))


def main():
    psd = PSDImage.open(PSD_PATH)
    layers = collect(psd)
    by_key = {info["key"]: info for info in layers}

    wanted = {k for g in GROUPS for s in g["sprites"] for k in s["layers"]}
    skipped = [i["key"] for i in layers
               if i["key"] not in wanted and any(SKIP_MARK in n for n in i["names"])]
    missing = [k for k in wanted if k not in by_key]
    unmapped = [i["key"] for i in layers if i["key"] not in wanted and i["key"] not in skipped]
    if missing or unmapped:
        raise SystemExit(f"layer map out of date. missing={missing} unmapped={unmapped}")

    written = []
    groups_json = []
    for group in GROUPS:
        folder = f"{OUT}/{group['name']}"
        sprites_json = []
        for spec in group["sprites"]:
            infos = [by_key[k] for k in spec["layers"]]
            rel = f"{folder}/{spec.get('file', '')}"
            entry = {"file": spec.get("file", ""), "kind": spec["kind"]}
            if spec["kind"] == "single":
                arr, pos = crop(infos[0])
                save(rel, arr, written)
                entry["size"] = [arr.shape[1], arr.shape[0]]
                entry["placements"] = [placement(infos[0], pos)]
            elif spec["kind"] == "shared":
                crops = [crop(i) for i in infos]
                base = crops[0][0]
                for (arr, _), info in zip(crops[1:], infos[1:]):
                    if arr.shape != base.shape:
                        raise SystemExit(f"{info['key']} differs in size from {infos[0]['key']}")
                    diff = int(np.abs(arr.astype(int) - base.astype(int)).max())
                    if diff > SHARED_TOLERANCE:
                        raise SystemExit(f"{info['key']} is not the same picture (max diff {diff})")
                save(rel, base, written)
                entry["size"] = [base.shape[1], base.shape[0]]
                entry["placements"] = [placement(i, c[1]) for i, c in zip(infos, crops)]
            elif spec["kind"] == "sheet":
                crops = [crop(i) for i in infos]
                x0 = min(c[1][0] for c in crops)
                y0 = min(c[1][1] for c in crops)
                x1 = max(c[1][0] + c[0].shape[1] for c in crops)
                y1 = max(c[1][1] + c[0].shape[0] for c in crops)
                fw, fh = x1 - x0, y1 - y0
                sheet = np.zeros((fh, fw * len(crops), 4), np.uint8)
                for n, (arr, pos) in enumerate(crops):
                    dx, dy = n * fw + pos[0] - x0, pos[1] - y0
                    sheet[dy:dy + arr.shape[0], dx:dx + arr.shape[1]] = arr
                save(rel, sheet, written)
                entry["frames"] = len(crops)
                entry["frame_size"] = [fw, fh]
                entry["placements"] = [placement(infos[0], (x0, y0))]
                entry["frame_layers"] = ["/".join(i["names"]) for i in infos]
            elif spec["kind"] == "pieces":
                full, (fx, fy) = crop(infos[0])
                taken = np.zeros(full.shape[:2], bool)
                entry["pieces"] = []
                for piece in spec["pieces"]:
                    a, b = piece["x_range"]
                    sub = full[:, max(0, a - fx):max(0, b - fx)]
                    ys, xs = np.nonzero(sub[..., 3] > 0)
                    if len(xs) == 0:
                        raise SystemExit(f"{piece['file']}: no pixels in {piece['x_range']}")
                    x0 = max(0, a - fx) + int(xs.min())
                    x1 = max(0, a - fx) + int(xs.max()) + 1
                    y0, y1 = int(ys.min()), int(ys.max()) + 1
                    arr = full[y0:y1, x0:x1].copy()
                    taken[y0:y1, x0:x1] = True
                    save(f"{folder}/{piece['file']}", arr, written)
                    entry["pieces"].append({
                        "file": piece["file"], "size": [arr.shape[1], arr.shape[0]],
                        "placements": [placement(infos[0], (fx + x0, fy + y0))]})
                left = int(np.count_nonzero((full[..., 3] > 0) & ~taken))
                if left:
                    raise SystemExit(f"{spec['layers'][0]}: {left} pixels fall outside every piece")
                entry.pop("file")
            sprites_json.append(entry)
        groups_json.append({"name": group["name"], "label": group["label"],
                            "folder": f"res://{folder}/", "sprites": sprites_json})

    layout = {
        "source": os.path.basename(PSD_PATH),
        "canvas": [int(psd.width), int(psd.height)],
        "note": ("第二次经过走廊（courtyard_03）新增的变化层。canvas_pos 是 PSD 画布坐标（原尺寸，未缩放），"
                 "贴图左上角对齐；opacity 是 PSD 图层不透明度，未烘焙进贴图；visible=false 表示该层或其组在 PSD 里是隐藏的；"
                 "stack_index 越大越靠上（含无用图层一起计数）。shared = 同一张图摆在多个位置；"
                 "sheet = 横排帧，每帧 frame_size，第一帧左上角在 canvas_pos；"
                 "pieces = 一个图层按列切成几张，每张各有 canvas_pos。"),
        "groups": groups_json,
        "skipped_layers": skipped,
    }
    json_rel = f"{OUT}/courtyard_03_loop2.json"
    json_path = os.path.join(ROOT, json_rel)
    if os.path.exists(json_path) and not OVERWRITE:
        raise SystemExit(f"{json_rel} exists; pass --overwrite to replace it")
    with open(json_path, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(layout, fh, ensure_ascii=False, indent=2)
        fh.write("\n")

    # Read every PNG back and make sure it round-trips exactly.
    for rel, arr in written:
        back = np.asarray(Image.open(os.path.join(ROOT, rel)).convert("RGBA"))
        if back.shape != arr.shape or not np.array_equal(back, arr):
            raise SystemExit(f"{rel} did not round-trip")
        print(f"{rel}  {arr.shape[1]}x{arr.shape[0]}")
    print(f"{json_rel}  ({len(written)} png, skipped {len(skipped)} layers)")


if __name__ == "__main__":
    main()
