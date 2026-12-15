# Frame-by-frame diagrams for the two hallway_chase traps (placeholder shapes only).
# Outputs: handoff_plaque_frames.png, handoff_river_frames.png
from PIL import Image, ImageDraw, ImageFont
import math, os

HERE = os.path.dirname(os.path.abspath(__file__))
def font(s, b=False): return ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc" if b else "C:/Windows/Fonts/msyh.ttc", s)
BG = (250, 247, 240); INK = (40, 34, 30); GREY = (120, 112, 104); RED = (186, 52, 40); BLUE = (52, 92, 160)
FIG = (60, 52, 70); PLAQ = (110, 60, 40); GOLD = (200, 160, 80); WALL = (226, 214, 194); FLOOR = (100, 86, 76)
DUST = (196, 186, 170); WATER = (120, 150, 170); WAVE = (200, 220, 230); STONE = (150, 146, 140); GHOST = (130, 140, 150)

def label(d, xy, t, s=18, col=INK, b=False, anchor="la"):
    d.text(xy, t, fill=col, font=font(s, b), anchor=anchor)

def dashed_rect(d, box, col=GREY, dash=8, w=2):
    x0, y0, x1, y1 = box
    for x in range(int(x0), int(x1), dash * 2):
        d.line([(x, y0), (min(x + dash, x1), y0)], fill=col, width=w); d.line([(x, y1), (min(x + dash, x1), y1)], fill=col, width=w)
    for y in range(int(y0), int(y1), dash * 2):
        d.line([(x0, y), (x0, min(y + dash, y1))], fill=col, width=w); d.line([(x1, y), (x1, min(y + dash, y1))], fill=col, width=w)

def arrow(d, a, b, col=INK, w=3):
    d.line([a, b], fill=col, width=w)
    ang = math.atan2(b[1] - a[1], b[0] - a[0])
    for s in (-0.5, 0.5):
        d.line([b, (b[0] - 11 * math.cos(ang + s), b[1] - 11 * math.sin(ang + s))], fill=col, width=w)

def girl(d, x, foot, h, fill=FIG, run=False):
    head = h * 0.13; hy = foot - h + head; top = hy + head * 0.9
    d.polygon([(x - h*.08, top), (x + h*.08, top), (x + h*.18, foot - h*.1), (x - h*.18, foot - h*.1)], fill=fill)
    sp = h * (0.14 if run else 0.05)
    d.line([(x - h*.04, foot - h*.12), (x - sp, foot)], fill=fill, width=max(3, int(h*.035)))
    d.line([(x + h*.04, foot - h*.12), (x + sp, foot)], fill=fill, width=max(3, int(h*.035)))
    d.ellipse([x - head, hy - head, x + head, hy + head], fill=fill)
    d.polygon([(x - head*1.4, hy - head*.3), (x - head*.4, hy - head*.3), (x - head*.7, hy + head*2.4), (x - head*1.3, hy + head*2.4)], fill=fill)

def ghost(d, x, foot, h, fill=GHOST):
    d.polygon([(x - h*.12, foot - h*.78), (x + h*.12, foot - h*.78), (x + h*.22, foot), (x - h*.22, foot)], fill=fill)
    d.ellipse([x - h*.1, foot - h*.98, x + h*.1, foot - h*.78], fill=fill)
    d.ellipse([x - h*.14, foot - h*1.02, x + h*.14, foot - h*.92], fill=(70, 70, 80))
    d.line([(x + h*.1, foot - h*.65), (x + h*.45, foot - h*.55)], fill=fill, width=8)

PW, PH, GAP, X0 = 270, 220, 20, 30
def panel_box(i, top):
    x = X0 + i * (PW + GAP); return (x, top, x + PW, top + PH)

def panel(d, i, top, title, tags, draw):
    b = panel_box(i, top)
    label(d, (b[0], top - 32), title, 17, b=True)
    d.rectangle(b, outline=(180, 170, 160), width=2)
    draw(b)
    for k, (who, t) in enumerate(tags):
        label(d, (b[0], b[3] + 8 + k * 24), ("美术：" if who == "a" else "程序：") + t, 15, BLUE if who == "a" else RED)

