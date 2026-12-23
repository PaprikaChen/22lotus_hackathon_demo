"""用灵堂画稿自己的炭笔笔迹和纸纹画白纸钱（圆形方孔），导出一张翻面逐帧的图集。

笔迹 = 从 mourning.png 里框线、柱线上取下来的真实线条，沿纸钱的轮廓铺一遍；纸面 = 画里墙上的斑驳；
暗部 = 画里柱脚的炭笔擦痕。原图只读不改。

用法：python tools/build_paper_coin.py   → assets/art/cg/wall_truth/paper_coins.png
图集：8 列 = 翻面的八个姿势；6 行 = 小、小、中、中、大、大（各两种）。每格 CELL 像素，密度和画稿一样（1 世界像素 = 2453/1472）。
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter, gaussian_filter1d, map_coordinates
from scipy.spatial import cKDTree

ART = Path(__file__).parent.parent / "assets/art/cg/wall_truth"
K = 2453 / 1472
CELL = 112
POSES = 8
SIZES = (24.0, 24.0, 35.0, 35.0, 48.0, 48.0)  # 直径，世界像素
INK = np.array([38.0, 38.0, 41.0])
HALF = 8  # 笔迹条带的半宽，画稿像素

art = np.asarray(Image.open(ART / "mourning.png").convert("L"), float)


def stroke(x: float, y0: float, y1: float) -> np.ndarray:
    """取一条竖线，拉直，返回 [长, 宽] 的墨量（0..1）。坐标是 1472 宽的世界像素。"""
    cx, a, b = int(x * K), int(y0 * K), int(y1 * K)
    win = art[a:b, cx - 16:cx + 17]
    paper = np.median(np.concatenate([win[:, :6], win[:, -6:]], axis=1), axis=1)[:, None]
    ink = np.clip((gaussian_filter1d(paper, 12, axis=0) - win - 6) / 125, 0, 1)
    near = ink * np.exp(-((np.arange(33) - 16) / 7.0) ** 2)
    mid = gaussian_filter1d((near * np.arange(33)).sum(1) / (near.sum(1) + 1e-6), 9)
    rows = np.arange(len(ink))[:, None] * np.ones((1, 2 * HALF + 1))
    cols = mid[:, None] + np.arange(-HALF, HALF + 1)[None]
    strip = map_coordinates(ink, [rows, cols], order=1)
    return strip * np.clip(1.6 - np.abs(np.arange(-HALF, HALF + 1)) / 5.0, 0, 1)


BOLD = [stroke(568.5, 262, 430), stroke(903.5, 262, 430)]
FAINT = [stroke(482.5, 300, 470), stroke(989.5, 300, 470)]


def patch(x: float, y: float, w: float, h: float) -> np.ndarray:
    p = art[int(y * K):int((y + h) * K), int(x * K):int((x + w) * K)]
    return p - gaussian_filter(p, 26)


MOTTLE = patch(1100, 330, 90, 200)  # 墙上的斑驳
RUB = np.clip(-patch(484, 500, 46, 80) / 38, 0, 1)  # 柱脚的炭笔擦痕


def crop(src: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    tiled = np.pad(src, ((0, CELL), (0, CELL)), mode="reflect")
    y, x = rng.integers(0, max(1, src.shape[0] - 8)), rng.integers(0, max(1, src.shape[1] - 8))
    return np.pad(tiled[y:y + CELL, x:x + CELL], ((0, 0), (0, 0)))[:CELL, :CELL]


GRID = np.stack(np.meshgrid(np.arange(CELL), np.arange(CELL)), -1).astype(float)


def lay(path: np.ndarray, strip: np.ndarray, rng: np.random.Generator, press: float = 1.0) -> np.ndarray:
    """把一条真实笔迹沿路径铺下去，粗细不随纸钱大小变。"""
    seg = np.hypot(*np.diff(path, axis=0).T)
    s = np.concatenate([[0], np.cumsum(seg)])
    n = max(8, int(s[-1] * 2))
    u = np.linspace(0, s[-1], n)
    pts = np.stack([np.interp(u, s, path[:, 0]), np.interp(u, s, path[:, 1])], -1)
    tan = np.gradient(pts, axis=0)
    nor = np.stack([-tan[:, 1], tan[:, 0]], -1) / (np.hypot(*tan.T)[:, None] + 1e-6)
    dist, idx = cKDTree(pts).query(GRID.reshape(-1, 2), distance_upper_bound=HALF)
    ok = np.isfinite(dist)
    off = np.zeros(CELL * CELL)
    side = ((GRID.reshape(-1, 2)[ok] - pts[idx[ok]]) * nor[idx[ok]]).sum(1)
    start = rng.uniform(0, max(1.0, len(strip) - s[-1] - 1))
    along = (start + u[idx[ok]]) % (len(strip) - 1)
    ends = np.clip(np.minimum(u[idx[ok]], s[-1] - u[idx[ok]]) / 3.0 + 0.35, 0, 1)  # 起笔收笔轻一点
    miss = dist[ok] - np.abs(side)
    off[ok] = map_coordinates(strip, [along, side + HALF], order=1) * ends * press * (miss < 1.0)
    return off.reshape(CELL, CELL)


def coin(diameter: float, pose: int, rng: np.random.Generator) -> np.ndarray:
    r = diameter * K / 2
    phi = np.pi * pose / POSES
    squash = max(abs(np.cos(phi)), 0.13)
    curl = 0.2 * np.sin(2 * phi) + rng.uniform(-0.03, 0.03)  # 薄纸翻的时候会弯
    c = CELL / 2
    wob = [(k, rng.uniform(0, 6.28), rng.uniform(0.3, 1.0) * 0.022 * r / k ** 0.5) for k in (2, 3, 5)]

    def place(x: np.ndarray, y: np.ndarray) -> np.ndarray:
        return np.stack([c + x, c + y * squash + curl * (x * x / r - r * 0.4)], -1)

    def rim(t: np.ndarray, scale: float = 1.0) -> np.ndarray:
        rr = r * scale + sum(a * np.sin(k * t + p) for k, p, a in wob)
        return place(rr * np.cos(t), rr * np.sin(t))

    h = r * 0.27
    corners = [(-h, -h), (h, -h), (h, h), (-h, h)]
    corners = [(x + rng.uniform(-0.6, 0.6), y + rng.uniform(-0.6, 0.6)) for x, y in corners]

    # 纸面：比墙白一点，带墙上的斑驳；和线对不太齐，边上毛一点
    big = Image.new("L", (CELL * 4, CELL * 4), 0)
    d = ImageDraw.Draw(big)
    d.polygon([tuple(p * 4) for p in rim(np.linspace(0, 2 * np.pi, 120)) + rng.uniform(-0.9, 0.9, 2)], fill=255)
    side = [np.linspace(corners[i], corners[(i + 1) % 4], 8) for i in range(4)]
    d.polygon([tuple(p * 4) for p in np.concatenate([place(e[:, 0], e[:, 1]) for e in side])], fill=0)
    mask = np.asarray(big.resize((CELL, CELL), Image.LANCZOS), float) / 255
    mottle = crop(MOTTLE, rng)
    mask = np.clip(mask * 1.25 - 0.12 + np.clip(mottle, -14, 14) / 90 * (mask < 0.98), 0, 1) * (mask > 0.05)
    paper = np.clip(229 + mottle * 0.75, 196, 246)

    # 暗部：一侧擦几下炭笔
    lean = rng.uniform(0, 6.28)
    away = ((GRID[..., 0] - c) * np.cos(lean) + (GRID[..., 1] - c) / squash * np.sin(lean)) / r
    rub = crop(RUB, rng) * np.clip(away * 1.1 - 0.05, 0, 0.8) * mask * (0.75 + 0.5 * (1 - squash))

    # 线：外圈两笔接起来、接头错开；方孔四笔；大的再补一段叠线
    t0 = rng.uniform(0, 6.28)
    cut = t0 + rng.uniform(2.6, 3.6)
    ink = np.zeros((CELL, CELL))

    def add(line: np.ndarray) -> None:
        nonlocal ink
        ink = 1 - (1 - ink) * (1 - np.clip(line, 0, 1))

    bold = BOLD[rng.integers(2)]
    add(lay(rim(np.linspace(t0 - 0.12, cut + 0.1, 90)), bold, rng, 1.05))
    add(lay(rim(np.linspace(cut - 0.08, t0 + 2 * np.pi + 0.05, 90), rng.uniform(0.975, 1.02)), BOLD[rng.integers(2)], rng, 0.92))
    for e in side:
        a, b = e[0], e[-1]
        over = (b - a) * rng.uniform(0.02, 0.12)
        line = np.linspace(a - over * 0.5, b + over, 12)
        add(lay(place(line[:, 0], line[:, 1]), BOLD[rng.integers(2)] if diameter > 30 else FAINT[rng.integers(2)], rng, 0.85))
    if diameter > 30:
        a = rng.uniform(0, 6.28)
        add(lay(rim(np.linspace(a, a + rng.uniform(0.9, 1.9), 50), 0.86), FAINT[rng.integers(2)], rng, 0.8))

    dark = 1 - (1 - ink) * (1 - rub * 0.75)
    alpha = 1 - (1 - mask * 0.93) * (1 - ink)
    rgb = paper[..., None] * (1 - dark[..., None]) + INK * dark[..., None]
    return np.dstack([rgb, alpha * 255]).clip(0, 255).astype(np.uint8)


def main() -> None:
    sheet = np.zeros((CELL * len(SIZES), CELL * POSES, 4), np.uint8)
    for row, size in enumerate(SIZES):
        rng = np.random.default_rng(1100 + row)
        for pose in range(POSES):
            sheet[row * CELL:(row + 1) * CELL, pose * CELL:(pose + 1) * CELL] = coin(size, pose, rng)
    Image.fromarray(sheet).save(ART / "paper_coins.png")


if __name__ == "__main__":
    main()
