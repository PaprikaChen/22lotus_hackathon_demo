"""从 interior_02 的现有十幕素材里切出拼贴原型要用的皮影零件（测试用，粗切）。

只读 assets/art/backgrounds/drama/ 下的原图，绝不改它们；输出全部写进
tests/shadow_play_collage/art/：
  - 每块零件一张裁好的 PNG（只含该零件的像素，其余透明）；
  - 去掉零件之后的底图（只有被切过的层才生成）；
  - manifest.json：零件在 1920×972 画布上的裁剪框、底图路径。

切法：按 alpha 连通块（与 pieces_overview 图上的编号一致：同层内按左→右、
上→下排序，面积 > 4000，排除铺满全屏的块）。第一幕的鱼和浪粘在一起，
改按"深色 + 闭运算 + 填洞"粗抠。等美术交正式拆分素材后，整套可以废弃。

用法（在仓库根目录）：python -I tests/shadow_play_collage/tools/extract_pieces.py
依赖：Pillow、numpy、scipy。
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SRC = os.path.join(ROOT, "assets", "art", "backgrounds", "drama")
OUT = os.path.join(ROOT, "tests", "shadow_play_collage", "art")
RES_OUT = "res://tests/shadow_play_collage/art/"

# 每幕：层 → {零件 id: [连通块编号(1 起)...]}。没列出的块留在底图里。
# drop_layer=True：这一层的块全部被切走，底图不再需要。
SPEC = {
    2: {"middle": {"a2_cloud": [1]}, "front": {"a2_rock_left": [1], "a2_rock_right": [2]}},
    3: {
        "middle": {"a3_tree": [1], "a3_rock_small": [2], "a3_bridge": [3], "a3_dad": [4],
                   "a3_rock_tall": [5]},
        "front": {"a3_rocks_left": [1], "a3_arch": [2], "a3_rocks_right": [3]},
    },
    4: {"front": {"a4_gate": [1, 4]}},
}


def load(name):
    return np.array(Image.open(os.path.join(SRC, name + ".png")).convert("RGBA"))


def components(rgba):
    lab, _ = ndimage.label(rgba[:, :, 3] > 40)
    objs = []
    for i, sl in enumerate(ndimage.find_objects(lab)):
        mask = lab[sl] == i + 1
        w, h = sl[1].stop - sl[1].start, sl[0].stop - sl[0].start
        if mask.sum() > 4000 and not (w > 1800 and h > 900):
            objs.append((sl[1].start, sl[0].start, i + 1))
    objs.sort()
    return lab, [label for _, _, label in objs]


FEATHER = 70


def save_piece(rgba, mask, piece_id, manifest, layer, feather=True):
    ys, xs = np.nonzero(mask)
    x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
    crop = rgba[y0:y1, x0:x1].copy()
    crop[:, :, 3] = np.where(mask[y0:y1, x0:x1], crop[:, :, 3], 0)
    if feather:
        # 原图里很多布景（树冠、大石、云）伸出画布外，裁出来是一条直边；
        # 挪到台中间会显出方框。贴着画布边的那一侧做一段渐隐（原型凑合用）。
        h, w = crop.shape[:2]
        ramp_x = np.ones(w)
        ramp_y = np.ones(h)
        n = min(FEATHER, w // 3)
        if x0 == 0:
            ramp_x[:n] *= np.linspace(0.0, 1.0, n)
        if x1 == rgba.shape[1]:
            ramp_x[-n:] *= np.linspace(1.0, 0.0, n)
        n = min(FEATHER, h // 3)
        if y0 == 0:
            ramp_y[:n] *= np.linspace(0.0, 1.0, n)
        if y1 == rgba.shape[0]:
            ramp_y[-n:] *= np.linspace(1.0, 0.0, n)
        crop[:, :, 3] = (crop[:, :, 3] * np.outer(ramp_y, ramp_x)).astype(np.uint8)
    Image.fromarray(crop).save(os.path.join(OUT, piece_id + ".png"))
    manifest["pieces"][piece_id] = {
        "path": RES_OUT + piece_id + ".png", "layer": layer,
        "rect": [int(x0), int(y0), int(x1 - x0), int(y1 - y0)],
    }


def save_base(rgba, removed, name, manifest):
    base = rgba.copy()
    base[:, :, 3] = np.where(removed, 0, base[:, :, 3])
    # 剩下的只是零星碎点（< 1% 画布）就当这一层已经被切空。
    if (base[:, :, 3] > 40).sum() > base.shape[0] * base.shape[1] // 100:
        Image.fromarray(base).save(os.path.join(OUT, name + ".png"))
        manifest["bases"][name] = RES_OUT + name + ".png"
    else:
        manifest["bases"][name] = ""


def main():
    os.makedirs(OUT, exist_ok=True)
    manifest = {"canvas": [1920, 972], "pieces": {}, "bases": {}}

    for act, layers in SPEC.items():
        for layer, pieces in layers.items():
            rgba = load("py_%02d_%s" % (act, layer))
            lab, order = components(rgba)
            removed = np.zeros(lab.shape, bool)
            for piece_id, indices in pieces.items():
                mask = np.isin(lab, [order[i - 1] for i in indices])
                # 连通块阈值是 alpha>40，边缘的半透明晕要一起带走，否则底图留白边。
                mask = ndimage.binary_dilation(mask, iterations=4) & (rgba[:, :, 3] > 0)
                # 月洞门永远吸附回原位，边缘和画布对齐，不需要渐隐。
                save_piece(rgba, mask, piece_id, manifest, layer, feather=piece_id != "a4_gate")
                removed |= mask
            save_base(rgba, removed, "act%02d_%s" % (act, layer), manifest)

    # 第一幕：鱼按深色粗抠（鱼身 RGB≈0、alpha≈170；浪 RGB≈97、alpha≈90；
    # 鱼身里的白线靠闭运算 + 填洞补回）。
    front = load("py_01_front")
    lum = front[:, :, :3].astype(float) @ np.array([0.3, 0.59, 0.11])
    dark = (front[:, :, 3] > 120) & (lum < 50)
    fish = ndimage.binary_fill_holes(ndimage.binary_closing(dark, iterations=4))
    lab, count = ndimage.label(fish)
    sizes = ndimage.sum(fish, lab, range(1, count + 1))
    keep = [i + 1 for i, s in enumerate(sizes) if s > 3000]
    keep.sort(key=lambda label: np.nonzero(lab == label)[1].min())
    removed = np.zeros(lab.shape, bool)
    for n, label in enumerate(keep, 1):
        mask = ndimage.binary_dilation(lab == label, iterations=3) & (front[:, :, 3] > 0)
        save_piece(front, mask, "a1_fish_%d" % n, manifest, "front")
        removed |= mask
    save_base(front, removed, "act01_front", manifest)

    # 整张素材里只取非透明部分：船、灰衣（先用 mom2 代替）。
    for src_name, piece_id, layer in (("py_01_boat", "a1_boat", "player"),
                                      ("mom2", "a5_dress", "player")):
        rgba = load(src_name)
        save_piece(rgba, rgba[:, :, 3] > 0, piece_id, manifest, layer)

    with open(os.path.join(OUT, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1)
    for piece_id, data in manifest["pieces"].items():
        print(piece_id, data["rect"])
    print("bases:", manifest["bases"])


if __name__ == "__main__":
    sys.exit(main())