def legend(d, y):
    label(d, (1770, y), "蓝字 = 美术要画　红字 = 程序来做（不用画）", 16, GREY, anchor="ra")

# ============================================================ plaque
W, H = 1800, 1010
im = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(im)
label(d, (30, 20), "陷阱一 · 匾额：一个循环里每一步的样子", 28, b=True)
legend(d, 30)

# timeline
ty = 92
segs = [("挂着（安全）", 0.25, (200, 210, 190)), ("抖动预告", 0.25, (235, 200, 140)), ("砸下 → 碎开 → 倒带拼回（危险）", 1.5, (225, 170, 160))]
tx = 30; scale = 1740 / 2.0
for nm, dur, col in segs:
    w = dur * scale
    d.rectangle([tx, ty, tx + w, ty + 30], fill=col, outline=INK)
    label(d, (tx + w / 2, ty + 15), nm, 15, anchor="mm")
    tx += w
label(d, (30, ty + 36), "0 秒", 13, GREY); label(d, (1770, ty + 36), "2 秒（一个循环，时长试玩后再定）", 13, GREY, anchor="ra")

def plaque_scene(b, py, crack=False, tint=None, brackets=True):
    x0, y0, x1, y1 = b
    d.rectangle([x0 + 2, y0 + 2, x1 - 2, y1 - 2], fill=WALL)
    d.rectangle([x0 + 2, y0 + 2, x1 - 2, y0 + 22], fill=(90, 80, 80))            # eave
    d.rectangle([x0 + 2, y1 - 30, x1 - 2, y1 - 2], fill=FLOOR)                    # floor
    cx = (x0 + x1) / 2
    if brackets:
        for bx in (cx - 55, cx + 55):
            d.polygon([(bx - 8, y0 + 22), (bx + 8, y0 + 22), (bx, y0 + 34)], fill=(60, 50, 50))
    if py is not None:
        top = y0 + py
        d.rectangle([cx - 75, top, cx + 75, top + 42], fill=PLAQ, outline=tint or GOLD, width=4 if tint else 3)
        for k in range(3):
            d.rectangle([cx - 46 + k * 34, top + 12, cx - 26 + k * 34, top + 30], fill=GOLD)   # characters
        if crack:
            d.line([(cx - 20, top), (cx - 8, top + 18), (cx - 16, top + 30), (cx - 4, top + 42)], fill=INK, width=3)
            d.line([(cx + 30, top + 42), (cx + 38, top + 24)], fill=INK, width=2)
    return cx, y1 - 30

def dust(cx, floor, r, n=7, spread=1.0, col=DUST):
    for j in range(n):
        a = math.pi * (j / (n - 1))
        dx = math.cos(a) * 95 * spread; dy = -math.sin(a) * 28 * spread
        d.ellipse([cx + dx - r, floor + dy - r, cx + dx + r, floor + dy + r], fill=col)

# 碎块：和游戏里一样切 5 块，断口是折线（上沿、中段、下沿的位置占宽度比例）
CUTS = [(0.2, 0.16, 0.23), (0.4, 0.45, 0.38), (0.6, 0.57, 0.63), (0.79, 0.83, 0.77)]
GLOW = (255, 214, 110)

def piece_polys(cx, top, w=150, h=42):
    lines = [((0, 0, 0))] + CUTS + [((1, 1, 1))]
    out = []
    for a, b in zip(lines, lines[1:]):
        L = [(cx - w / 2 + w * a[0], top), (cx - w / 2 + w * a[1], top + h / 2), (cx - w / 2 + w * a[2], top + h)]
        R = [(cx - w / 2 + w * b[0], top), (cx - w / 2 + w * b[1], top + h / 2), (cx - w / 2 + w * b[2], top + h)]
        out.append([L[0], R[0], R[1], R[2], L[2], L[1]])
    return out

