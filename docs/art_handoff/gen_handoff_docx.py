# Builds the art handoff doc as a Word file with images embedded (the online export drops them).
# Content mirrors the Claude doc at rev 43. Output: 追逐战关卡美术交接文档.docx
import os, sys
from PIL import Image
from docx import Document
from docx.shared import Cm, Pt, RGBColor
from docx.oxml.ns import qn

HERE = os.path.dirname(os.path.abspath(__file__))
USER_IMG = sys.argv[1] if len(sys.argv) > 1 else None   # 家丁设定参考 image (webp from the doc)

doc = Document()
sec = doc.sections[0]
sec.page_width, sec.page_height = Cm(21), Cm(29.7)
for side in ("left_margin", "right_margin", "top_margin", "bottom_margin"):
    setattr(sec, side, Cm(2))
FULL = Cm(17)

def set_font(style, size=None):
    style.font.name = "微软雅黑"
    style.element.rPr.rFonts.set(qn("w:eastAsia"), "微软雅黑")
    if size: style.font.size = Pt(size)
set_font(doc.styles["Normal"], 10.5)
for s in ("Heading 1", "Heading 2", "List Bullet", "Table Grid"):
    try: set_font(doc.styles[s])
    except KeyError: pass
for s in ("Heading 1", "Heading 2"):
    doc.styles[s].font.color.rgb = RGBColor(0x28, 0x22, 0x1e)

def para(*runs):
    p = doc.add_paragraph()
    for t in runs:
        bold = isinstance(t, tuple)
        r = p.add_run(t[0] if bold else t); r.bold = bold
    return p

def bullet(*runs):
    p = doc.add_paragraph(style="List Bullet")
    for t in runs:
        bold = isinstance(t, tuple)
        r = p.add_run(t[0] if bold else t); r.bold = bold

def table(rows):
    t = doc.add_table(rows=len(rows), cols=len(rows[0])); t.style = "Table Grid"
    for i, row in enumerate(rows):
        for j, val in enumerate(row):
            c = t.cell(i, j); c.text = val
            if i == 0:
                for r in c.paragraphs[0].runs: r.bold = True
    doc.add_paragraph()

def image(path, width=FULL):
    if path.lower().endswith(".webp"):
        png = os.path.join(HERE, "_tmp_" + os.path.basename(path) + ".png")
        Image.open(path).convert("RGB").save(png); path = png
    doc.add_picture(path, width=width)

def fig(title, file, note=None):
    para((title,), *( [note] if note else [] ))
    image(os.path.join(HERE, file))

doc.add_heading("追逐战关卡美术交接文档", 1)
para("2026-12-14")
para("追逐关：夜间游廊，丽娘被家丁鬼魂追赶。原稿全长约 10,900 像素。")

doc.add_heading("一、要做的素材", 2)
table([
    ["优先级", "素材", "内容", "看图"],
    ["必须", "丽娘 · 奔跑", "8 帧循环，每秒约 12 帧", "图 3"],
    ["必须", "丽娘 · 落水、被抓", "各 6–8 帧，不循环", "图 3"],
    ["建议", "丽娘 · 起跑 / 急停、回头看、跳起 / 下落 / 落地", "3–4 帧 / 4–6 帧 / 3·2·3 帧", "图 3"],
    ["可选", "丽娘 · 使用神之力", "4 帧循环，可只动上半身", "图 3"],
    ["必须", "家丁 · 外观设定 + 拆件稿", "1 套，动作由程序用骨骼做", "图 4"],
    ["必须", "场景 · 5 层底图", "只画连续的底色和大形", "图 1、2"],
    ["必须", "场景 · 模块件", "立柱、栏杆平段 / 斜段、瓦檐段、墙段、地砖段，各 1–3 个变体", "图 2"],
    ["必须", "场景 · 单件装饰", "见下方逐段清单", "图 2、5"],
    ["必须", "机关物件", "见下方状态表", "图 2、5"],
    ["可选", "母亲影子的发型剪影", "一小块模糊剪影（影子本身由程序生成）", "图 9"],
])
para(("机关物件",), "（同一物件的各状态对齐同一锚点；位置见图 8）")
table([
    ["物件", "状态"],
    ["锁死的门", "关闭"],
    ["门洞框", "前片、后片（前片挡在匾额前）"],
    ["匾额", "完整一张 + 碎块拆件 5 块（每块一张，断口像木头断开，拼起来和完整那张严丝合缝）+ 尘土一套帧；下落、碎开、拼回、升回、抖动、定住由程序做。家丁死后停在碎了一地，中间第 3 块发光，就是捡起后收进梦奁的碎片（见图 6）"],
    ["河水", "流动水面、平静水面各一张（可平铺）+ 水花、涟漪各一套帧（见图 7）"],
    ["画石 ×2", "各一张；浮出、下沉由程序做"],
    ["歇脚石墩", "一张；浮出由程序做"],
    ["山鸟刻记", "1 张"],
    ["花窗", "平常、压暗"],
])
para(("逐段单件装饰",), "（建议，具体放什么由你定）")
table([
    ["段落", "主体层", "近景 / 前景"],
    ["入口", "锁门、门侧墙段、壁灯", "栏杆、立柱"],
    ["廊亭", "廊亭顶、亭柱、匾额", "斜段栏杆、灯笼"],
    ["门洞", "门洞框、墙上花砖", "立柱、花枝"],
    ["波形廊", "墙段、漏窗", "斜段栏杆、立柱、帘子"],
    ["水廊低谷", "墙段、山鸟刻记、岸边石", "断桥残段、水草、柳枝"],
    ["爬山廊", "斜廊顶、墙段", "斜段栏杆、立柱"],
    ["高台花窗", "花窗、窗下墙、灯笼", "栏杆、立柱"],
])

