"""生成游廊追逐关（hallway_chase）的美术参考图：地形、机关位置、镜头可视范围。

数值抄自 scenes/levels/hallway_chase.gd 与 scripts/components/river_crossing.gd
的当前灰盒默认值；关卡数值调整后要同步改这里，再重新运行：
    python docs/art_handoff/gen_hallway_chase_ref.py
输出：同目录下 hallway_chase_ref_full.png（原稿 1:1）和 hallway_chase_ref_overview.png。
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

OUT_DIR = Path(__file__).resolve().parent

# --- 关卡数值（世界坐标） ------------------------------------------------------
V = 300.0                 # player.move_speed（本关覆盖值）
SPAWN_X = 150.0
A_LEFT = SPAWN_X + 3.0 * V
A_RIGHT = A_LEFT + 1.0 * V
B_LEFT = A_RIGHT + 6.0 * V
STONE_W = 2.2 * V
REST_W = 1.0 * V
B_RIGHT = B_LEFT + STONE_W * 2 + REST_W
WINDOW_X = B_RIGHT + 5.0 * V
LENGTH = WINDOW_X + 260.0
FLOOR_Y = 588.0
TERRAIN_PTS = [
    (-400.0, -70.0),
    (SPAWN_X + 0.9 * V, -70.0),
    (SPAWN_X + 1.5 * V, -130.0),
    (SPAWN_X + 1.8 * V, -130.0),
    (SPAWN_X + 2.4 * V, -70.0),
    (A_RIGHT + 0.4 * V, -70.0),
    (A_RIGHT + 1.1 * V, -20.0),
    (A_RIGHT + 1.8 * V, -110.0),
    (A_RIGHT + 2.5 * V, -20.0),
    (A_RIGHT + 3.2 * V, -100.0),
    (A_RIGHT + 4.2 * V, 0.0),
    (B_RIGHT + 0.6 * V, 0.0),
    (B_RIGHT + 1.5 * V, -80.0),
    (B_RIGHT + 1.9 * V, -80.0),
    (B_RIGHT + 2.8 * V, -160.0),
    (LENGTH + 400.0, -160.0),
]
WATER_SURFACE = FLOOR_Y + 26.0
WATER_BOTTOM = WATER_SURFACE + 170.0
CARVING_H = 170.0
GATE_ZONE_H = 150.0
GATE_RAISE_H = 360.0
CAM_Y = 324.0
WORLD_H = 648.0
CHASE_ZOOM = 0.88
PLAYER_H = 222.0          # 灰盒碰撞高，用作人物比例参考
GHOST_H = 160.0

SEGMENTS = [
    ("入口", 0.0, SPAWN_X + 0.9 * V),
    ("廊亭", SPAWN_X + 0.9 * V, SPAWN_X + 2.4 * V),
    ("门洞（陷阱一）", SPAWN_X + 2.4 * V, A_RIGHT + 0.4 * V),
    ("波形廊", A_RIGHT + 0.4 * V, A_RIGHT + 4.2 * V),
    ("水廊低谷（陷阱二）", A_RIGHT + 4.2 * V, B_RIGHT + 0.6 * V),
    ("爬山廊", B_RIGHT + 0.6 * V, B_RIGHT + 2.8 * V),
    ("高台花窗", B_RIGHT + 2.8 * V, LENGTH),
]

# --- 原稿换算 ---------------------------------------------------------------
SCALE = 0.6               # 原稿 1080 高 → 世界 648 高
BLEED_X = 1000            # 原稿 px
BLEED_Y = 80
W = int(LENGTH / SCALE) + BLEED_X * 2
H = 1080 + BLEED_Y * 2


def sx(x: float) -> float:
    return x / SCALE + BLEED_X


def sy(y: float) -> float:
    return y / SCALE + BLEED_Y


def floor_y(x: float) -> float:
    pts = TERRAIN_PTS
    if x <= pts[0][0]:
        return FLOOR_Y + pts[0][1]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x <= x1:
            t = max(0.0, min(1.0, (x - x0) / max(x1 - x0, 0.001)))
            return FLOOR_Y + y0 + (y1 - y0) * t * t * (3 - 2 * t)
    return FLOOR_Y + pts[-1][1]


def font(size: int) -> ImageFont.FreeTypeFont:
    for name in ("msyh.ttc", "simhei.ttf", "simsun.ttc"):
        try:
            return ImageFont.truetype(f"C:/Windows/Fonts/{name}", size)
        except OSError:
            continue
    return ImageFont.load_default()


def dashed_hline(d: ImageDraw.ImageDraw, y: float, x0: float, x1: float, color, width=3, dash=40):
    x = x0
    while x < x1:
        d.line([(x, y), (min(x + dash, x1), y)], fill=color, width=width)
        x += dash * 2


def profile(x0: float, x1: float, step: float = 8.0):
    out, x = [], x0
    while x < x1:
        out.append((sx(x), sy(floor_y(x))))
        x += step
    out.append((sx(x1), sy(floor_y(x1))))
    return out


def main() -> None:
    img = Image.new("RGB", (W, H), (246, 243, 236))
    d = ImageDraw.Draw(img)
    f_big, f_mid, f_small = font(44), font(30), font(22)

    # 画布出血区
    bleed = (225, 220, 210)
    d.rectangle([0, 0, W, sy(0)], fill=bleed)
    d.rectangle([0, sy(WORLD_H), W, H], fill=bleed)
    d.rectangle([0, 0, sx(0), H], fill=bleed)
    d.rectangle([sx(LENGTH), 0, W, H], fill=bleed)

    # 段落色带
    seg_colors = [(236, 226, 214), (228, 234, 222), (240, 222, 218), (226, 230, 240),
                  (220, 234, 238), (236, 232, 216), (234, 222, 236)]
    for (name, x0, x1), c in zip(SEGMENTS, seg_colors):
        d.rectangle([sx(x0), sy(0), sx(x1), sy(WORLD_H)], fill=c)
        d.text((sx(x0) + 16, sy(0) + 14), name, font=f_big, fill=(60, 50, 45))
        d.text((sx(x0) + 16, sy(0) + 66),
               f"原稿横坐标 {int(x0 / SCALE)}–{int(x1 / SCALE)}", font=f_small, fill=(90, 80, 70))

    # 1 旅行秒刻度（= 立柱间距）
    x = 0.0
    while x <= LENGTH:
        d.line([(sx(x), sy(0) + 100), (sx(x), sy(WORLD_H))], fill=(200, 194, 184), width=1)
        d.text((sx(x) + 4, sy(WORLD_H) - 30), str(int(x / SCALE)), font=f_small, fill=(130, 120, 110))
        x += V

    # 镜头可视范围：平时 / 追逐拉远
    vis_half = WORLD_H / CHASE_ZOOM / 2
    d.line([(0, sy(0)), (W, sy(0))], fill=(70, 110, 170), width=3)
    d.line([(0, sy(WORLD_H)), (W, sy(WORLD_H))], fill=(70, 110, 170), width=3)
    dashed_hline(d, sy(CAM_Y - vis_half), 0, W, (200, 80, 60))
    dashed_hline(d, sy(CAM_Y + vis_half), 0, W, (200, 80, 60))
    # 墙面腰线（地面上方 220–236）与墙柱（每 1 旅行秒）
    wall = (150, 135, 120)
    dado = profile(0, LENGTH)
    d.line([(p[0], p[1] - 228 / SCALE) for p in dado], fill=wall, width=4)
    x = SPAWN_X + V
    while x < LENGTH - 120:
        d.rectangle([sx(x - 22), sy(-96), sx(x + 22), sy(floor_y(x))], outline=wall, width=2)
        x += V

    # 地面（河那段断开）
    ground = (120, 105, 92)
    for x0, x1 in ((-400.0, B_LEFT), (B_RIGHT, LENGTH + BLEED_X * SCALE)):
        top = profile(max(x0, -BLEED_X * SCALE), min(x1, LENGTH + BLEED_X * SCALE))
        d.polygon(top + [(top[-1][0], H), (top[0][0], H)], fill=ground)
        # 栏杆：地面上方 84–96，柱子每 0.5 旅行秒
        d.line([(p[0], p[1] - 90 / SCALE) for p in top], fill=(90, 50, 40), width=5)
    for x0, x1 in ((0.0, B_LEFT), (B_RIGHT, LENGTH)):
        px = x0 + 20
        while px < x1 - 10:
            d.line([(sx(px), sy(floor_y(px))), (sx(px), sy(floor_y(px) - 104))], fill=(90, 50, 40), width=4)
            px += V * 0.5

    # 河
    # 水深 170 已超出画布下缘，水面一直画到底
    d.rectangle([sx(B_LEFT), sy(WATER_SURFACE), sx(B_RIGHT), min(sy(WATER_BOTTOM), H)], fill=(70, 100, 140))
    stones = [("画石一（仅神之力下）", B_LEFT, B_LEFT + STONE_W, (150, 110, 190), True),
              ("歇脚石墩（照见后常驻）", B_LEFT + STONE_W, B_LEFT + STONE_W + REST_W, (95, 95, 105), False),
              ("画石二（仅神之力下）", B_LEFT + STONE_W + REST_W, B_RIGHT, (150, 110, 190), True)]
    for label, x0, x1, c, dashed in stones:
        box = [sx(x0) + 6, sy(FLOOR_Y), sx(x1) - 6, sy(FLOOR_Y + 34)]
        if dashed:
            d.rectangle(box, outline=c, width=5)
        else:
            d.rectangle(box, fill=c)
        d.text((sx(x0) + 14, sy(WATER_SURFACE) + 40), label, font=f_mid, fill=(240, 240, 250))
        d.text((sx(x0) + 14, sy(WATER_SURFACE) + 80),
               f"原稿横坐标 {int(x0 / SCALE)}–{int(x1 / SCALE)}", font=f_small, fill=(220, 225, 240))
    cx = (B_LEFT + STONE_W + REST_W / 2)
    cy = FLOOR_Y - CARVING_H
    r = 34
    d.ellipse([sx(cx) - r, sy(cy) - r, sx(cx) + r, sy(cy) + r], outline=(190, 120, 40), width=5)
    d.text((sx(cx) + r + 10, sy(cy) - 18), "山鸟刻记（仅神之力下显出）", font=f_mid, fill=(170, 100, 30))

    # 陷阱 A 石闸
    gy = floor_y((A_LEFT + A_RIGHT) / 2)
    d.rectangle([sx(A_LEFT), sy(gy - GATE_ZONE_H), sx(A_RIGHT), sy(gy)], fill=(170, 80, 70))
    d.rectangle([sx(A_LEFT), sy(gy - GATE_ZONE_H - GATE_RAISE_H), sx(A_RIGHT), sy(gy - GATE_ZONE_H)],
                outline=(170, 80, 70), width=4)
    d.text((sx(A_LEFT) + 12, sy(gy - GATE_ZONE_H) + 10), "匾额（落下）", font=f_mid, fill=(255, 240, 235))
    d.text((sx(A_LEFT) + 12, sy(gy - GATE_ZONE_H - GATE_RAISE_H) + 10), "升起时的位置",
           font=f_small, fill=(170, 80, 70))

    # 左端锁门、右端墙、花窗
    for x, label in ((40.0, "锁死的门"), (LENGTH, "右端墙")):
        fy = floor_y(x)
        d.rectangle([sx(x - 30), sy(fy - 380), sx(x + 30), sy(fy)], fill=(90, 55, 45))
        d.text((sx(x) + 44, sy(fy - 380) + 10), label, font=f_mid, fill=(90, 55, 45))
    fy = floor_y(WINDOW_X)
    d.rectangle([sx(WINDOW_X - 45), sy(fy - 310), sx(WINDOW_X + 45), sy(fy - 110)],
                fill=(110, 130, 175))
    d.text((sx(WINDOW_X) - 160, sy(fy - 310) - 44), "花窗：家丁冒出处", font=f_mid, fill=(60, 80, 130))

    # 人物比例参考
    def figure(x: float, h: float, w: float, color, label: str) -> None:
        fy2 = floor_y(x)
        d.rectangle([sx(x - w / 2), sy(fy2 - h), sx(x + w / 2), sy(fy2)], outline=color, width=4)
        d.text((sx(x) - 60, sy(fy2 - h) - 30), label, font=f_small, fill=color)

    figure(SPAWN_X, PLAYER_H, 60, (40, 120, 200), "丽娘（出生点）")
    figure(WINDOW_X - 300, PLAYER_H, 60, (40, 120, 200), "丽娘")
    figure(WINDOW_X - 60, GHOST_H, 44, (120, 40, 140), "家丁")

    # 标注最后画，加底框，免得被地面盖住
    def tag(x: float, y: float, text: str, color) -> None:
        box = d.textbbox((x, y), text, font=f_small)
        d.rectangle([box[0] - 6, box[1] - 4, box[2] + 6, box[3] + 4], fill=(250, 248, 242))
        d.text((x, y), text, font=f_small, fill=color)

    tag(20, sy(0) + 8, "平时画面上缘（原稿纵坐标 0）", (70, 110, 170))
    tag(20, sy(CAM_Y - vis_half) + 8, "追逐拉远 0.88 时的上缘（红虚线，原稿纵坐标约 -73）", (200, 80, 60))
    tag(20, sy(WORLD_H) - 40, "平时画面下缘（原稿纵坐标 1080）", (70, 110, 170))
    tag(20, sy(CAM_Y + vis_half) - 40, "追逐拉远时的下缘（红虚线，原稿纵坐标约 1153）", (200, 80, 60))
    tag(sx(0) + 16, H - 44,
        "世界 → 原稿：×(1/0.6)。灰色外框是出血区（左右各 1000、上下各 80）。"
        "竖细线每隔 1 秒跑动距离（原稿 500 像素），底部数字是原稿横坐标。"
        "人物框是灰盒碰撞尺寸，仅作比例参考。浅色竖框是灰盒墙柱，深色细线是栏杆。", (70, 60, 55))

    full = OUT_DIR / "hallway_chase_ref_full.png"
    img.save(full, optimize=True)
    ov = img.resize((W // 4, H // 4), Image.LANCZOS)
    ov.save(OUT_DIR / "hallway_chase_ref_overview.png", optimize=True)
    print(full, img.size, ov.size)


if __name__ == "__main__":
    main()