def xform(poly, dx, dy, rot):
    mx = sum(p[0] for p in poly) / len(poly); my = sum(p[1] for p in poly) / len(poly)
    c, sn = math.cos(rot), math.sin(rot)
    return [(mx + dx + (x - mx) * c - (y - my) * sn, my + dy + (x - mx) * sn + (y - my) * c) for x, y in poly]

def draw_pieces(cx, top, moves, glow=-1, w=150, h=42):
    for i, poly in enumerate(piece_polys(cx, top, w, h)):
        dx, dy, rot = moves[i]
        q = xform(poly, dx, dy, rot)
        if i == glow:
            mx = sum(p[0] for p in q) / len(q); my = sum(p[1] for p in q) / len(q)
            for r, a in ((46, 60), (32, 110), (20, 170)):
                d.ellipse([mx - r, my - r, mx + r, my + r], fill=tuple(int(BGc + (g - BGc) * a / 255) for BGc, g in zip(WALL, GLOW)))
        d.polygon(q, fill=GLOW if i == glow else PLAQ, outline=GOLD, width=2)

FLY = [(-22, -26, -0.35), (-9, -38, 0.25), (2, -30, -0.15), (14, -36, 0.3), (24, -24, -0.4)]
REST = [(-26, 4, -0.3), (-11, 3, 0.2), (2, 3, -0.1), (15, 3, 0.25), (28, 4, -0.35)]
HALF = [(-13, -14, -0.17), (-5, -19, 0.12), (1, -15, -0.07), (7, -18, 0.15), (12, -12, -0.2)]

TOP1 = 200
HANG, DOWN = 36, 148
def p1(b):
    cx, fl = plaque_scene(b, HANG); girl(d, b[0] + 40, fl, 80)
def p2(b):
    cx, fl = plaque_scene(b, HANG, tint=(230, 140, 40))
    for s in (-1, 1):
        for k in range(2):
            x = cx + s * (88 + k * 10)
            d.arc([x - 6, b[1] + HANG + 6, x + 6, b[1] + HANG + 36], 270 - 60 if s > 0 else 90 - 60, 270 + 60 if s > 0 else 90 + 60, fill=(230, 140, 40), width=3)
def p3(b):
    cx, fl = plaque_scene(b, 95)
    for k in range(5):
        x = cx - 60 + k * 30; d.line([(x, b[1] + 40), (x, b[1] + 88)], fill=GREY, width=2)
def p4(b):
    cx, fl = plaque_scene(b, None)
    draw_pieces(cx, b[1] + DOWN, FLY); dust(cx, fl, 13, spread=1.0)
def p5(b):
    cx, fl = plaque_scene(b, None)
    draw_pieces(cx, b[1] + DOWN, REST); dust(cx, fl, 8, spread=1.25, col=(214, 206, 192))
def p6(b):
    cx, fl = plaque_scene(b, None)
    draw_pieces(cx, b[1] + DOWN, HALF)
    for s in (-1, 1):
        arrow(d, (cx + s * 118, fl - 30), (cx + s * 84, fl - 30), RED, 2)
    arrow(d, (cx + 112, b[1] + 120), (cx + 112, b[1] + 50), RED)
panel(d, 0, TOP1, "① 挂着", [("a", "匾额（完整）一张"), ("a", "挂钩样式自定")], p1)
panel(d, 1, TOP1, "② 抖动预告（0.25 秒）", [("p", "抖动、变橙")], p2)
panel(d, 2, TOP1, "③ 砸下（很快）", [("p", "整块往下移"), ("a", "速度线可不画")], p3)
panel(d, 3, TOP1, "④ 触地碎开", [("a", "碎块拆件 5 块（见下）"), ("p", "碎开、弹起、翻滚"), ("a", "尘土一套帧（见下）")], p4)
panel(d, 4, TOP1, "⑤ 散落停住", [("p", "碎块落地滑停"), ("a", "同一套尘土帧的后半段")], p5)
panel(d, 5, TOP1, "⑥ 倒带拼回、升起", [("p", "④⑤快速倒着播："), ("p", "碎块飞回拼成整块，再升回")], p6)