doc.add_heading("二、规格", 2)
bullet(("尺寸：",), " 原稿高 1080 像素，游戏内缩放 0.6，和现有庭院背景一致。")
bullet(("出血：",), " 底图画布高约 1240 像素（上下各多画 80），左右两端各多画 1000；地面画到画布底边。")
bullet(("格式：",), " 透明底图片 + 分层源文件（不合并图层，图层名和导出的文件名一致）。")
bullet(("命名：",), " 用中文，格式为「层_物件_序号」，例如「近景_立柱_01」；层名用 远景 / 中景 / 主体 / 近景 / 前景；动画如「丽娘_奔跑」。")
bullet(("地形：",), " 地面和栏杆跟着起伏走，坡度最陡约 30°。")
bullet(("附一张说明表：",), " 每个文件的层、锚点、能否平铺、帧数、每秒帧数。")
bullet(("倒放循环：",), " 整座宅子在倒放循环里。会动的环境物件（灯笼、花瓣、帘子、烛火、水纹）只画物件本身的静态图，摆动、飘落和倒放都由程序做（见图 5）。")
bullet(("神之力：",), " 开神之力时整个画面由程序变成纸上的黑线稿，只有丽娘保持原色；匾额、家丁和所有倒放的环境物件在不到一秒内慢慢停住，松开后恢复。不用另画线稿版。线条是按颜色交界自动描出来的，所以物件和背后之间、物件里的大块面要有明显的明暗差；太碎的纹理会变成一片乱线（见图 6 第 ⑦ 格）。")
fig("图 1 · 分层", "handoff_layers.png")
fig("图 2 · 底图与单件", "handoff_split.png")
fig("图 3 · 帧动画", "handoff_frames.png")
fig("图 4 · 家丁拆件", "handoff_ghost_parts.png")
fig("图 5 · 倒放循环", "handoff_loop.png", "（蓝色 = 美术画，红色 = 程序做）")
fig("图 6 · 陷阱一 匾额：逐帧样子", "handoff_plaque_frames.png")
fig("图 7 · 陷阱二 小河：逐帧样子", "handoff_river_frames.png")

doc.add_heading("三、参考图", 2)
fig("图 8 · 地形与机关位置", "hallway_chase_ref_overview.png", "（缩略图；1:1 原尺寸参考图另发，可直接垫在画布下对位）")
fig("图 9 · 墙上影子的演出", "hallway_shadow_storyboard.png", "（影子由程序生成，不用画；只需知道家丁会伸手抓墙上的影子）")
para(("家丁设定参考",))
if USER_IMG:
    image(USER_IMG, Cm(10))

doc.add_heading("四、待定（先不画）", 2)
for t in ["家丁的最终外观", "匾上写什么字", "波形廊坡顶后放什么吓人的东西", "家丁消散后陷阱处的残留",
          "和前面庭院关卡里同一段游廊相比，“变了样”具体变什么", "距离和地形还会调；图 8 对应 2026-12-14 的灰盒"]:
    bullet(t)

out = os.path.join(HERE, "追逐战关卡美术交接文档.docx")
doc.save(out)
for f in os.listdir(HERE):
    if f.startswith("_tmp_"): os.remove(os.path.join(HERE, f))
print(out)
