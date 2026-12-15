# Schematic diagrams for the hallway_chase art handoff doc (placeholder shapes only).
# Outputs: handoff_layers.png, handoff_split.png, handoff_frames.png, handoff_ghost_parts.png
from PIL import Image, ImageDraw, ImageFilter, ImageFont
import math, os

HERE = os.path.dirname(os.path.abspath(__file__))
def font(s, b=False): return ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc" if b else "C:/Windows/Fonts/msyh.ttc", s)
BG = (250, 247, 240); INK = (40, 34, 30); GREY = (120, 112, 104); RED = (186, 52, 40); BLUE = (52, 92, 160)
FIG = (60, 52, 70)

def label(d, xy, t, s=18, col=INK, b=False, anchor="la"):
    d.text(xy, t, fill=col, font=font(s, b), anchor=anchor)

def dashed_rect(d, box, col=GREY, dash=8, w=2):
    x0, y0, x1, y1 = box
    for x in range(int(x0), int(x1), dash * 2):
        d.line([(x, y0), (min(x + dash, x1), y0)], fill=col, width=w); d.line([(x, y1), (min(x + dash, x1), y1)], fill=col, width=w)
    for y in range(int(y0), int(y1), dash * 2):
        d.line([(x0, y), (x0, min(y + dash, y1))], fill=col, width=w); d.line([(x1, y), (x1, min(y + dash, y1))], fill=col, width=w)

def anchor_dot(d, x, y):
    d.ellipse([x - 7, y - 7, x + 7, y + 7], fill=RED)

def arrow(d, a, b, col=INK, w=3):
    d.line([a, b], fill=col, width=w)
    ang = math.atan2(b[1] - a[1], b[0] - a[0])
    for s in (-0.5, 0.5):
        d.line([b, (b[0] - 13 * math.cos(ang + s), b[1] - 13 * math.sin(ang + s))], fill=col, width=w)

def girl(d, x, foot, h, fill=FIG, run=False):
    head = h * 0.13; hy = foot - h + head; top = hy + head * 0.9
    d.polygon([(x - h*.08, top), (x + h*.08, top), (x + h*.18, foot - h*.1), (x - h*.18, foot - h*.1)], fill=fill)
    sp = h * (0.14 if run else 0.05)
    d.line([(x - h*.04, foot - h*.12), (x - sp, foot)], fill=fill, width=max(3, int(h*.035)))
    d.line([(x + h*.04, foot - h*.12), (x + sp, foot)], fill=fill, width=max(3, int(h*.035)))
    d.ellipse([x - head, hy - head, x + head, hy + head], fill=fill)
    d.polygon([(x - head*1.4, hy - head*.3), (x - head*.4, hy - head*.3), (x - head*.7, hy + head*2.4), (x - head*1.3, hy + head*2.4)], fill=fill)

# ------------------------------------------------------------ 1. layers
W, H = 1800, 760
im = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(im)
label(d, (30, 20), "场景分 5 层，每层单独交付", 28, b=True)
layers = [
    ("远景", "0.2–0.4", "夜空、远处屋脊、雾", (178, 186, 200)),
    ("中景", "0.5–0.8", "假山、树、水面、对岸建筑", (170, 178, 160)),
    ("主体", "1.0", "墙面、廊顶、地面；丽娘、家丁、墙上影子在这层", (214, 200, 178)),
    ("近景", "1.0", "栏杆、立柱、挂灯（画在角色前面）", (150, 120, 100)),
    ("前景", "1.1–1.3", "偶尔横过的花枝、帘子、柱影", (90, 74, 66)),
]
for i, (nm, px, what, col) in enumerate(layers):
    x0 = 80 + i * 70; y0 = 90 + i * 112
    d.polygon([(x0, y0), (x0 + 820, y0), (x0 + 880, y0 + 80), (x0 + 60, y0 + 80)], fill=col, outline=INK)
    if nm.startswith("主体"):
        girl(d, x0 + 450, y0 + 74, 64)
    label(d, (1300, y0 + 18), nm, 22, b=True)
    label(d, (1500, y0 + 18), f"视差 {px}", 20, BLUE)
    label(d, (1300, y0 + 50), what, 17, GREY)
