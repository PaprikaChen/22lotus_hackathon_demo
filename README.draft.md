<div align="center">

# 二十二莲境 · *22 Lotus Realms*

**一款以明清深宅为舞台的 2.5D 中式心理恐怖叙事解谜游戏**
*A 2.5D Chinese psychological horror game about a house built to keep a woman in.*

![Godot 4.4](https://img.shields.io/badge/Godot-4.4-478CBF?logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-typed-355570)
![Status](https://img.shields.io/badge/status-Act%202%20demo-8a5a44)

[中文](#中文) · [English](#english)

<!-- DEMO VIDEO: 把视频拖进 GitHub 网页编辑器生成的链接放在这里，或换成 B 站 / YouTube 封面链接 -->
<!-- Replace with the GitHub-hosted video URL, or a thumbnail linking to Bilibili / YouTube -->
**▶ [实机演示 / Gameplay Demo](VIDEO_LINK_HERE)**

</div>

---

<a id="中文"></a>

## 中文

### 关于游戏

少女丽娘被困在杜府深宅里。她想逃出去——翻墙、钻狗洞、走水路。
可每一条路的尽头，都有一只小小的、刻在墙上的山鸟。

那是她的母亲留下的。很多年前，母亲也试过同一条路。

《二十二莲境》融合**横版平台跳跃、轻量环境解谜与叙事探索**，以中式复古元素与梦核（dreamcore）意象构建一座既熟悉又失真的院落。玩家每一次逃跑的失败，都会揭开这座院子的一层真相，也一步步走近一个关于母女、禁锢与成长的故事。

### 核心玩法

- **探索与调查**：在长卷式的院落中前行，调查物件、偷听对话，在分支选择中拼出被隐藏的过去。
- **梦隙（DreamGap）**：按住 `Shift`，世界慢到 25%，而你仍以正常速度行动——在梦与现实的缝隙里穿过原本无法通过的地方。
- **环境解谜**：三重旋锁、顺序机关、需要特定线索或信物才能打开的门。
- **梦奁**：收集记忆信物。同一件信物会随剧情推进改变它的描述——你对它的理解，就是故事的进度。
- **皮影戏**：在一个十幕的皮影舞台上，亲手把皮影拖上台，演出一段被反复讲述的往事。

### 技术亮点

这个 Demo 由我主导设计与架构，并与 AI 编程工具（Claude Code + Godot MCP）协作实现。

- **局部时间缩放**：减速不碰 `Engine.time_scale`。世界对象主动拉取被缩放的 delta，玩家、UI 与演出天然不受影响。
- **读档不重播演出**：每个关卡的 StoryDirector 把剧情节点拆成“现场演出”与“幂等恢复”两条链路，读档只摆终态。
- **版本化存档**：多存档槽、临时文件安全写入、旧存档自动迁移；剧情 Flag 分为持久层与会话层。
- **数据 / 状态 / 存档三分**：叙事文案存在 Resource 里，存档只记录状态——文案怎么改都不会破坏旧存档。
- **双移动模式**：同一套玩家代码由关卡配置在横版与 2.5D 纵深之间切换，其他系统完全不感知。
- **可测试**：`tests/` 下有灰盒测试房与可 headless 运行的自动化回归测试，自行报告 PASS / FAIL。
- **AI 协作规范**：用 [AGENTS.md](AGENTS.md) 与 [CLAUDE.md](CLAUDE.md) 约束 AI 的修改边界——叙事、关卡构成、恐怖节奏与美术方向由人决定，AI 负责实现与验证。

更多细节见 [ARCHITECTURE.md](ARCHITECTURE.md)。

### 运行

1. 安装 [Godot 4.4](https://godotengine.org/download)（标准版，非 .NET）。
2. 用 Godot 打开本仓库根目录的 `project.godot`。
3. 按 `F5` 运行，从主菜单开始新游戏。

| 操作 | 按键 |
| --- | --- |
| 移动 | `A` / `D` 或 `←` / `→` |
| 跳跃 / 推进文字 | `Space` |
| 梦隙（减速） | `Shift` |
| 交互 | `E` |
| 梦奁 | `Tab` |
| 暂停 | `Esc` |

### 项目状态

第二幕 Demo 可完整游玩，正在持续开发中。

---

<a id="english"></a>

## English

### About

Liniang is trapped inside the deep courtyards of the Du household. She wants out — over the wall, through the dog hole, down the waterway.
But at the end of every route, there is a tiny mountain bird carved into the stone.

Her mother left them there. Years ago, her mother tried the very same paths.

*22 Lotus Realms* blends **side-scrolling platforming, light environmental puzzles and narrative exploration**, building a familiar-yet-distorted courtyard out of Chinese retro aesthetics and dreamcore imagery. Every failed escape peels back another layer of the house — and draws the player closer to a story about mothers and daughters, confinement, and growing up.

### Gameplay

- **Explore & investigate** — walk through scroll-painting courtyards, examine objects, eavesdrop, and piece together a hidden past through branching choices.
- **DreamGap** — hold `Shift` to slow the world to 25% while you keep moving at full speed, slipping through the gap between dream and reality.
- **Environmental puzzles** — a triple rotary lock, sequence mechanisms, and doors that open only for the right clue or keepsake.
- **The Memory Box** — collect keepsakes whose descriptions change as the story advances; your understanding of each object *is* your progress.
- **Shadow play** — on a ten-act shadow-puppet stage, drag the puppets on yourself and perform a story that has been retold too many times.

### Technical Highlights

I led the design and architecture of this demo and built it in collaboration with AI coding tools (Claude Code + Godot MCP).

- **Local time scaling** — slow-time never touches `Engine.time_scale`; world objects pull a scaled delta, so the player, UI and cutscenes are unaffected by construction.
- **Loading never replays cutscenes** — each level's StoryDirector splits every story beat into a live path and an idempotent restore path; loading a save only applies end states.
- **Versioned saves** — multiple slots, temp-file safe writes, automatic migration of old saves; two-layer (persistent / session) story flags.
- **Data / state / save separation** — narrative text lives in Resources, saves store only state, so rewriting text never breaks old saves.
- **Two movement modes** — the same player code switches between side-scrolling and 2.5D depth movement per level; no other system knows which is active.
- **Tested** — greybox test rooms and headless automated regression tests under `tests/` that self-report PASS / FAIL.
- **Human–AI working agreement** — [AGENTS.md](AGENTS.md) and [CLAUDE.md](CLAUDE.md) define what the AI may change: narrative, level composition, horror pacing and art direction stay human decisions; the AI implements and verifies.

See [ARCHITECTURE.md](ARCHITECTURE.md) for details (in Chinese).

### Running

1. Install [Godot 4.4](https://godotengine.org/download) (standard, not .NET).
2. Open `project.godot` at the repository root.
3. Press `F5` and start a new game from the main menu.

| Action | Key |
| --- | --- |
| Move | `A` / `D` or `←` / `→` |
| Jump / advance text | `Space` |
| DreamGap (slow time) | `Shift` |
| Interact | `E` |
| Memory Box | `Tab` |
| Pause | `Esc` |

### Status

The Act 2 demo is fully playable; development is ongoing.

---

## 版权 / Copyright

© 2026 PaprikaChen. All rights reserved.

本仓库公开仅供展示与学习参考。游戏的剧情、角色、美术、音频等内容未经许可不得使用或再发布。
第三方插件（`addons/`）遵循其各自的许可证。

This repository is public for portfolio and reference purposes only. The story, characters, art and audio may not be used or redistributed without permission. Third-party plugins under `addons/` are covered by their own licenses.