TOP2 = 560
def p7(b):
    # 神之力：整个画面变成纸上墨线（程序做），只有丽娘保持原色
    x0, y0, x1, y1 = b
    PAPER, LINE = (240, 236, 226), (40, 34, 30)
    d.rectangle([x0 + 2, y0 + 2, x1 - 2, y1 - 2], fill=PAPER, outline=LINE, width=2)
    d.line([(x0 + 2, y0 + 22), (x1 - 2, y0 + 22)], fill=LINE, width=2)
    d.line([(x0 + 2, y1 - 30), (x1 - 2, y1 - 30)], fill=LINE, width=2)
    cx = (x0 + x1) / 2
    for bx in (cx - 55, cx + 55):
        d.polygon([(bx - 8, y0 + 22), (bx + 8, y0 + 22), (bx, y0 + 34)], outline=LINE, width=2)
    top = y0 + 48
    d.rectangle([cx - 75, top, cx + 75, top + 42], fill=PAPER, outline=LINE, width=2)
    for k in range(3):
        kx = cx - 45 + k * 45
        d.rectangle([kx - 11, top + 10, kx + 11, top + 32], outline=LINE, width=2)
    girl(d, cx, y1 - 30, 80, fill=(120, 175, 200), run=True)
def p8(b):
    cx, fl = plaque_scene(b, None)
    draw_pieces(cx, b[1] + DOWN, REST, glow=2)
panel(d, 0, TOP2, "⑦ 神之力：定在半空", [("p", "画面变线稿，只有丽娘有颜色"), ("p", "匾额不到一秒慢慢停住")], p7)
panel(d, 1, TOP2, "⑧ 击败家丁后", [("p", "停在碎了一地，不再伤人"), ("p", "中间那块发光，就是要捡的碎片")], p8)

# deliverables
dx = X0 + 2 * (PW + GAP) + 20
label(d, (dx, TOP2 - 32), "匾额要交的东西（同一锚点：匾额底边中点）", 18, b=True)
def split_parts(b):
    cx = (b[0] + b[2]) / 2
    for i, poly in enumerate(piece_polys(cx, b[1] + 40)):
        q = [(x + (i - 2) * 16, y) for x, y in poly]
        d.polygon(q, fill=PLAQ, outline=GOLD, width=2)
        mx = sum(p[0] for p in q) / len(q)
        label(d, (mx, b[1] + 92), str(i + 1), 13, BLUE, anchor="ma")
items = [("匾额（完整）", 170, lambda b: d.rectangle([b[0] + 10, b[1] + 40, b[2] - 10, b[1] + 80], fill=PLAQ, outline=GOLD, width=3)),
         ("碎块拆件 ×5（每块一张，拼起来严丝合缝）", 330, split_parts),
         ("挂钩 / 托架（可选）", 170, lambda b: [d.polygon([(b[0] + 50, b[1] + 50), (b[0] + 70, b[1] + 50), (b[0] + 60, b[1] + 72)], fill=(60, 50, 50)),
                                          d.polygon([(b[0] + 100, b[1] + 50), (b[0] + 120, b[1] + 50), (b[0] + 110, b[1] + 72)], fill=(60, 50, 50))])]
bx = dx
for nm, bw, fn in items:
    b = (bx, TOP2, bx + bw, TOP2 + 120)
    dashed_rect(d, b, BLUE); fn(b)
    label(d, ((b[0] + b[2]) / 2, b[3] + 8), nm, 15, BLUE, anchor="ma")
    bx += bw + 20