arrow(d, (40, 100), (40, 690), GREY)
label(d, (52, 700), "镜头方向：越往下越靠近镜头；视差 = 镜头移动 100 像素 时这层移动多少", 17, GREY)
im.save(os.path.join(HERE, "handoff_layers.png"))

# ------------------------------------------------------------ 2. base vs pieces
W, H = 1800, 890
im = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(im)
label(d, (30, 20), "底图只画连续的大形，其余全部拆成单件", 28, b=True)
# base strip
label(d, (30, 80), "① 底图（长条，可横向接续：挪掉一截后两头仍接得上）", 20, b=True)
bx0, by0, bx1 = 30, 120, 1770
d.rectangle([bx0, by0, bx1, by0 + 40], fill=(110, 90, 80))          # roof base
d.rectangle([bx0, by0 + 40, bx1, by0 + 200], fill=(214, 200, 178))  # wall
d.rectangle([bx0, by0 + 200, bx1, by0 + 260], fill=(90, 78, 70))    # floor
label(d, (bx1 - 10, by0 + 10), "廊顶底色", 15, (240, 230, 220), anchor="ra")
label(d, (bx1 - 10, by0 + 110), "墙面", 15, GREY, anchor="ra")
label(d, (bx1 - 10, by0 + 220), "地面", 15, (240, 230, 220), anchor="ra")
for cx in (600, 1180):
    d.line([(cx, by0 - 6), (cx, by0 + 266)], fill=RED, width=3)
label(d, (890, by0 + 274), "← 可以在任意处截断、拼接 →", 16, RED, anchor="ma")

# pieces
label(d, (30, 430), "② 单件（每件一张透明底图片，裁到最小边框，红点 = 锚点）", 20, b=True)
y_base = 700
def piece(x, w, h, title, kind, draw):
    box = (x, y_base - h, x + w, y_base)
    dashed_rect(d, box)
    draw(box)
    ax = x + w / 2
    anchor_dot(d, ax, box[1] if kind == "hang" else box[3])
    label(d, (ax, y_base + 20), title, 16, anchor="ma")
    label(d, (ax, y_base + 44), "挂件：顶边中点" if kind == "hang" else "落地：底边中点", 13, GREY, anchor="ma")
piece(40, 60, 230, "立柱（模块）", "floor", lambda b: d.rectangle([b[0] + 14, b[1], b[2] - 14, b[3]], fill=(120, 70, 50)))
piece(160, 230, 90, "栏杆平段（模块）", "floor", lambda b: [d.rectangle([b[0], b[1] + 10, b[2], b[1] + 22], fill=(120, 70, 50))] + [d.line([(x, b[1] + 22), (x, b[3])], fill=(120, 70, 50), width=6) for x in range(int(b[0]) + 10, int(b[2]), 36)])
def slope(b):
    d.line([(b[0], b[3] - 10), (b[2], b[1] + 10)], fill=(120, 70, 50), width=12)
    for k in range(6):
        x = b[0] + 15 + k * 38; yt = b[3] - 10 - (x - b[0]) * (b[3] - b[1] - 20) / (b[2] - b[0])
        d.line([(x, yt), (x, b[3])], fill=(120, 70, 50), width=6)
piece(440, 230, 150, "栏杆斜段 ≤30°（模块）", "floor", slope)
piece(720, 260, 60, "瓦檐段（模块）", "hang", lambda b: d.polygon([(b[0], b[3]), (b[2], b[3]), (b[2] - 20, b[1]), (b[0] + 20, b[1])], fill=(80, 70, 70)))
piece(1030, 160, 160, "花窗（单件）", "floor", lambda b: [d.rectangle([b[0] + 10, b[1] + 10, b[2] - 10, b[3] - 10], outline=(100, 60, 40), width=8), d.line([(b[0] + 10, (b[1] + b[3]) / 2), (b[2] - 10, (b[1] + b[3]) / 2)], fill=(100, 60, 40), width=5), d.line([((b[0] + b[2]) / 2, b[1] + 10), ((b[0] + b[2]) / 2, b[3] - 10)], fill=(100, 60, 40), width=5)])
piece(1240, 70, 120, "灯笼（单件）", "hang", lambda b: [d.line([((b[0] + b[2]) / 2, b[1]), ((b[0] + b[2]) / 2, b[1] + 30)], fill=INK, width=3), d.ellipse([b[0] + 6, b[1] + 30, b[2] - 6, b[3]], fill=(190, 60, 40))])
# gate states
label(d, (1380, 470), "机关按状态出图（同一锚点）：", 16, b=True)
PLAQ = (110, 60, 40)
for k, (st, off) in enumerate([("挂着", 0), ("砸下（一套帧）", 70), ("落地", 136)]):
    x = 1380 + k * 132
    dashed_rect(d, (x, 520, x + 118, 700))
    d.rectangle([x + 8, 530 + off, x + 110, 562 + off], fill=PLAQ, outline=(200, 160, 80), width=3)
    if k == 1:
        for j in range(3):
            d.line([(x + 20 + j * 38, 520 + off - 30), (x + 20 + j * 38, 520 + off - 4)], fill=GREY, width=2)
    if k == 2:
        d.line([(x + 40, 668), (x + 58, 682), (x + 52, 694)], fill=INK, width=2)
        for j in range(5):
            d.ellipse([x + 6 + j * 24, 660 - (j % 2) * 10, x + 20 + j * 24, 674 - (j % 2) * 10], fill=(190, 180, 165))
    label(d, (x + 59, 712), st, 14, anchor="ma")
