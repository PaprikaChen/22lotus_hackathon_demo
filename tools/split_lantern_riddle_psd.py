"""Export the lantern riddle UI art from 灯谜界面.psd (canvas 2944x1296, groups 1-3).

Each group gives a lantern and three states of its strip (clean / half blood / full blood).
Every group is cropped to a shared box, so the four files of one lantern line up.
Also builds the PLACEHOLDER censer photo (three torn fragments that share one canvas) from
the courtyard_03 background and xianglu.png; repaint photo_1-3.png to replace it.

Usage: python -I tools/split_lantern_riddle_psd.py <project_root> <灯谜界面.psd> [--overwrite]
"""
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps
from psd_tools import PSDImage

Image.MAX_IMAGE_PIXELS = None
OVERWRITE = "--overwrite" in sys.argv
ROOT, PSD_PATH = [a for a in sys.argv[1:] if a != "--overwrite"]
OUT = os.path.join(ROOT, "assets/art/ui/lantern_riddle")
STATES = {"灯笼": "lantern", "字条": "strip_clean", "字条半血": "strip_half", "字条全血": "strip_full"}
PHOTO = (520, 620)
BORDER = 26


def save(img: Image.Image, name: str) -> None:
    dst = os.path.join(OUT, name)
    if os.path.exists(dst) and not OVERWRITE:
        raise SystemExit(f"{dst} exists; pass --overwrite to replace it")
    img.save(dst, optimize=True)
    print(name, img.size)


def export_lanterns() -> None:
    psd = PSDImage.open(PSD_PATH)
    for group in psd:
        if not group.is_group():
            continue
        for layer in group:
            kind = STATES[layer.name]
            same = [l for l in group if (l.name == "灯笼") == (kind == "lantern")]
            box = (min(l.left for l in same), min(l.top for l in same),
                   max(l.right for l in same), max(l.bottom for l in same))
            img = Image.new("RGBA", (box[2] - box[0], box[3] - box[1]))
            img.paste(layer.topil().convert("RGBA"), (layer.left - box[0], layer.top - box[1]))
            save(img, f"{kind}_{group.name}.png")
            print("   canvas box", box)


def torn(rng: random.Random, start, end, steps: int = 26, rough: float = 9.0):
    """A jagged line from start to end."""
    pts = [start]
    for i in range(1, steps):
        t = i / steps
        pts.append((start[0] + (end[0] - start[0]) * t + rng.uniform(-rough, rough),
                    start[1] + (end[1] - start[1]) * t + rng.uniform(-rough, rough)))
    return pts + [end]


def build_photo() -> None:
    art = os.path.join(ROOT, "assets/art")
    w, h = PHOTO
    # 香炉原画 (7439,793) 146x148；取景以它为中心，按相框内框的宽高比。
    iw, ih = w - BORDER * 2, h - BORDER * 2 - 34
    cw = 250
    ch = round(cw * ih / iw)
    x0, y0 = 7512 - cw // 2, 872 - round(ch * 0.56)
    scene = Image.new("RGBA", (cw, ch), (40, 40, 48, 255))
    for path in ("backgrounds/back/courtyard_03_back.png", "backgrounds/middle/courtyard_03_middle.png",
                 "sprites/interactables/courtyard_03/xianglu.png"):
        img = Image.open(os.path.join(art, path)).convert("RGBA")
        r = img.height / 1080
        part = img.crop(tuple(round(v * r) for v in (x0, y0, x0 + cw, y0 + ch))).resize((cw, ch))
        scene.alpha_composite(part)
    grey = ImageOps.autocontrast(scene.convert("L").resize((iw, ih), Image.LANCZOS), cutoff=1)
    sepia = ImageOps.colorize(grey, (30, 22, 24), (232, 212, 178), mid=(128, 104, 88))
    noise = Image.effect_noise((iw, ih), 34).convert("RGB")
    sepia = Image.blend(sepia, ImageChops.overlay(sepia, noise), 0.55)
    # 四角压暗
    vig = Image.new("L", (iw, ih), 0)
    ImageDraw.Draw(vig).ellipse((-iw * 0.12, -ih * 0.12, iw * 1.12, ih * 1.12), fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(60))
    sepia = Image.composite(sepia, Image.blend(sepia, Image.new("RGB", sepia.size, (20, 12, 14)), 0.6), vig)
    card = Image.new("RGB", PHOTO, (214, 198, 170))
    card = Image.blend(card, ImageChops.overlay(card, Image.effect_noise(PHOTO, 26).convert("RGB")), 0.5)
    card.paste(sepia, (BORDER, BORDER))

    # 三条撕痕从香炉中间放射出去，每一块都只有香炉的一角。
    rng = random.Random(22)
    hub = (w * 0.50, h * 0.55)
    left = torn(rng, hub, (0, h * 0.40))
    right = torn(rng, hub, (w, h * 0.34))
    down = torn(rng, hub, (w * 0.56, h))
    pieces = [
        left + [(0, 0), (w, 0)] + right[::-1],
        left + [(0, h)] + down[::-1],
        right + [(w, h)] + down[::-1],
    ]
    for i, poly in enumerate(pieces, 1):
        mask = Image.new("L", PHOTO, 0)
        ImageDraw.Draw(mask).polygon(poly, fill=255)
        # 撕口露出一圈发白的纸芯
        core = mask.filter(ImageFilter.MinFilter(7)).filter(ImageFilter.GaussianBlur(0.8))
        edge_free = Image.new("L", PHOTO, 0)
        ImageDraw.Draw(edge_free).rectangle((5, 5, w - 6, h - 6), fill=255)
        core = ImageChops.lighter(core, ImageChops.multiply(mask, ImageOps.invert(edge_free)))
        piece = Image.composite(card, Image.new("RGB", PHOTO, (238, 228, 208)), core).convert("RGBA")
        piece.putalpha(mask.filter(ImageFilter.GaussianBlur(0.6)))
        save(piece, f"photo_{i}.png")


os.makedirs(OUT, exist_ok=True)
export_lanterns()
build_photo()