# dust strip
sy = TOP2 + 180
label(d, (dx, sy - 4), "尘土：一套 6 帧，横排一条（从触地爆开到散尽）", 15, BLUE, b=True)
for k in range(6):
    b = (dx + k * 165, sy + 24, dx + k * 165 + 150, sy + 124)
    dashed_rect(d, b, BLUE)
    cx, fl = (b[0] + b[2]) / 2, b[3] - 14
    t = k / 5
    r = 12 - 8 * t; sp = 0.35 + 0.45 * t
    col = tuple(int(c + (240 - c) * t * 0.7) for c in DUST)
    for j in range(7):
        a = math.pi * (j / 6)
        x = cx + math.cos(a) * 80 * sp; y = fl - math.sin(a) * 45 * sp
        d.ellipse([x - r, y - r, x + r, y + r], fill=col)
    label(d, (cx, b[3] + 6), str(k + 1), 13, GREY, anchor="ma")

label(d, (30, 922), "匾额要画：完整一张 + 碎块拆件 5 块（断口像木头断开，拼起来和完整那张严丝合缝）；下落、碎开、拼回、升回、抖动、定住、变线稿都由程序做；帧动画只有尘土这一套。", 17, BLUE, b=True)
label(d, (30, 956), "第 3 块（中间）在家丁死后会发光，就是捡起后收进梦奁的那块碎片，发光由程序做。匾上写什么字待定，先空着或写占位字。", 15, GREY)
im.save(os.path.join(HERE, "handoff_plaque_frames.png"))

# ============================================================ river
W, H = 1800, 1050
im = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(im)
label(d, (30, 20), "陷阱二 · 小河：每一步的样子", 28, b=True)
legend(d, 30)

def river_scene(b, calm=False):
    x0, y0, x1, y1 = b
    d.rectangle([x0 + 2, y0 + 2, x1 - 2, y1 - 2], fill=WALL)
    d.line([(x0 + 2, y0 + 92), (x1 - 2, y0 + 92)], fill=(170, 150, 130), width=3)     # waistline
    fl = y1 - 50
    d.rectangle([x0 + 2, fl, x0 + 52, y1 - 2], fill=FLOOR)                             # left bank
    d.rectangle([x1 - 52, fl, x1 - 2, y1 - 2], fill=FLOOR)                             # right bank
    d.polygon([(x0 + 52, fl), (x0 + 66, fl), (x0 + 58, fl + 14), (x0 + 52, fl + 14)], fill=FLOOR)   # broken bridge stubs
    d.polygon([(x1 - 52, fl), (x1 - 66, fl), (x1 - 58, fl + 14), (x1 - 52, fl + 14)], fill=FLOOR)
    d.rectangle([x0 + 52, fl + 12, x1 - 52, y1 - 2], fill=WATER)
    if not calm:
        for k in range(6):
            x = x0 + 64 + k * 26
            d.arc([x, fl + 20, x + 20, fl + 30], 200, 340, fill=WAVE, width=2)
            d.arc([x + 10, fl + 34, x + 30, fl + 44], 200, 340, fill=WAVE, width=2)
    else:
        d.line([(x0 + 60, fl + 26), (x1 - 60, fl + 26)], fill=WAVE, width=1)
    xs = [x0 + 85, (x0 + x1) / 2, x1 - 85]
    return fl, xs

def stone(x, fl, kind="paint", rising=False, ghosted=False):
    col = STONE if kind == "rest" else (176, 160, 196)
    if ghosted:
        dashed_rect(d, (x - 22, fl + 4, x + 22, fl + 22), (150, 140, 170), 4, 2); return
    d.rectangle([x - 22, fl + (10 if rising else 0), x + 22, fl + 22], fill=col, outline=INK)
def ripple(x, fl, n=2):
    for k in range(n):
        r = 14 + k * 10
        d.arc([x - r - 10, fl + 14 - 4, x + r + 10, fl + 14 + 8], 0, 360, fill=WAVE, width=2)
def carving(b, lit=True):
    cx = (b[0] + b[2]) / 2; cy = b[1] + 112
    col = (190, 140, 60) if lit else (215, 200, 180)
    d.arc([cx - 14, cy - 10, cx + 14, cy + 10], 0, 330, fill=col, width=3)
    for k in range(3): d.line([(cx - 10, cy + 16 + k * 5), (cx + 10, cy + 16 + k * 5)], fill=col, width=2)