label(d, (1380, 744), "例：匾额。升回去 = 程序倒放；抖动、定住变色由程序做", 14, GREY)

label(d, (30, 800), "③ 程序把单件按坐标摆到底图上 → 以后调布局、缩短某段距离，只需挪或删单件，不用改画", 20, BLUE, b=True)
label(d, (30, 840), "同时交一份分层源文件（每个单件一层，图层名 = 导出的文件名），程序照着摆第一版", 18)
im.save(os.path.join(HERE, "handoff_split.png"))

# ------------------------------------------------------------ 3. frame spec
W, H = 1800, 480
im = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(im)
label(d, (30, 20), "帧动画规格（丽娘；家丁如改逐帧也同此规格）", 28, b=True)
S = 300; x0, y0 = 60, 110
d.rectangle([x0, y0, x0 + S, y0 + S], outline=INK, width=3)
d.line([(x0 + S/2, y0), (x0 + S/2, y0 + S)], fill=BLUE, width=2)
d.line([(x0, y0 + S - 30), (x0 + S, y0 + S - 30)], fill=RED, width=3)
girl(d, x0 + S/2, y0 + S - 30, 220)
arrow(d, (x0 + S/2 + 40, y0 + 40), (x0 + S/2 + 120, y0 + 40), INK)
label(d, (x0 + S/2, y0 - 34), "每帧 512 × 512 像素", 20, b=True, anchor="ma")
label(d, (x0 + S + 20, y0 + 30), "朝右画（朝左由程序镜像）", 18)
label(d, (x0 + S + 20, y0 + S/2), "蓝线：身体水平居中", 18, BLUE)
label(d, (x0 + S + 20, y0 + S - 42), "红线：每帧脚底同一基线", 18, RED)
label(d, (x0 + S + 20, y0 + S + 20), "游戏内缩放 0.5（屏幕上约 256 像素高）", 16, GREY)
# strip
sx = 780; fw = 110
label(d, (sx, 90), "一套动画 = 横排成一条的透明底图片，例：丽娘_奔跑（8 帧）", 18, b=True)
for k in range(8):
    fx = sx + k * (fw + 4)
    d.rectangle([fx, 130, fx + fw, 130 + fw], outline=GREY, width=2)
    d.line([(fx, 130 + fw - 10), (fx + fw, 130 + fw - 10)], fill=RED, width=1)
    girl(d, fx + fw/2, 130 + fw - 10, 84, run=(k % 2 == 0))
    label(d, (fx + fw/2, 130 + fw + 8), str(k + 1), 14, GREY, anchor="ma")
label(d, (sx, 300), "对齐方式参照现有的丽娘走路图", 16, GREY)
im.save(os.path.join(HERE, "handoff_frames.png"))

