# 街市声来源

全部原始素材均为 **CC0**（公有领域），可商用、无需署名。

## 墙外街市 `street_market_open.ogg`（清楚）/ `street_market_far.ogg`（闷着，像隔着墙）

用在主屋坠墙真相前面的黑屏独白里（`scripts/narrative/mother_monologue.gd`）。两版等长（45 秒一圈，可循环）、从同一刻一起放，中途交叉淡化。

| 层 | 来源 | 处理 |
|---|---|---|
| 摊贩吆喝（主体） | mycompasstv《Muslim market barkers Xi'an China》 https://freesound.org/people/mycompasstv/sounds/474564/ | 取 0–24 秒，170 Hz 高通；放两遍，第二遍 2.2 kHz 低通、小一半、左右对调（退远） |
| 脚步、人声的底子 | kyles《market walk good detail calm quiet less bg traffic voices steps activity Beijing, China》 https://freesound.org/people/kyles/sounds/452405/ | 取 3.6–50 秒，170 Hz 高通去掉车声低频，比吆喝低 7 dB |
| 木槌打糖 | mycompasstv《Hammering Candy at food stall》 https://freesound.org/people/mycompasstv/sounds/474563/ | 取 0.2–13 秒（18 秒之后有喇叭声，避开），只在第二遍出现，靠左 |

闷着那版 = 清楚那版过 520 Hz 低通，再压低 8 dB。脚本：`tools/build_street_market.py`。

## 说明

- 由 Freesound 的高码率试听版加工而来。登录 Freesound 可下载原始文件，用同一脚本重做。
- 下载过、没用上：mycompasstv《Muslim Street Market Xi'an》 https://freesound.org/people/mycompasstv/sounds/474565/ （CC0，未放进项目）。
- 都是现代录音。用频谱图避开了明显的喇叭声；2026-12-23 用户同意后接进 `interior_01`。
