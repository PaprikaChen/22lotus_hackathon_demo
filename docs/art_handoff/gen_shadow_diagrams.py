# Schematic diagrams of the wall-shadow beats in hallway_chase, for the art handoff doc.
# Figures are placeholders only: final silhouettes are the artist's call.
from PIL import Image, ImageDraw, ImageFilter, ImageFont
import os

HERE = os.path.dirname(os.path.abspath(__file__))
F = "C:/Windows/Fonts/msyh.ttc"
FB = "C:/Windows/Fonts/msyhbd.ttc"
def font(s, b=False): return ImageFont.truetype(FB if b else F, s)

WALL = (222, 210, 190); DADO = (150, 128, 110); FLOOR = (72, 62, 56); COL = (190, 176, 156)
INK = (40, 34, 30); RED = (186, 52, 40); BLUE = (52, 92, 160); GREY = (110, 104, 98)
LINIANG = (60, 52, 70); SHADOW = (70, 58, 52)

def figure(d, x, foot, h, facing=1, kind="liniang", fill=INK, run=False):
    """Very simple figure. kind: liniang (short hair, longer skirt) / mother (bun, different hem)."""
    head = h * 0.13
    hy = foot - h + head
    lean = (h * 0.06 if run else 0) * facing
    # body (dress)
    hem = 0.30 if kind == "liniang" else 0.36
    top = hy + head * 0.9
    d.polygon([(x + lean - h*0.08, top), (x + lean + h*0.08, top),
               (x + h*hem*0.6, foot - h*0.10), (x - h*hem*0.6, foot - h*0.10)], fill=fill)
    # legs
    sp = h * (0.14 if run else 0.05)
    d.line([(x - h*0.04, foot - h*0.12), (x - sp, foot)], fill=fill, width=max(3, int(h*0.035)))
    d.line([(x + h*0.04, foot - h*0.12), (x + sp, foot)], fill=fill, width=max(3, int(h*0.035)))
    # head
    hx = x + lean * 1.4
    d.ellipse([hx - head, hy - head, hx + head, hy + head], fill=fill)
    if kind == "mother":  # high bun + hairpin bump
        d.ellipse([hx - head*0.55 - facing*head*0.3, hy - head*1.9, hx + head*0.55 - facing*head*0.3, hy - head*0.8], fill=fill)
    else:  # hair hanging down the back
        bx = hx - facing * head * 0.9
        d.polygon([(bx - head*0.5, hy - head*0.3), (bx + head*0.5, hy - head*0.3),
                   (bx + head*0.25 - facing*head*0.4, hy + head*2.4), (bx - head*0.25 - facing*head*0.4, hy + head*2.4)], fill=fill)
    # arms
    ay = top + h * 0.06
    if run:
        d.line([(x + lean, ay), (x + lean + facing*h*0.16, ay + h*0.10)], fill=fill, width=max(3, int(h*0.03)))
        d.line([(x + lean, ay), (x + lean - facing*h*0.14, ay + h*0.14)], fill=fill, width=max(3, int(h*0.03)))

def ghost(img, x, foot, h, facing=-1, alpha=150, reach=False):
    lay = Image.new("RGBA", img.size, (0, 0, 0, 0)); d = ImageDraw.Draw(lay)
    c = (120, 140, 150, alpha)
    top = foot - h
    d.ellipse([x - h*0.11, top, x + h*0.11, top + h*0.22], fill=c)
    d.polygon([(x - h*0.16, top + h*0.2), (x + h*0.16, top + h*0.2), (x + h*0.22, foot - h*0.15),
               (x + h*0.05, foot - h*0.05), (x - h*0.08, foot - h*0.12), (x - h*0.22, foot - h*0.05)], fill=c)
    if reach:
        d.line([(x, top + h*0.3), (x + facing*h*0.45, top + h*0.38)], fill=c, width=int(h*0.05))
    img.alpha_composite(lay.filter(ImageFilter.GaussianBlur(1.5)))

def wall_shadow(img, x, foot, h, facing, kind="mother", alpha=150, run=False, blur=6, extra=None):
    lay = Image.new("RGBA", img.size, (0, 0, 0, 0)); d = ImageDraw.Draw(lay)
    figure(d, x, foot, h, facing, kind, fill=SHADOW + (alpha,), run=run)
    if extra: extra(d)
    img.alpha_composite(lay.filter(ImageFilter.GaussianBlur(blur)))

