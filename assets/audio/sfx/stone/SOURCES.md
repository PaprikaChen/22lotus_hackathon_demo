# 石头音效来源

原始素材为 **CC0**（公有领域），可商用、无需署名。

## 石像下巴滑开 `stone_chin_slide.wav`

用在 courtyard_02 石像暗格画中画：点眉心后下巴向下滑的那 0.9 秒（`scenes/ui/statue_compartment_view.tscn` 的 `ChinSlideSound`）。

| 来源 | 取段 | 处理 |
|---|---|---|
| Breviceps《Opening the sarcophagus》（推开石棺盖） https://freesound.org/people/Breviceps/sounds/457529/ | 4.33–5.58 秒（第四次推动） | 40 Hz 高通；开头 40 毫秒、结尾 180 毫秒余弦淡入淡出 |

这一段先是约 0.9 秒的石头摩擦，到 0.9 秒左右有一下低沉的“落定”，正好对上下巴滑到底。

响度：有声部分约 −24 dB RMS，落定那下约 −16 dB，峰值 −1 dBFS（与脚步、木鱼一档）。长 1.25 秒，48 kHz 单声道 16 位。

## 备选（没进工程）

同一条录音里另外两段：2.83–3.90 秒（匀速摩擦、慢慢停）、5.74–6.80 秒（中途顿一下）。想换就用同样的处理重切。

## 说明

- 当前文件由 Freesound 的高码率试听版加工而来。登录 Freesound 可下载原始文件，用同一流程重做。
