"""courtyard_02 中间那尊石像的微光图（只读素材，不改原图）。

输入：statues_eyes_open.png（三尊石像的睁眼图，和中景同位置）。
输出：statue_glow.png —— 白色 + 透明度，关卡里用叠加混合画在石像上，颜色和强弱在场景里给。
  · 石像身上：按原画明暗给一点亮，黑线仍然是黑的；
  · 轮廓外：一圈往外化开的柔光。

中间这尊和左右两尊、栏杆画在同一层里，所以轮廓用手描多边形圈出来。
运行后会打印它在场景里的位置（StatuesEyesOpen 的位置 + 偏移 × 0.6）。

用法：python tools/build_courtyard_02_statue_glow.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets/art/sprites/interactables/courtyard_02"
SRC = ART / "statues_eyes_open.png"
OUT = ART / "statue_glow.png"

SCALE = 0.6
SOURCE_POS = (3397.8, 324.6)  # Background/StatuesEyesOpen 在关卡里的位置
PAD = 90  # 轮廓外给柔光留的边（贴图像素）
FILL = 0.42  # 石像身上最亮处的强度
HALO = 0.75  # 轮廓外柔光贴着边处的强度

HEAD = (530, 2, 654, 116)
EARS = [(521, 42, 545, 98), (640, 40, 664, 98)]
BODY = [
    (556, 104), (532, 124), (523, 160), (522, 215), (528, 272), (528, 325),
    (656, 325), (656, 272), (664, 215), (664, 160), (654, 124), (630, 104),
]
LOTUS = [
    (460, 312), (494, 314), (496, 286), (530, 302), (556, 320), (592, 276),
    (626, 318), (650, 300), (681, 280), (684, 312), (721, 312), (706, 350),
    (676, 384), (640, 398), (590, 407), (545, 400), (506, 386), (474, 352),
]


def main() -> None:
    src = Image.open(SRC).convert("RGBA")
    w, h = src.size
    mask = Image.new("L", (w + PAD * 2, h + PAD * 2), 0)
    draw = ImageDraw.Draw(mask)

    def shift(points):
        return [(x + PAD, y + PAD) for x, y in points]

    for box in [HEAD, *EARS]:
        draw.ellipse([box[0] + PAD, box[1] + PAD, box[2] + PAD, box[3] + PAD], fill=255)
    draw.polygon(shift(BODY), fill=255)
    draw.polygon(shift(LOTUS), fill=255)

    canvas = Image.new("RGBA", mask.size, (0, 0, 0, 0))
    canvas.paste(src, (PAD, PAD))
    art = np.asarray(canvas, dtype=np.float32) / 255.0
    lum = (art[..., :3] @ np.array([0.299, 0.587, 0.114], np.float32)) * art[..., 3]

    inside = np.asarray(mask.filter(ImageFilter.GaussianBlur(2.5)), dtype=np.float32) / 255.0
    near = np.asarray(mask.filter(ImageFilter.GaussianBlur(11)), dtype=np.float32) / 255.0
    far = np.asarray(mask.filter(ImageFilter.GaussianBlur(30)), dtype=np.float32) / 255.0
    halo = np.clip(near * 0.55 + far * 0.75, 0.0, 1.0) * HALO
    alpha = inside * lum * FILL + (1.0 - inside) * halo

    x0, x1 = 460 - PAD, 721 + PAD
    box = (x0 + PAD, 0, x1 + PAD, mask.size[1])
    out = np.full((*alpha.shape, 4), 255, np.uint8)
    out[..., 3] = np.clip(alpha * 255.0 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(out, "RGBA").crop(box).save(OUT)
    pos = (SOURCE_POS[0] + x0 * SCALE, SOURCE_POS[1] - PAD * SCALE)
    print(OUT.relative_to(ROOT), "position =", pos, "scale =", SCALE)


if __name__ == "__main__":
    main()