def servant_shadow(img, x, foot, h, facing=-1, alpha=160, reach=0, blur=6):
    lay = Image.new("RGBA", img.size, (0, 0, 0, 0)); d = ImageDraw.Draw(lay)
    c = SHADOW + (alpha,); top = foot - h
    d.ellipse([x - h*0.10, top, x + h*0.10, top + h*0.2], fill=c)
    d.polygon([(x - h*0.15, top + h*0.18), (x + h*0.15, top + h*0.18), (x + h*0.22, foot - h*0.15),
               (x + h*0.05, foot - h*0.05), (x - h*0.08, foot - h*0.12), (x - h*0.22, foot - h*0.05)], fill=c)
    if reach:
        d.line([(x, top + h*0.3), (x + facing*reach, top + h*0.36)], fill=c, width=int(h*0.05))
    img.alpha_composite(lay.filter(ImageFilter.GaussianBlur(blur)))

def scene(w, h, floor_y, river=None):
    img = Image.new("RGBA", (w, h), WALL + (255,)); d = ImageDraw.Draw(img)
    for cx in range(60, w, 210):
        d.rectangle([cx - 10, 0, cx + 10, floor_y], fill=COL + (255,))
    d.rectangle([0, floor_y - 70, w, floor_y - 64], fill=DADO + (255,))
    d.rectangle([0, floor_y, w, h], fill=FLOOR + (255,))
    if river:
        d.rectangle([river[0], floor_y + 4, river[1], h], fill=(70, 96, 120, 255))
        for sx in (river[0] + 10, river[0] + (river[1]-river[0])//2 - 30):
            d.rectangle([sx, floor_y - 2, sx + 90, floor_y + 14], fill=(130, 120, 108, 255))
    return img

def arrow(d, a, b, col=INK, w=3):
    d.line([a, b], fill=col, width=w)
    import math
    ang = math.atan2(b[1]-a[1], b[0]-a[0]); L = 12
    for s in (-0.5, 0.5):
        d.line([b, (b[0] - L*math.cos(ang+s), b[1] - L*math.sin(ang+s))], fill=col, width=w)

def label(d, xy, text, size=17, col=INK, bold=False, bg=(255, 252, 244, 235)):
    f = font(size, bold); x, y = xy
    l, t, r, b = d.textbbox((x, y), text, font=f)
    d.rectangle([l - 5, t - 3, r + 5, b + 3], fill=bg)
    d.text((x, y), text, fill=col, font=f)

# ---------------------------------------------------------------- storyboard
PW, PH, FY = 620, 360, 290
SH = 150  # figure height on screen
panels = []

def panel(title, sub, draw_fn, river=None):
    img = scene(PW, PH, FY, river)
    draw_fn(img, ImageDraw.Draw(img))
    d = ImageDraw.Draw(img)
    label(d, (14, 10), title, 20, bold=True)
    for i, line in enumerate(sub):
        label(d, (14, PH - 30 - 26 * (len(sub) - 1 - i)), line, 15)
    panels.append(img)

WALL_FOOT = FY - 46   # shadow's feet sit a bit up the wall (cast behind her)
OFF = 70              # shadow drawn offset to the side so it does not hide behind her
def p1(img, d):
    wall_shadow(img, 300 + OFF, WALL_FOOT, SH * 1.05, 1)
    figure(d, 300, FY, SH, 1)
    arrow(d, (360, FY + 30), (440, FY + 30), BLUE)
    label(d, (330, 48), "墙上：母亲的影子", 15, BLUE)
    label(d, (330, 76), "和丽娘动作完全同步", 15, BLUE)
panel("① 教学段，向右走", ["影子跟着丽娘左右走、停；玩家可能根本没发现不是自己"], p1)

def p2(img, d):
    wall_shadow(img, 300 + OFF, WALL_FOOT, SH * 1.05, 1, alpha=110, blur=9)
    wall_shadow(img, 300 + OFF + 18, WALL_FOOT, SH * 1.05, 1, alpha=70, blur=12)
    figure(d, 300, FY, SH, 1)
    label(d, (350, 60), "影子在水面上方的墙上一晃", 15, RED)
    label(d, (350, 88), "（建议：第一次让人注意到）", 14, GREY)
panel("② 过河时", ["站在画石 / 歇脚石上，背后是河"], p2, river=(0, PW))

def p3(img, d):
    d.rectangle([440, 70, 560, 200], fill=(60, 50, 50, 255))
    ghost(img, 500, 230, 170, facing=-1, alpha=120)
    wall_shadow(img, 300 - OFF, WALL_FOOT, SH * 1.05, -1)
    figure(d, 300, FY, SH, -1)
    label(d, (420, 40), "花窗：家丁冒出（2 秒）", 15, RED)
    arrow(d, (250, FY + 30), (170, FY + 30), BLUE)
panel("③ 高台花窗，转身往回跑", ["影子此时还是母亲，跟着丽娘转身"], p3)

def p4(img, d):
    wall_shadow(img, 220 - OFF, WALL_FOOT, SH * 1.05, -1, run=True)
    figure(d, 220, FY, SH, -1, run=True)
    ghost(img, 420, FY - 10, 185, facing=-1, alpha=130, reach=True)
    label(d, (300, 24), "家丁本体追近，伸手够墙上母亲的影子", 15, RED)
    label(d, (470, 120), "家丁本体", 14, GREY)
panel("④ 往回跑的前几秒", ["发生在第一个陷阱之前", "玩家照常操作，家丁本体照常在追"], p4)

def p5(img, d):
    # mother shadow smeared toward the ghost's hand
    for k, a in enumerate((60, 85, 115)):
        wall_shadow(img, 330 + k * 28, WALL_FOOT - 6, SH * (1.0 - k * 0.05), -1, alpha=a, blur=10 - k * 2)
    ghost(img, 520, FY - 10, 185, facing=-1, alpha=130, reach=True)
    arrow(d, (330, 104), (470, 104), RED)
    label(d, (250, 64), "家丁本体抓住影子，拖走，影子消失（1–2 秒）", 15, RED)
    figure(d, 160, FY, SH, -1, run=True)
    label(d, (24, 100), "从这一刻起，墙上只剩丽娘自己", 15, BLUE)
panel("⑤ 影子被抓走（不是玩家失败）", ["被抓的只是墙上的影子；画面上要和“被抓失败”区分开"], p5)

def p6(img, d):
    gx, gy = 300 + 34, FY - SH * 0.42
    sx = gx + 150
    glow = Image.new("RGBA", img.size, (0, 0, 0, 0)); gd = ImageDraw.Draw(glow)
    gd.polygon([(gx, gy), (sx - 70, WALL_FOOT - SH * 1.2), (sx + 70, WALL_FOOT - SH * 1.2), (sx + 80, WALL_FOOT)], fill=(245, 205, 110, 55))
    gd.ellipse([gx - 30, gy - 30, gx + 30, gy + 30], fill=(250, 210, 100, 110))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(12)))
    wall_shadow(img, sx, WALL_FOOT, SH * 1.05, -1, alpha=150, blur=6)
    d.rectangle([110, FY - 22, 250, FY], fill=(110, 60, 40), outline=(200, 160, 80), width=3)   # fallen plaque
    label(d, (140, FY - 46), "落地的匾额", 13, GREY)
    figure(d, 300, FY, SH, 1)
    d.ellipse([gx - 9, gy - 6, gx + 9, gy + 6], fill=(240, 180, 60))
    label(d, (24, 64), "走回匾额下，捡起发光的碎片", 15, BLUE)
    label(d, (24, 92), "金光照出墙上母亲的影子（约 1 秒）→ 淡去 → 黑屏醒来", 15, BLUE)