def splash(x, fl, s=1.0):
    for k in range(5):
        a = math.radians(200 + k * 35)
        d.line([(x, fl + 12), (x + math.cos(a) * 30 * s, fl + 12 + math.sin(a) * 38 * s)], fill=WAVE, width=4)

TOP1 = 150
def r1(b):
    fl, xs = river_scene(b); girl(d, b[0] + 30, fl, 74)
    label(d, (b[0] + 62, fl - 40), "← 停住", 13, GREY)
def r2(b):
    fl, xs = river_scene(b); girl(d, b[0] + 30, fl, 74)
    stone(xs[0], fl, rising=True); stone(xs[1], fl, "rest", rising=True); stone(xs[2], fl, rising=True)
    for x in xs: ripple(x, fl)
    carving(b)
def r3(b):
    fl, xs = river_scene(b)
    stone(xs[0], fl); stone(xs[1], fl, "rest"); stone(xs[2], fl); carving(b)
    girl(d, xs[0], fl, 74, run=True)
def r4(b):
    fl, xs = river_scene(b)
    stone(xs[0], fl, ghosted=True); stone(xs[1], fl, "rest"); stone(xs[2], fl, ghosted=True)
    ripple(xs[0], fl, 1); ripple(xs[2], fl, 1)
    girl(d, xs[1], fl, 74)
def r5(b):
    fl, xs = river_scene(b)
    stone(xs[1], fl, "rest"); ripple(xs[0], fl, 1)
    d.rectangle([xs[0] - 30, fl + 12, xs[0] + 30, b[3] - 2], fill=WATER)
    girl(d, xs[0], fl + 40, 74)
    d.rectangle([xs[0] - 30, fl + 22, xs[0] + 30, b[3] - 2], fill=WATER)
    splash(xs[0], fl)
def r6(b):
    fl, xs = river_scene(b)
    stone(xs[1], fl, "rest")
    ghost(d, xs[0] - 4, fl + 30, 92)
    d.rectangle([xs[0] - 40, fl + 22, xs[0] + 60, b[3] - 2], fill=WATER)
    splash(xs[0] - 4, fl, 1.3)
    girl(d, xs[1] + 14, fl, 74)
panel(d, 0, TOP1, "① 平时：只看得见水", [("a", "流动水面一张（可平铺）"), ("p", "水流动；岸边挡住丽娘")], r1)
panel(d, 1, TOP1, "② 开神之力：石头浮出", [("a", "画石、石墩、刻记各一张"), ("p", "浮出、刻记亮起；涟漪见下")], r2)
panel(d, 2, TOP1, "③ 踩画石过河", [("p", "无额外画面")], r3)
panel(d, 3, TOP1, "④ 歇脚石上松手回能量", [("p", "画石沉下去；石墩留下"), ("p", "刻记只在神之力下看得见")], r4)
panel(d, 4, TOP1, "⑤ 神之力在画石上用完：落水", [("a", "水花一套帧（见下）"), ("p", "丽娘往下沉、黑屏重来")], r5)
panel(d, 5, TOP1, "⑥ 家丁追进河里", [("a", "同一套水花，可放大用"), ("p", "家丁硬直 2 秒")], r6)

TOP2 = 520
def r7(b):
    fl, xs = river_scene(b, calm=True)
    stone(xs[0], fl); stone(xs[1], fl, "rest"); stone(xs[2], fl)
panel(d, 0, TOP2, "⑦ 击败家丁后：河平静", [("a", "平静水面一张（可平铺）"), ("p", "石头全部留下")], r7)