# ------------------------------------------------------------ 4. ghost parts
W, H = 1800, 900
im = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(im)
label(d, (30, 20), "家丁拆件稿（骨骼动画用；外观待定，下图只示意怎么拆）", 28, b=True)
C = (130, 140, 150)
# assembled
ax, af = 260, 800
d.text((ax, 90), "拼好的完整图（交一张做对照）", fill=INK, font=font(18, True), anchor="ma")
d.polygon([(ax - 60, 330), (ax + 60, 330), (ax + 110, af - 90), (ax - 110, af - 90)], fill=C)          # robe
d.polygon([(ax - 110, af - 90), (ax + 110, af - 90), (ax + 80, af), (ax - 20, af - 40), (ax - 90, af - 10)], fill=(150, 158, 166))
d.ellipse([ax - 50, 210, ax + 50, 310], fill=C)                                                       # head
d.ellipse([ax - 66, 186, ax + 66, 236], fill=(70, 70, 80))                                            # cap
d.line([(ax + 40, 360), (ax + 150, 440), (ax + 250, 450)], fill=C, width=26)                           # near arm
d.line([(ax - 30, 360), (ax - 10, 520)], fill=(110, 118, 126), width=22)                               # far arm
# exploded
ex = 620
d.text((ex + 520, 90), "拆开的部件（每件一个图层，图层名用中文）", fill=INK, font=font(18, True), anchor="ma")
parts = [
    ("帽子 / 头巾", (ex, 140, ex + 160, 220), lambda b: d.ellipse(b, fill=(70, 70, 80))),
    ("头", (ex + 220, 130, ex + 340, 250), lambda b: d.ellipse(b, fill=C)),
    ("脖子（要伸长就拆）", (ex + 400, 150, ex + 450, 250), lambda b: d.rectangle(b, fill=C)),
    ("躯干", (ex, 300, ex + 170, 520), lambda b: d.polygon([(b[0] + 30, b[1]), (b[2] - 30, b[1]), (b[2], b[3]), (b[0], b[3])], fill=C)),
]
for nm, b, fn in parts:
    dashed_rect(d, (b[0] - 8, b[1] - 8, b[2] + 8, b[3] + 8)); fn(b)
    label(d, ((b[0] + b[2]) / 2, b[3] + 16), nm, 15, anchor="ma")
# arm in 3 segments
label(d, (ex + 240, 300), "手臂分 3 节 + 手（要拉长的部位多拆几节）", 15, b=True)
for k, nm in enumerate(["上臂", "中臂", "前臂", "手"]):
    x = ex + 240 + k * 120
    w = 100 if nm != "手" else 60
    dashed_rect(d, (x - 6, 334, x + w + 6, 376))
    d.rounded_rectangle([x, 340, x + w, 370], radius=14, fill=C)
    d.ellipse([x - 6, 345, x + 14, 365], fill=(200, 120, 110))   # overlap zone
    label(d, (x + w / 2, 384), nm, 13, GREY, anchor="ma")
label(d, (ex + 240, 420), "粉色 = 关节处多画的重叠，被盖住的部分也画完整，转动时不露缝", 14, RED)
label(d, (ex + 240, 448), "远侧手臂单独一套，放在躯干后面", 14)
# robe pieces
label(d, (ex, 580), "衣摆分 2–4 片（飘动用）", 15, b=True)
for k in range(4):
    x = ex + k * 150
    dashed_rect(d, (x - 6, 614, x + 126, 786))
    d.polygon([(x + 10, 620), (x + 110, 620), (x + 120, 780), (x + 60, 750), (x, 780)], fill=(150, 158, 166))
label(d, (ex, 810), "飘浮可以没有腿脚，看造型定", 14, GREY)
# deliverables
dx = 1400
label(d, (dx, 560), "交付", 18, b=True)
for k, t in enumerate(["· 分层源文件（不合并图层）", "· 一张拼好的完整图", "· 朝右、正侧面", "· 和丽娘同比例", "· 半透明、泛红、消散等", "  效果由程序做，不画进图"]):
    label(d, (dx, 596 + k * 30), t, 16)
im.save(os.path.join(HERE, "handoff_ghost_parts.png"))
print("ok")

# ------------------------------------------------------------ 5. rewind loop
W, H = 1800, 760
im = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(im)
label(d, (30, 20), "整个场景在倒放循环：美术只画物件本身，正放和倒放都由程序做", 28, b=True)
label(d, (30, 80), "美术交（静态图）", 20, BLUE, b=True)
label(d, (560, 80), "程序做：正放 → 倒放 → 再正放 ……", 20, RED, b=True)
LAN = (190, 60, 40); PET = (230, 150, 160); CUR = (200, 180, 150); FLM = (240, 170, 60)
def lantern(cx, cy, ang=0.0, L=60):
    a = math.radians(ang); ex_, ey_ = cx + L * math.sin(a), cy + L * math.cos(a)
    d.line([(cx, cy), (ex_, ey_)], fill=INK, width=2)
    d.ellipse([ex_ - 16, ey_, ex_ + 16, ey_ + 40], fill=LAN)
