# 撞击音效来源

全部原始素材均为 **CC0**（公有领域），可商用、无需署名。

## 匾额砸地 `plaque_slam_01–04.wav`

每个变体三层叠加，长 1.6 秒：

| 层 | 来源 | 处理 |
|---|---|---|
| 木头重击（主体，含余震） | kyles《door wood old heavy kick open good impact》 https://freesound.org/people/kyles/sounds/452609/ | 两次撞击轮流使用，变体 3、4 分别降调 6%、升调 5%；30 Hz 高通 |
| 闷重感 | craigsmith《S35-06 Battering ram bangs against heavy door》 https://freesound.org/people/craigsmith/sounds/675969/ | 降调 15%，只留 35–500 Hz，比主体低 4 dB；自动选择极性，避免低频互相抵消 |
| 砸在石地上的脆响 | craigsmith《S10-20 Heavy stone falling onto stone》 https://freesound.org/people/craigsmith/sounds/675741/ | 只取开头 150 毫秒，250 Hz 高通，比主体低 9 dB |

处理：以主撞击对齐起音，从 1.0 秒起余弦淡出；四个变体按开头 150 毫秒统一响度（与原合成音一致，约 −12 dB RMS），峰值不超过 −1 dBFS。

## 墙外坠落闷响 `wall_fall_thud.wav`

由上面的 `plaque_slam_02.wav` 改制，没有新素材：放慢到 0.82（连音高一起降），260 Hz 低通，峰值 −7.6 dBFS。
用在主屋的坠墙真相里（`scripts/narrative/mother_wall_truth_cutscene.gd`）。**还没有人试听确认过。**

## 说明

- 当前文件由 Freesound 的高码率试听版加工而来。登录 Freesound 可下载原始 WAV，用同一流程重做。
- 游戏内用 `AudioStreamRandomizer` 不重复抽取，音高 ±3%、音量 ±1.5 dB（见 `scenes/levels/hallway_chase_audio.gd`）。