dx = X0 + 1 * (PW + GAP) + 20
label(d, (dx, TOP2 - 32), "小河要交的东西", 18, b=True)
items = [
    ("流动水面（可平铺）", lambda b: [d.rectangle([b[0] + 8, b[1] + 30, b[2] - 8, b[3] - 10], fill=WATER)] + [d.arc([b[0] + 14 + k * 26, b[1] + 50, b[0] + 34 + k * 26, b[1] + 60], 200, 340, fill=WAVE, width=2) for k in range(5)]),
    ("平静水面（可平铺）", lambda b: d.rectangle([b[0] + 8, b[1] + 30, b[2] - 8, b[3] - 10], fill=(132, 158, 174))),
    ("画石一、画石二", lambda b: [d.rectangle([b[0] + 20, b[1] + 50, b[0] + 70, b[1] + 76], fill=(176, 160, 196), outline=INK), d.rectangle([b[0] + 90, b[1] + 50, b[0] + 140, b[1] + 76], fill=(176, 160, 196), outline=INK)]),
    ("歇脚石墩", lambda b: d.rectangle([b[0] + 50, b[1] + 46, b[0] + 110, b[1] + 80], fill=STONE, outline=INK)),
    ("山鸟刻记", lambda b: [d.arc([b[0] + 66, b[1] + 34, b[0] + 96, b[1] + 56], 0, 330, fill=(190, 140, 60), width=3)] + [d.line([(b[0] + 70, b[1] + 62 + k * 5), (b[0] + 92, b[1] + 62 + k * 5)], fill=(190, 140, 60), width=2) for k in range(3)]),
    ("断桥残段（左右各一）", lambda b: [d.polygon([(b[0] + 14, b[1] + 50), (b[0] + 66, b[1] + 50), (b[0] + 54, b[1] + 72), (b[0] + 14, b[1] + 72)], fill=FLOOR), d.polygon([(b[2] - 14, b[1] + 50), (b[2] - 66, b[1] + 50), (b[2] - 54, b[1] + 72), (b[2] - 14, b[1] + 72)], fill=FLOOR)]),
]
for k, (nm, fn) in enumerate(items):
    b = (dx + (k % 3) * 200, TOP2 + (k // 3) * 150, dx + (k % 3) * 200 + 170, TOP2 + (k // 3) * 150 + 100)
    dashed_rect(d, b, BLUE); fn(b)
    label(d, ((b[0] + b[2]) / 2, b[3] + 6), nm, 14, BLUE, anchor="ma")

# effect strips
ex = dx + 640
def strip(y, title, n, draw):
    label(d, (ex, y), title, 15, BLUE, b=True)
    for k in range(n):
        b = (ex + k * 120, y + 28, ex + k * 120 + 108, y + 118)
        dashed_rect(d, b, BLUE); draw(b, k / (n - 1))
        label(d, ((b[0] + b[2]) / 2, b[3] + 4), str(k + 1), 12, GREY, anchor="ma")
def splash_f(b, t):
    cx, base = (b[0] + b[2]) / 2, b[3] - 12
    h = 60 * math.sin(math.pi * min(1, t * 1.1)) + 6
    for k in range(5):
        a = math.radians(210 + k * 30)
        d.line([(cx, base), (cx + math.cos(a) * h * .7, base + math.sin(a) * h)], fill=(110, 150, 180), width=4)
    d.line([(b[0] + 8, base), (b[2] - 8, base)], fill=(110, 150, 180), width=2)
def ripple_f(b, t):
    cx, cy = (b[0] + b[2]) / 2, b[3] - 40
    r = 10 + 34 * t
    d.ellipse([cx - r, cy - r * .3, cx + r, cy + r * .3], outline=(110, 150, 180), width=3)
strip(TOP2 - 4, "水花：一套 6 帧", 6, splash_f)
strip(TOP2 + 160, "涟漪：一套 4 帧", 4, ripple_f)

label(d, (30, 930), "所有石头、水面都是静态图，浮出、下沉、流动由程序做；要画的帧动画只有水花和涟漪两套。", 18, BLUE, b=True)
label(d, (30, 964), "水位和石头出现的时机不跟倒放循环变；水纹可以跟着循环（程序做）。", 15, GREY)
label(d, (30, 994), "画石的颜色与样子归美术定，图里的紫色只是为了和歇脚石区分。", 15, GREY)
im.save(os.path.join(HERE, "handoff_river_frames.png"))
print("ok")
