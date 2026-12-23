"""把美术重绘的皮影戏分层 PSD（《妈妈回忆新版.psd》）拆成 interior_02 用的素材。

每个图层裁到它自己的实际大小（紧贴非透明像素，不缩放、不改像素），写进
assets/art/backgrounds/drama/acts/：
  curtain.png             幕布（十幕共用）
  characters/*.png        妈妈（红衣 / 灰衣 / 灰衣小）、爸爸
  shared/outer_gate.png   最外层月洞门（第 4–10 幕逐像素相同，只存一份）
  actNN/*.png             各幕布景
  manifest.json           每张图在 1920×972 画布上的裁剪框、前后层级
一个图层里画了几样东西、游戏里又要分开拖的（两条鱼、左右山石……）按连通块分开，
每个半透明像素归最近的那块，拼回去和原图层完全一样。「动线」只是标注，不导出。

自由摆放的零件如果被画布边切断，挪到台中间会露出直边，所以另存一张
actNN/soft/*.png：只在那条边上做渐隐，供关卡使用；原样的那张照常保留。

用法（在仓库根目录，之后要 --import）：
  python -I tools/split_shadow_play_psd.py "<妈妈回忆新版.psd>"
依赖：psd-tools、Pillow、numpy、scipy。
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from psd_tools import PSDImage
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "art", "backgrounds", "drama", "acts")
RES = "res://assets/art/backgrounds/drama/acts/"
CANVAS = (1920, 972)
FIRST_ACT_GROUP = 2  # PSD 顶层：0 背景、1 幕布、2 起是十个地图组
FEATHER = 70
OUTER_GATE = "shared/outer_gate"

# 每幕：(PSD 图层序号, 图层名, 妈妈后面 middle / 前面 front, 用途)。层级 = 序号，跟着 PSD。
#   "名字"           → 固定布景
#   {"piece": id}    → 整层是一块可摆零件
#   {"split": {id: 连通块序号（从左到右，0 起）}} → 一层拆成几块可摆零件
#   {"frame": 名字}  → 第 6–9 幕要玩家套上的那层门窗（第 5 幕的给第 6 幕开场垫着）
ACTS = {
    1: [(1, "背景", "middle", "far_mountains"), (2, "远景-水", "middle", "far_water"),
        (3, "鱼1", "middle", "small_fish"), (4, "船", "middle", {"piece": "a1_boat"}),
        (6, "近景-水面", "front", "near_water"),
        (7, "鱼2", "front", {"split": {"a1_fish_1": 0, "a1_fish_2": 1}}),
        (8, "前景-水面", "front", "front_water")],
    2: [(1, "中景", "middle", "bridge_path"), (2, "背景", "middle", {"piece": "a2_cloud"}),
        (4, "前景", "front", {"split": {"a2_rock_left": 0, "a2_rock_right": 1}})],
    3: [(1, "远景-树", "middle", {"piece": "a3_tree"}),
        (2, "远景-太湖石", "middle", {"split": {"a3_rock_small": 0, "a3_rock_tall": 1}}),
        (3, "远景-桥", "middle", {"piece": "a3_bridge_far"}),
        (4, "爸爸", "middle", {"piece": "a3_dad"}),
        (6, "近景-桥", "front", {"piece": "a3_bridge_near"}),
        (7, "前景", "front", {"split": {"a3_rocks_left": 0, "a3_arch": 1, "a3_rocks_right": 2}})],
    4: [(1, "背景", "middle", "garden"), (2, "远景-桥", "middle", "far_bridge"),
        (3, "近景", "front", "near_garden"), (4, "前景", "front", {"piece": "a4_gate"})],
    5: [(1, "远景-墙", "middle", "far_wall"), (2, "远景-建筑", "middle", "buildings"),
        (3, "中景-桥", "middle", "mid_bridge"), (5, "近景", "front", {"frame": "inner_gate"}),
        (6, "前景", "front", "outer_gate")],
    6: [(2, "远景-墙", "middle", "far_wall"), (3, "远景-建筑", "middle", "buildings"),
        (5, "前景-亭子", "front", "pavilion"), (6, "近景-植物", "front", "plants"),
        (7, "前景-门框", "front", {"frame": "frame"}), (8, "前景-新增门框", "front", "outer_gate")],
    7: [(1, "远景", "middle", "far_view"), (3, "中景", "front", "pavilion"),
        (4, "近景-门框", "front", {"frame": "frame"}), (5, "前景", "front", "outer_gate")],
    8: [(0, "远景", "middle", "far_view"), (2, "近景", "front", {"frame": "frame"}),
        (3, "前景", "front", "outer_gate")],
    9: [(0, "远景", "middle", "far_view"), (2, "中景-桌子", "front", "table"),
        (3, "近景-门框", "front", {"frame": "frame"}), (4, "前景", "front", "outer_gate")],
    10: [(0, "远景", "middle", "room"), (1, "中景-椅子", "middle", "chair"),
         (3, "近景-门框", "front", "frame"), (4, "前景", "front", "outer_gate")],
}
# 人物：文件名 → (幕, 图层序号, 图层名)。
CHARACTERS = {"mom1": (1, 5, "妈妈"), "mom2": (5, 4, "妈妈"), "mom2_small": (6, 4, "妈妈"), "dad": (4, 6, "爸爸")}


def full_canvas(layer):
    canvas = np.zeros((CANVAS[1], CANVAS[0], 4), np.uint8)
    pixels = np.asarray(layer.topil().convert("RGBA")).copy()
    if layer.opacity < 255:
        pixels[:, :, 3] = np.round(pixels[:, :, 3] * (layer.opacity / 255.0)).astype(np.uint8)
    x0, y0, x1, y1 = layer.bbox
    if x0 < 0 or y0 < 0 or x1 > CANVAS[0] or y1 > CANVAS[1]:
        raise SystemExit("图层超出画布：%s %s" % (layer.name, layer.bbox))
    canvas[y0:y1, x0:x1] = pixels
    canvas[canvas[:, :, 3] == 0] = 0
    return canvas


def crop_rect(rgba):
    ys, xs = np.nonzero(rgba[:, :, 3])
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def write(rgba, name):
    """裁到实际大小存盘；返回清单条目。"""
    x0, y0, x1, y1 = crop_rect(rgba)
    path = os.path.join(OUT, name + ".png")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    Image.fromarray(rgba[y0:y1, x0:x1]).save(path, optimize=True)
    return {"path": RES + name + ".png", "rect": [x0, y0, x1 - x0, y1 - y0]}


def split(rgba, count):
    """按大连通块（面积最大的 count 个，从左到右）把每个非透明像素分给最近的一块。"""
    lab, n = ndimage.label(rgba[:, :, 3] > 40)
    sizes = ndimage.sum(rgba[:, :, 3] > 40, lab, range(1, n + 1))
    keep = [int(i) + 1 for i in np.argsort(sizes)[::-1][:count]]
    keep.sort(key=lambda label: np.nonzero(lab == label)[1].min())
    owner = np.where(np.isin(lab, keep), lab, 0)
    near = ndimage.distance_transform_edt(owner == 0, return_distances=False, return_indices=True)
    owner = owner[near[0], near[1]]
    return [np.where((owner == label)[:, :, None], rgba, 0).astype(np.uint8) for label in keep]


def soften(rgba):
    """被画布边切断的那几侧渐隐；没有被切断就返回 None。"""
    alpha = rgba[:, :, 3]
    x0, y0, x1, y1 = crop_rect(rgba)
    ramp_x, ramp_y = np.ones(CANVAS[0]), np.ones(CANVAS[1])
    nx, ny = min(FEATHER, (x1 - x0) // 3), min(FEATHER, (y1 - y0) // 3)
    cut = lambda edge: (edge > 100).sum() > 25
    sides = [cut(alpha[:, 0]), cut(alpha[:, -1]), cut(alpha[0]), cut(alpha[-1])]
    if not any(sides):
        return None
    if sides[0]:
        ramp_x[:nx] = np.linspace(0.0, 1.0, nx)
    if sides[1]:
        ramp_x[-nx:] = np.linspace(1.0, 0.0, nx)
    if sides[2]:
        ramp_y[:ny] = np.linspace(0.0, 1.0, ny)
    if sides[3]:
        ramp_y[-ny:] = np.linspace(1.0, 0.0, ny)
    out = rgba.copy()
    out[:, :, 3] = (alpha * np.outer(ramp_y, ramp_x)).astype(np.uint8)
    return out


def main():
    groups = [list(g) for g in list(PSDImage.open(sys.argv[1]))[FIRST_ACT_GROUP:]]
    if len(groups) != 10:
        raise SystemExit("PSD 应有十个地图组，实际 %d" % len(groups))

    def layer(act, index, name):
        found = groups[act - 1][index]
        if found.name != name:
            raise SystemExit("第 %d 幕第 %d 层应是「%s」，实际「%s」" % (act, index, name, found.name))
        return full_canvas(found)

    manifest = {"canvas": list(CANVAS), "curtain": write(layer(1, 0, "幕布"), "curtain"),
                "characters": {}, "acts": {}, "pieces": {}}
    for name, source in CHARACTERS.items():
        manifest["characters"][name] = write(layer(*source), "characters/" + name)
    gate = layer(4, 4, "前景")
    gate_entry = write(gate, OUTER_GATE)

    for act, specs in ACTS.items():
        folder = "act%02d/" % act
        layers = []
        frame = None
        for index, name, plane, use in specs:
            rgba = layer(act, index, name)
            z = {"plane": plane, "order": index}
            if use == "outer_gate":
                if not np.array_equal(rgba, gate):
                    raise SystemExit("第 %d 幕的外层门和第 4 幕不一样，不能共用" % act)
                layers.append({**gate_entry, **z})
            elif isinstance(use, str):
                layers.append({**write(rgba, folder + use), **z})
            elif "frame" in use:
                frame = {**write(rgba, folder + use["frame"]), **z}
            elif use.get("piece") == "a4_gate":
                manifest["pieces"]["a4_gate"] = {**gate_entry, **z}
            else:
                parts = {use["piece"]: rgba} if "piece" in use else dict(
                    zip(use["split"], split(rgba, len(use["split"]))))
                if not np.array_equal(sum(p.astype(int) for p in parts.values()), rgba):
                    raise SystemExit("第 %d 幕「%s」拆开后拼不回原图" % (act, name))
                for piece_id, part in parts.items():
                    entry = {**write(part, folder + piece_id), **z}
                    soft = None if piece_id == "a1_boat" else soften(part)
                    if soft is not None:
                        # 渐隐后最外一圈会变透明，裁剪框仍用原来的，位置才对得上。
                        x0, y0, x1, y1 = crop_rect(part)
                        os.makedirs(os.path.join(OUT, folder + "soft"), exist_ok=True)
                        Image.fromarray(soft[y0:y1, x0:x1]).save(
                            os.path.join(OUT, folder + "soft", piece_id + ".png"), optimize=True)
                        entry["source"] = entry["path"]
                        entry["path"] = RES + folder + "soft/" + piece_id + ".png"
                    manifest["pieces"][piece_id] = entry
        manifest["acts"][str(act)] = {"layers": layers}
        if frame is not None:
            manifest["acts"][str(act)]["frame"] = frame

    # 第五幕的灰衣零件就是灰衣妈妈那张。
    manifest["pieces"]["a5_dress"] = {**manifest["characters"]["mom2"], "plane": "front", "order": 5}
    with open(os.path.join(OUT, "manifest.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1)
        f.write("\n")
    for piece_id, entry in manifest["pieces"].items():
        print(piece_id, entry["rect"], "soft" if "source" in entry else "")


if __name__ == "__main__":
    main()