panel("⑥ 击败家丁之后：捡起碎片", ["画面是平静的，不是惊吓；金光、影子、淡入淡出都由程序做"], p6)

G = 16; COLS = 3
board = Image.new("RGBA", (COLS * PW + (COLS + 1) * G, 2 * PH + 3 * G + 60), (250, 247, 240, 255))
bd = ImageDraw.Draw(board)
bd.text((G, 14), "墙上影子的演出分镜（示意，人物造型都是占位，最终由美术定）", fill=INK, font=font(24, True))
for i, p in enumerate(panels):
    r, c = divmod(i, COLS)
    board.alpha_composite(p, (G + c * (PW + G), 60 + G + r * (PH + G)))
board.convert("RGB").save(os.path.join(HERE, "hallway_shadow_storyboard.png"))

# ---------------------------------------------------------------- spec sheet
W, H = 1900, 980
sp = Image.new("RGBA", (W, H), (250, 247, 240, 255)); d = ImageDraw.Draw(sp)
d.text((24, 16), "墙上影子的制作规格（示意）", fill=INK, font=font(26, True))

# A: silhouette comparison
d.text((24, 74), "A  轮廓：和丽娘“细看不一样”", fill=INK, font=font(20, True))
for i, (kind, name, note) in enumerate([("liniang", "丽娘（现有立绘）", ""), ("mother", "母亲的影子", "")]):
    cx = 120 + i * 230
    if kind == "mother":
        wall_shadow(sp, cx, 420, 280, 1, "mother", alpha=200, blur=5)
    else:
        figure(d, cx, 420, 280, 1, "liniang", fill=LINIANG)
    d.text((cx - 70, 436), name, fill=INK, font=font(17, True))
