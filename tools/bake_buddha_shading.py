"""烘焙游廊河段两颗远景佛头的立体光影图（2026-12-18）。

原画 far_buddha_head.png 不动。这里按两颗头的轮廓和五官位置估一个"高度"：
  · 轮廓往里鼓成圆顶（贴图上沿是被切掉的，不算边）；
  · 眉弓、眼窝（凹）、眼睑、鼻梁、鼻头（小鼻子，不做鼻翼）、人中（凹）、嘴唇、脸颊、下巴、耳朵……
    各用一个椭圆高斯叠上去或挖下去。
再由高度算出法线和凹处遮蔽，写进 far_buddha_head_shade.png（和原画同尺寸、同位置）：
  R、G = 法线 x、y（0.5 为正对镜头），B = 凹处遮蔽（1 = 不遮），A = 高度（0..1）。
游戏里由 hallway_buddha_light.gdshader 用它打柔光、算软阴影。

用法：python tools/bake_buddha_shading.py [--preview 输出目录]
五官位置是照原画量的，换画就要重新量。
"""
import argparse
import math
import os

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets/art/backgrounds/hallway_chase/far_buddha_head.png")
OUT = os.path.join(ROOT, "assets/art/backgrounds/hallway_chase/far_buddha_head_shade.png")

# 高度换算：A 通道的 1.0 = 多少像素高。着色器里的 height_scale 要和它一致。
HEIGHT_MAX = 320.0
DOME_RADIUS = 280.0
DOME_HEIGHT = 230.0

# 每颗头：贴图上的横向范围，和五官（头内局部坐标）：
# (cx, cy, rx, ry, 高度, 旋转角度°)，高度为负 = 凹下去。
HEADS = [
    {
        "x0": 0, "x1": 1131,
        "features": [
            (330, 330, 170, 150, 40, 0), (760, 340, 170, 150, 40, 0),     # 脸颊
            (550, 500, 150, 110, 45, 0),                                    # 下巴
            (300, 95, 200, 45, 35, -8), (790, 110, 200, 45, 35, 8),        # 眉弓
            (300, 158, 150, 55, -45, -8), (790, 178, 150, 55, -45, 8),     # 眼窝
            (300, 150, 120, 30, 25, -8), (790, 170, 120, 30, 25, 8),       # 上眼睑
            (530, 240, 45, 110, 45, 0),                                     # 鼻梁
            (535, 330, 55, 40, 45, 0),                                      # 鼻头
            (535, 382, 60, 22, -12, 0),                                     # 人中
            (540, 440, 90, 30, 10, 0),                                      # 唇部
            (540, 60, 110, 60, 30, 0),                                      # 额饰
            (80, 150, 70, 110, 40, 0), (1010, 210, 70, 110, 40, 0),        # 耳
            (95, 170, 30, 60, -25, 0), (1000, 220, 30, 60, -25, 0),        # 耳窝
            (930, 30, 90, 60, 40, 0), (1060, 20, 80, 50, 35, 0),           # 螺发
            (180, 10, 80, 40, 25, 0),
        ],
    },
    {
        "x0": 1265, "x1": 2679,
        "features": [
            (540, 90, 230, 45, 35, -12),                                    # 眉弓
            (560, 190, 200, 70, -45, -12),                                  # 眼窝
            (560, 160, 170, 40, 30, -12),                                   # 上眼睑
            (700, 300, 150, 60, 20, 0),                                     # 颧骨
            (890, 190, 140, 60, 40, 30),                                    # 鼻梁
            (1000, 255, 55, 45, 60, 0),                                     # 鼻头
            (1010, 320, 60, 25, -25, 0),                                    # 人中
            (1110, 370, 100, 35, 30, -15), (1110, 440, 100, 40, 35, -15),  # 上下唇
            (1105, 410, 100, 12, -20, -15),                                 # 唇缝
            (1010, 430, 30, 30, -10, 0),                                    # 嘴角
            (820, 400, 200, 140, 45, 0),                                    # 脸颊
            (1150, 540, 140, 90, 45, 0),                                    # 下巴
            (330, 360, 110, 90, 35, 0), (330, 370, 50, 40, -25, 0),        # 耳、耳窝
        ],
    },
]


def gaussian(shape, cx, cy, rx, ry, amp, angle):
    h, w = shape
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    a = math.radians(angle)
    u = (x - cx) * math.cos(a) + (y - cy) * math.sin(a)
    v = -(x - cx) * math.sin(a) + (y - cy) * math.cos(a)
    return amp * np.exp(-((u / rx) ** 2 + (v / ry) ** 2))


def bake_head(alpha, head):
    a = alpha[:, head["x0"]:head["x1"]]
    mask = a > 0.5
    # 上沿是被画框切掉的，不算轮廓：往上补一截再算到边的距离。
    pad = 400
    padded = np.vstack([np.repeat(mask[:1], pad, axis=0), mask])
    # 到边距离在中轴线上有折痕，先抹平再做圆顶，不然脸上会出现放射状的棱。
    dist = ndimage.gaussian_filter(ndimage.distance_transform_edt(padded), 18.0)[pad:]
    t = np.clip(dist / DOME_RADIUS, 0.0, 1.0)
    height = DOME_HEIGHT * np.sqrt(1.0 - (1.0 - t) ** 2)
    for f in head["features"]:
        height += gaussian(a.shape, *f)
    height = ndimage.gaussian_filter(height, 10.0)
    height = np.where(mask, np.maximum(height, 0.0), 0.0)
    return height, mask


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", default="")
    args = ap.parse_args()
    src = np.asarray(Image.open(SRC).convert("RGBA")).astype(np.float32) / 255.0
    alpha = src[:, :, 3]
    H, W = alpha.shape
    height = np.zeros((H, W), np.float32)
    mask = np.zeros((H, W), bool)
    for head in HEADS:
        hh, mm = bake_head(alpha, head)
        height[:, head["x0"]:head["x1"]] = hh
        mask[:, head["x0"]:head["x1"]] = mm
    gy, gx = np.gradient(height)
    n = np.dstack([-gx, -gy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    cavity = np.clip((ndimage.gaussian_filter(height, 40.0) - height) / 30.0, 0.0, 1.0)
    ao = 1.0 - cavity
    out = np.zeros((H, W, 4), np.float32)
    out[:, :, 0] = n[:, :, 0] * 0.5 + 0.5
    out[:, :, 1] = n[:, :, 1] * 0.5 + 0.5
    out[:, :, 2] = ao
    out[:, :, 3] = np.clip(height / HEIGHT_MAX, 0.0, 1.0)
    out[~mask] = (0.5, 0.5, 1.0, 0.0)
    Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA").save(OUT)
    print("wrote", OUT, "max height", float(height.max()))
    if args.preview:
        L = np.array([0.75, -0.5, 0.55]); L /= np.linalg.norm(L)
        diff = np.clip((n @ L + 0.35) / 1.35, 0, 1) ** 1.3
        shade = diff * (0.55 + 0.45 * ao)
        img = np.dstack([shade] * 3)
        img[~mask] = 1.0
        Image.fromarray((img * 255).astype(np.uint8)).save(os.path.join(args.preview, "shade_preview.png"))


if __name__ == "__main__":
    main()