def petal(x, y, r=0):
    d.ellipse([x - 8, y - 5, x + 8, y + 5], fill=PET)
rows = ["灯笼", "花瓣", "帘子、烛火", "水纹"]
for r, nm in enumerate(rows):
    y = 120 + r * 140
    label(d, (30, y + 46), nm, 20, b=True)
    bx = 170
    dashed_rect(d, (bx, y, bx + 330, y + 110), BLUE)
    if r == 0:
        lantern(bx + 165, y + 6)
        label(d, (bx + 320, y + 84), "一张，锚点在挂绳顶端", 13, BLUE, anchor="ra")
    elif r == 1:
        for k in range(4): petal(bx + 60 + k * 60, y + 50 + (k % 2) * 12)
        label(d, (bx + 320, y + 84), "3–5 片不同形状，各一张", 13, BLUE, anchor="ra")
    elif r == 2:
        d.rectangle([bx + 40, y + 10, bx + 140, y + 80], fill=CUR)
        d.rectangle([bx + 214, y + 50, bx + 226, y + 80], fill=(230, 220, 200)); d.ellipse([bx + 210, y + 24, bx + 230, y + 50], fill=FLM)
        label(d, (bx + 320, y + 84), "帘子一张、火苗一张", 13, BLUE, anchor="ra")
    else:
        d.rectangle([bx + 20, y + 30, bx + 310, y + 70], fill=(120, 150, 170))
        for k in range(6): d.arc([bx + 30 + k * 45, y + 42, bx + 60 + k * 45, y + 54], 200, 340, fill=(200, 220, 230), width=2)
        label(d, (bx + 320, y + 84), "即流动水面那张（可平铺）", 13, BLUE, anchor="ra")
    arrow(d, (bx + 345, y + 55), (540, y + 55), GREY)
    for k in range(5):
        x = 560 + k * 150; t = k / 4
        dashed_rect(d, (x, y, x + 130, y + 110), col=(210, 190, 185))
        if r == 0:
            lantern(x + 65, y + 6, -25 + 50 * t)
        elif r == 1:
            for j in range(3): petal(x + 25 + j * 38 + 14 * t, y + 14 + t * 80 + j * 6)
        elif r == 2:
            sw = 18 * math.sin(t * math.pi)
            d.polygon([(x + 15, y + 10), (x + 75, y + 10), (x + 75 + sw, y + 80), (x + 15 + sw, y + 80)], fill=CUR)
            fh = 22 + 8 * math.sin(t * 2 * math.pi)
            d.rectangle([x + 100, y + 50, x + 112, y + 80], fill=(230, 220, 200)); d.ellipse([x + 96, y + 50 - fh, x + 116, y + 50], fill=FLM)
        else:
            d.rectangle([x + 8, y + 30, x + 122, y + 70], fill=(120, 150, 170))
            for j in range(3):
                xx = x + 10 + j * 38 + 20 * t
                d.arc([xx, y + 42, xx + 26, y + 54], 200, 340, fill=(200, 220, 230), width=2)
    arrow(d, (560, y + 122), (1300, y + 122), RED, 2)
    arrow(d, (1300, y + 134), (560, y + 134), RED, 2)
    label(d, (1320, y + 40), {0: "左右摆", 1: "飘落 / 飞回", 2: "飘动、火苗跳", 3: "水纹流动"}[r], 16, RED)
    label(d, (1320, y + 66), "倒放 = 同样的动作反着走", 14, GREY)
label(d, (30, 690), "击败家丁后循环停止：匾额落下不再升起，花瓣正常落地，水面平静", 20, BLUE, b=True)
label(d, (30, 724), "匾额和两个陷阱的逐帧样子见陷阱图；人物（丽娘、家丁）不在循环里", 16, GREY)
im.save(os.path.join(HERE, "handoff_loop.png"))
print("loop ok")
