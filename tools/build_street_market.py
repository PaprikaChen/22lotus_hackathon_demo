"""把几段真实街市录音剪成主屋独白用的街声（闷着的 / 清楚的两版，等长、可循环）。

用法：python tools/build_street_market.py <录音目录> <输出目录> [试听文件]
录音目录里要有 barkers.mp3、candy.mp3、walk.mp3（来源见 assets/audio/sfx/street/SOURCES.md）。需要 ffmpeg、numpy、scipy。
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt, sosfiltfilt

RATE = 44100
PASS = 22.5  # 吆喝那段一遍多长；两遍接成一圈，第二遍退远、换成打糖的木槌在前
SEAM = 1.5


def load(path: Path, start: float, length: float) -> np.ndarray:
    raw = subprocess.run(["ffmpeg", "-v", "error", "-ss", str(start), "-t", str(length), "-i", str(path),
                          "-ac", "2", "-ar", str(RATE), "-f", "f32le", "-"], check=True, capture_output=True).stdout
    data = np.frombuffer(raw, np.float32).reshape(-1, 2).copy()
    need = int(length * RATE)
    return np.pad(data, ((0, max(0, need - len(data))), (0, 0)))[:need]


def band(x: np.ndarray, kind: str, hz: float, order: int = 2) -> np.ndarray:
    return sosfiltfilt(butter(order, hz, kind, fs=RATE, output="sos"), x, axis=0)


def level(x: np.ndarray, db: float) -> np.ndarray:
    return x * 10 ** (db / 20) / np.sqrt(np.mean(x ** 2))


def loopable(x: np.ndarray, length: float) -> np.ndarray:
    """尾巴叠回开头，等功率交叉淡化，循环处听不出接缝。"""
    n, s = int(length * RATE), int(SEAM * RATE)
    out = x[:n].copy()
    t = np.linspace(0, np.pi / 2, s)[:, None]
    out[:s] = x[:s] * np.sin(t) + x[n:n + s] * np.cos(t)
    return out


def edges(x: np.ndarray, seconds: float) -> np.ndarray:
    n = int(seconds * RATE)
    ramp = np.linspace(0, 1, n)[:, None] ** 2
    x = x.copy()
    x[:n] *= ramp
    x[-n:] *= ramp[::-1]
    return x


def save(x: np.ndarray, path: Path) -> None:
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", str(path)], check=True, input=x.astype(np.float32).tobytes())


def main() -> None:
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    calls = loopable(level(band(load(src / "barkers.mp3", 0.0, PASS + SEAM), "highpass", 170), -20), PASS)
    walk = loopable(level(band(load(src / "walk.mp3", 3.6, PASS * 2 + SEAM), "highpass", 170), -27), PASS * 2)
    candy = edges(level(band(load(src / "candy.mp3", 0.2, 12.8), "highpass", 200), -28), 2.5)
    candy *= np.array([1.0, 0.45])  # 木槌靠左
    far_calls = band(calls, "lowpass", 2200) * 0.5
    blend = np.ones((len(calls), 1))
    mix = np.concatenate([calls * blend, far_calls[:, ::-1]])
    # 两遍之间的响度差用 1.5 秒过渡，别一刀切
    s, n = int(SEAM * RATE), len(calls)
    ramp = np.linspace(0, 1, s)[:, None]
    mix[n:n + s] = calls[:s] * (1 - ramp) + far_calls[:s, ::-1] * ramp
    mix[:s] = far_calls[:s, ::-1] * (1 - ramp) + calls[:s] * ramp
    mix += walk
    at = int((PASS + 4.0) * RATE)
    mix[at:at + len(candy)] += candy
    mix = level(mix, -21)
    mix *= min(1.0, 10 ** (-2 / 20) / np.abs(mix).max())
    muffled = level(np.tile(sosfilt(butter(3, 520, "lowpass", fs=RATE, output="sos"), np.tile(mix, (2, 1)), axis=0)[len(mix):], (1, 1)), -29)
    save(mix, out / "street_market_open.ogg")
    save(muffled, out / "street_market_far.ogg")
    print("一圈 %.1f 秒，峰值 open %.2f / far %.2f" % (len(mix) / RATE, np.abs(mix).max(), np.abs(muffled).max()))
    if len(sys.argv) > 3:
        # 照游戏里的顺序拼：闷着 13 秒 → 变清楚 16 秒 → 8 秒散完
        t = np.arange(int(38 * RATE)) / RATE
        far = np.interp(t, [0, 2.6, 13, 14.8], [0, 1, 1, 0])[:, None]
        near = np.interp(t, [13, 14.8, 29, 37], [0, 1, 1, 0])[:, None]
        idx = np.arange(len(t)) % len(mix)
        save(muffled[idx] * far + mix[idx] * near, Path(sys.argv[3]))


if __name__ == "__main__":
    main()