label(d, (40, 480), "· 发型不同（图中“盘发 / 垂发”只是占位）", 16)
label(d, (40, 510), "· 衣服长度稍有不同", 16)
label(d, (40, 540), "· 很模糊，不用皮影戏的母亲皮影", 16)
label(d, (40, 570), "· 单色 + 柔边 + 透明度：全部由程序处理", 16)
label(d, (40, 600), "· 美术可能只需要出一小块模糊的发型剪影（可选，先用程序占位）", 16, BLUE)

# soft edge example
d.text((40, 640), "边缘：", fill=INK, font=font(17, True))
hard = Image.new("RGBA", (W, H), (0, 0, 0, 0)); figure(ImageDraw.Draw(hard), 160, 900, 230, 1, "mother", fill=SHADOW + (220,))
sp.alpha_composite(hard)
wall_shadow(sp, 360, 900, 230, 1, "mother", alpha=200, blur=7)
d.line([(110, 660), (210, 940)], fill=RED, width=5); d.line([(210, 660), (110, 940)], fill=RED, width=5)
label(d, (110, 910), "硬边（不要）", 15, RED); label(d, (320, 910), "柔边（要）", 15, BLUE)

# B: frame sync
x0 = 560
d.text((x0, 74), "B  母亲的影子由程序从丽娘的帧生成，美术不用画", fill=INK, font=font(20, True))
rows = [("待机", 4), ("走路", 6), ("奔跑", 8)]
fw = 92
for r, (nm, n) in enumerate(rows):
    y = 130 + r * 250
    d.text((x0, y + 40), f"{nm}\n{n} 帧", fill=INK, font=font(18, True))
    for k in range(n):
        fx = x0 + 90 + k * (fw + 8)
        d.rectangle([fx, y, fx + fw, y + fw], outline=GREY, width=2)
        figure(d, fx + fw/2, y + fw - 6, 76, 1, "liniang", fill=LINIANG, run=(nm == "奔跑" and k % 2 == 0))
        sy = y + fw + 28
        d.rectangle([fx, sy, fx + fw, sy + fw], outline=GREY, width=2)
        wall_shadow(sp, fx + fw/2, sy + fw - 6, 76, 1, "mother", alpha=190, blur=3, run=(nm == "奔跑" and k % 2 == 0))
        d.line([(fx + fw/2, y + fw + 4), (fx + fw/2, sy - 4)], fill=BLUE, width=2)
    d.text((x0 + 90 + n * (fw + 8) + 6, y + 30), "丽娘", fill=GREY, font=font(15))
    d.text((x0 + 90 + n * (fw + 8) + 6, y + fw + 58), "程序生成", fill=GREY, font=font(15))
    for by in (y + fw - 6, y + fw + 28 + fw - 6):
        d.line([(x0 + 90, by), (x0 + 90 + n * (fw + 8) - 8, by)], fill=RED, width=1)
label(d, (x0 + 90, 880), "程序直接读丽娘当前播的动画和帧 → 去色成单色 + 模糊 + 下摆拉长 + 叠一块发型剪影", 16, BLUE)
label(d, (x0 + 90, 912), "所以帧对帧自动同步，丽娘以后新增的动画（如奔跑）影子也会自动跟上；帧格里的小人都是占位", 15, GREY)

# C: servant body grabs the shadow
x1 = 1560
d.text((x1, 74), "C  家丁本体抓走影子", fill=INK, font=font(20, True))
label(d, (x1, 120), "家丁没有影子，丽娘也没有自己的影子", 16, bold=True)
ghost(sp, x1 + 220, 470, 260, facing=-1, alpha=140, reach=True)
for k, a in enumerate((60, 90, 125)):
    wall_shadow(sp, x1 + 70 + k * 24, 470, 170 - k * 8, -1, "mother", alpha=a, blur=8 - k * 2)
arrow(d, (x1 + 40, 510), (x1 + 200, 510), RED)
label(d, (x1, 560), "美术：家丁“伸手抓墙上影子、", 15)
label(d, (x1, 588), "往回拽”的动画（约 1–2 秒）", 15)
label(d, (x1, 630), "程序：母亲影子被拽走时的拉伸、", 15, BLUE)
label(d, (x1, 658), "变形和消失（建议，效果你来看）", 15, BLUE)
label(d, (x1, 870), "家丁外观待定，", 15, GREY)
label(d, (x1, 898), "图中是占位轮廓", 15, GREY)

sp.convert("RGB").save(os.path.join(HERE, "hallway_shadow_spec.png"))
print("ok")
