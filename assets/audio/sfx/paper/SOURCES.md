# 纸张音效来源

原始素材为 **CC0**（公有领域），可商用、无需署名。

## 翻笔记纸 `paper_page_turn.wav`

用在 courtyard_02 药圃笔记：对白从第一页翻到第二页时（`PaperOverlay/Root/PageTurnSound`）。

| 来源 | 取段 | 处理 |
|---|---|---|
| xkeril《Turning page (heavy paper)》（翻厚纸） https://freesound.org/people/xkeril/sounds/856497/ | 0.36–0.76 秒（第一次翻页） | 80 Hz 高通；开头 20 毫秒、结尾 80 毫秒余弦淡入淡出 |

先是一下沙沙的掀纸声，约 0.2 秒处纸落下“啪”一声轻响。

响度：有声部分约 −24 dB RMS，峰值约 −6 dBFS（比石头和木鱼轻一档）。长 0.4 秒，48 kHz 单声道 16 位。

## 撕药签 `slip_tear.wav`

用在 interior_01 书案上没打开的药包：“安神花”药签撕过头、整张揭下来的那一下（`scenes/ui/sealed_packet_view.tscn` 的 `PeelSound`）。

| 来源 | 取段 | 处理 |
|---|---|---|
| gusgus26《tear paper slow.wav》（慢慢撕纸） https://freesound.org/people/gusgus26/sounds/121200/ | 0.10–0.80 秒 | 双声道合成单声道；80 Hz 高通；开头 15 毫秒、结尾 80 毫秒余弦淡入淡出；整体提高约 3.6 dB |

由轻到重撕约 0.44 秒后断开，和药签完全离开药包的时间大致对上；断开后 0.1 秒左右有一下纸落的轻响。

响度：撕的部分约 −23 dB RMS，和翻页声一档。长 0.7 秒，48 kHz 单声道 16 位。用户 2026-12-24 从四条里选定。

## 翻页声备选（没进工程）

IENBA《Page Turn》 https://freesound.org/people/IENBA/sounds/656546/ （CC0）里干净的四次翻书页：第一次（0.02–0.44 秒，带一下脆响）和第四次（4.03–4.52 秒，较长的一声唰）。

## 说明

- 两个文件都由 Freesound 的高码率试听版加工而来。登录 Freesound 可下载原始文件，用同一流程重做。
