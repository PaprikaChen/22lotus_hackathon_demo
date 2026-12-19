# 脚步与落地音效来源

全部原始素材均为 **CC0**（公有领域），可商用、无需署名。以下记录便于追溯和替换。

## 跑步 `stone_soft_step_01–10.wav`

- 原始录音：SpliceSound《01-22 Footsteps, Tile, Slippers, Running》（拖鞋在瓷砖上跑）
  https://freesound.org/people/SpliceSound/sounds/260118/
- 从整段录音中自动检出 78 个落脚点，按"有落脚实感、无二次拍击、底噪低"挑出 10 个。
- 处理：以主撞击对齐起音、75 Hz 高通去隆隆声、截成 210 毫秒并余弦淡出、统一响度（峰值 −1 dBFS）。

## 落地 `stone_soft_land_01–04.wav`

每个变体三层叠加：

| 层 | 来源 | 处理 |
|---|---|---|
| 鞋底落地（主体） | SpliceSound《01-23 Footsteps, Tile, Slippers, Jumping & Scuffs》 https://freesound.org/people/SpliceSound/sounds/260117/ | 60 Hz 高通 |
| 体重闷响 | SpliceSound《01-13 Footsteps, Tile, Male Barefoot, Jumping》 https://freesound.org/people/SpliceSound/sounds/197400/ | 升调 12%、只留 45–1600 Hz，比主体低约 3 dB |
| 衣裙摆动 | Joao_Janz《Clothes & Fabrics Pack #1》中 493294、493408、493303、493300 https://freesound.org/people/Joao_Janz/packs/27772/ | 300 Hz 高通，峰值 −15 dBFS |

合成后截成 400 毫秒、淡出、峰值 −1 dBFS。

## 说明

- 当前文件由 Freesound 的高码率试听版（48 kHz Ogg）加工而来。登录 Freesound 可下载原始 WAV，用同一流程重做可再提升细节。
- 游戏内随机：`AudioStreamRandomizer` 不重复抽取，音高 ±6%、音量 ±1.5 dB（见 `scenes/levels/hallway_chase_audio.gd`）。
