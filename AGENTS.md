# AGENTS.md — 《二十二莲境》Agent 开发规范

本文件是所有 Agent 修改本项目前必读的规范。内容基于项目**当前真实状态**编写，
随项目演进保持更新。与 `CLAUDE.md` 冲突时，以本文件中更具体的规则为准。

---

## 0. 项目现状快照（2026-08-30，勿凭猜测推翻）

- 引擎：Godot 4.4.1-stable，Forward Plus。
- 主场景：`res://scenes/ui/MainMenu.tscn`。
- Autoload（除插件外）：
  - `SaveManager` → `scripts/autoload/save_manager.gd`
  - `WorldTimeManager` → `scripts/autoload/world_time_manager.gd`
  - `StoryFlagManager` → `scripts/autoload/story_flag_manager.gd`
  - `MemoryManager` → `scripts/autoload/memory_manager.gd`
  - `GalleryManager` → `scripts/autoload/gallery_manager.gd`（画廊 CG 收集，
    **跨存档槽**，落盘在全局 `user://gallery.json`，不进存档槽格式）
  - `_mcp_game_helper` → godot_ai 插件基础设施，勿动。
  - `MCPRuntimeServer` → godot_mcp_toolkit 插件基础设施，勿动。
- 已实现并可运行的系统：
  - 玩家平台移动：`scenes/player/player.gd`（CharacterBody2D，移动/跳跃/重力
    /出生点/respawn/轻量状态枚举/带来源输入锁/移动模式开关）。子组件：
    `scenes/player/dream_gap_ability.gd`（DreamGap 输入与 UI 信号门面）、
    `scenes/player/interaction_detector.gd`（交互目标选择）。
  - 世界变慢（DreamGap）：`WorldTimeManager`，**方案 A：局部时间倍率**。
    从未使用 `Engine.time_scale`，不要引入它。含 `reset_state()`
    （读档/切场景/死亡时强制恢复，LevelBase 和 SaveManager 会调用）。
  - 存档/读档：`SaveManager`，3 个槽位，JSON 写入 `user://save_slot_%d.json`。
    含 `save_version`（当前 2，旧档读为 0/1 并自动迁移）、临时文件安全写入、
    `story_flags` 汇总。
  - 剧情 Flag：`StoryFlagManager`（persistent/session 两层，接入存档）。
  - 梦奁（记忆信物）：`MemoryManager`（Autoload）管理运行时状态；静态数据为
    `resources/memories/*.tres`（MemoryEntry/MemoryStage Resource，
    `scripts/memory/`）；UI 为 `scenes/ui/memory_box_ui.tscn`（Tab 开关、
    Esc 关闭、开启时暂停世界并锁玩家输入）+ `memory_toast.tscn`（队列提示）。
    存档字段 `memories` 只存 {unlocked, current_stage, unread_state}，
    绝不存文案。信物 id 一经入档不得改名；同一信物剧情推进用
    `advance_memory()` 换阶段，禁止建重复道具。
  - 交互：`scripts/components/interactable.gd`（Interactable 基类：优先级/
    一次性/Flag 门槛/替代反馈/调查状态 UNSEEN·SEEN·UPDATED）+ 玩家 InteractionDetector。
  - 受减速影响的对象：`scenes/components/moving_platform.gd`（AnimatableBody2D）、
    `scenes/components/test_enemy.gd` —— 均通过主动调用
    `WorldTimeManager.get_scaled_delta(delta)` 接入，**不是 Group、不是遍历场景树**。
    新对象改用 `scripts/components/dream_affected_component.gd` 统一接入。
  - 移动模式：`scripts/globals/movement_mode.gd`（`MovementMode.Mode`：
    `SIDE_SCROLL` / `DEPTH_2_5D`）。**由关卡决定**：LevelBase 的
    `movement_mode` 导出属性在 `_ready` 里下发给玩家，禁止用场景名判断。
    SIDE_SCROLL 是默认值，是原有横版路径，一行未改；DEPTH_2_5D 下 y 变成
    纵深轴、无重力无跳跃、body 切 `MOTION_MODE_FLOATING`、纵深速度
    `depth_move_speed` 远低于 `move_speed`。只有移动代码知道这个枚举，
    存档/信物/交互/对话/切场景一律不许感知。验证房见
    `tests/whitebox_25d/`。
  - 关卡基类：`scenes/levels/level_base.gd`（LevelBase：出生点/存档恢复/
    进关重置 DreamGap 与 session flags/移动模式下发/生命周期钩子）。
  - 章节关卡：`scenes/levels/old_courtyard.tscn/.gd`（旧院灰盒，三个
    **一屏宽（1152px）**探索区域同场景，相机每区固定，走到窗口右缘切换）。
    区域流转由 `scripts/components/area_flow_controller.gd` 管理，**双向**：
    右缘 ExitTrigger 前进（落在下一区左侧 SpawnPoint）、左缘 ExitTriggerLeft
    后退（落在上一区右侧 SpawnPointRight），淡入淡出+传送+相机 limit，
    输入锁来源 "area_switch"；首区无左触发器、末区无右触发器。每个区域挂
    `exploration_area.gd`（局部坐标+相机边界，默认一屏宽，拖动区域节点即可
    整体搬移）；纯文本剧情物用 `text_interactable.gd`（文案存节点导出属性）。
  - 对话/交互文本框：`scenes/ui/dialogue_box.tscn/.gd`（屏幕底部半透明框，
    左侧可选立绘位，**分页显示**：`show_text(text, portrait, speaker)` 按行
    拆成句子，空格/ui_accept 逐句推进，末句后自动关闭并发 `closed` 信号；
    显示期间用 `begin_interaction(&"dialogue_box")` 锁玩家，空格不会触发
    跳跃）。**所有**交互与对话文字统一走这个框，禁止各处自画浮动文字。
    "读完文字后触发某事"（如旧院侧窗进屋）监听 `closed` 信号 + pending 标记。
  - 表现层示例：`scripts/components/slow_time_visual_test.gd`（CanvasModulate，
    纯 Signal 单向监听）、`scripts/components/slow_time_debug_ui.gd`（调试 Label）。
  - 关卡：`scenes/levels/test_level.gd`（存读档测试）、
    `scenes/levels/dream_platforming_test.gd`（平台跳跃测试，含 LevelPhase 枚举、
    出生点、DeathZone）—— 两者为旧结构，暂未迁移到 LevelBase。
  - UI：`scenes/ui/main_menu.gd`、`scenes/ui/save_slot_menu.gd`（所有文件 I/O
    经 SaveManager，UI 不直接碰文件系统）。
  - 玩家设置：`scripts/globals/game_settings.gd`（preload 使用，非 autoload）管
    音效 = Master 总线音量（项目没分 BGM/SFX 总线）与语言，经
    `SaveManager.read_global/write_global` 存 `user://settings.json`；主菜单
    `_ready` 读盘应用。英文暂未开放（`AVAILABLE_LOCALES` 只有 zh）。入口是主菜单
    第四条「设置」布条 → `scenes/ui/settings_panel.tscn`（盖在主菜单上）。
    布条图 `beginpage/settings_placeholder.png` 是用「新游戏」底条抹字重写的
    **占位图**，等美术出正式图后同格式（1472×648 全幅透明）替换。
  - 主菜单动效：选中布条缓慢呼吸缩放，主菜单在场时关掉
    `gui_snap_controls_to_pixels`（否则全屏立绘缩放时原点逐像素跳，看着在颤）。
    云雾层 Smoke 固定显示 `beginpage_smoke_1.png`，与 TreeFront 一起保持静止。Background 上的
    `menu_sky.gdshader` 补掉底图右侧墙头上方的静止云影，若换干净底图应撤掉该材质。
  - 测试场景：`tests/`（movement / player_visual / dream_gap / interaction /
    save_load / memory_box 单项 + integration 综合灰盒关卡 +
    old_courtyard / courtyard_01 / interior_02 关卡回归 +
    rotary_lock_view 肉眼检查房 + `whitebox_25d/`、`bg_pacing/`、
    `chase_whitebox/`（走廊追逐战白盒：陷阱教学 → 窗户触发家丁追逐 →
    引怪入陷阱反杀，编排在房间脚本里，正式关归 StoryDirector）验证房；
    自动断言打印 `[TEST:*] PASS/FAIL`，无头模式自动退出）。
    `tests/helpers/` 里的钥匙/门/存档点是新交互物的参考实现。
- 叙事编排：`scripts/narrative/`（`StoryDirector` / `Cutscene` / `StoryNPC`
  三个基类）。每个正式关卡挂一个自己的 Director（普通节点，**不是 Autoload**），
  剧情因果链集中在那里。首个实现：
  `scenes/levels/old_courtyard_story_director.gd`。详见第 5.5 节。
- 正式交互物组件：`scripts/components/` 下的 `story_door.gd`（StoryDoor）、
  `memory_pickup.gd`、`flag_pickup.gd`、`save_point.gd`、`text_interactable.gd`、
  `level_exit.gd`（去下一关）、`follow_camera.gd`（横版跟随相机）。
  门槛（`required_flag` / `required_memory`，两个都填就都要满足）在
  `Interactable` **基类**里，不要在子类里重复实现。
- courtyard_01 尾部小关卡（2026-08-28）：走到场景尾部后回不了头，门上一把
  三重旋锁挡住去 courtyard_02 的路。**全部数值集中在
  `scripts/globals/inner_gate_lock_config.gd`（InnerGateLockConfig）**——
  触发/重置/硬边界/重生 x、22.5° 档位与半档阈值、各段时长、谜底序列、
  解锁 Flag 名，别在别处再抄一份。组成：
  - `scripts/components/backtrack_trap.gd`（BacktrackTrap）：x>=7900 一次性
    激活、x<=7800 黑幕重置回 x=8300、x=7750 硬边界墙（开关 StaticBody2D 的
    碰撞层，**不每帧改玩家坐标**）。输入锁来源 `backtrack_reset`。
    激活时 Director 给相机挂一道**走过就落闸**的左闸门
    （`FollowCamera2D.arm_left_gate_latch(7700)`）：等画面最左侧自己走到 7700
    才落闸，边界正好压在当前画面左缘上，画面不会跳；之后西边的视野也让不回来。
    **它和西侧杂草共用 FollowCamera2D 的同一层闸门**，所以解锁时不能
    `release_left_gate()`，要撤掉待落闸门 + 重跑 `_apply_west_passage()`
    把边界交还给杂草的规则。
    被送回来的那句字幕只出第一次（`reset_text_once`），之后直接黑幕重生；
    首次走进尾部区域不出字幕。
    Director 解锁后调 `disarm()`，旧触发器留在场景里也不再生效。
    三层的**原点是顺时针方向的硬停点**（`InnerGateLockConfig.MAX_DETENT_INDEX = 0`）：
    从 0 档只拨得动逆时针（给玩家方向暗示），拨出去之后可以顺时针拨回来但
    停在原点、不越过去。
    门（`Props/ToNextLevel`）的交互点在 x=9000，门后 `Terrain/InnerGateBlocker`
    是**永久**实体阻挡：锁右边那片地方玩家永远走不进去，**开锁即自动跳转
    courtyard_02**（Director 的 `_enter_inner_courtyard()` → 关卡的
    `go_to_next_level()`，幂等）。已解锁时重进本关按 E 也走同一条路。
  - `scripts/ui/screen_fade.gd` + `scenes/ui/screen_fade.tscn`（ScreenFade，
    layer 95）：**项目唯一可复用的全屏淡入淡出**，`fade_out()` / `fade_in()`
    均可 await，重入自动掐掉上一个 Tween。只管画面黑白，不锁玩家不切场景。
  - `scripts/ui/rotary_lock_ui.gd`（RotaryLockUI）+ `rotary_lock_ring.gd`
    （RotaryLockRing）+ `scenes/ui/rotary_lock.tscn`（layer 70）：三层共用
    同一个 ring 脚本（四叶草 / 圆环 / 瓷瓶三种占位画法），命中按
    内→中→外询问 `contains_point()`，外层花瓣不遮挡里层；判定依据是
    **逐档输入序列**（层 / 方向 / 档数），不是最终角度。换正式美术只需给
    ring 的 `visual_texture` 挂图，旋转逻辑不动；音效是两个独立
    AudioStreamPlayer（`detent_sfx` / `unlock_sfx`，**当前无素材，安全静默**）。
    界面右下角有高亮“跳过谜题”；点击后必须复用正常成功链路发 `solved`，
    仍由 Director 写 Flag 和切关，UI 不得自行改剧情状态。
  - 门本身仍是 `LevelExit`：`required_flag` = `courtyard_01.inner_gate_unlocked`，
    锁着时按 E 走基类的 blocked 路径 → Director 接 `interaction_blocked`
    弹锁界面；`solved` → Director 写 Flag（**唯一写它的地方**）→
    `_apply_inner_gate_lock()` 摆终态。读档恢复走同一条路。
  - 回归：`tests/test_courtyard_01.gd`（陷阱 / 档位 / 判定 / 门槛，headless
    可跑）；`tests/test_rotary_lock_view.tscn` 是占位视觉的肉眼检查房。
- 箱笼碎片 / 两次翻墙（2026-11-16，灰盒，台词全部占位）：流程见
  `DEMO_STORY_FLOW.md` c01 表第 5a、11–15 步，c02 表第 5a 步，c03 表第 9a、10a–10e 步。
  - **c01 第一次**（`courtyard_01_story_director.gd`）：Flag
    `courtyard_01.cat_encountered` / `wall_examined` / `wall_attempt_finished`。
    墙下固定着 `Props/WestWall/BoxSkeleton`（箱子的底座 + 后板，和 c03 同一副；纯静态、一直显示，
    画在大木板后面）。
    调查墙根 → 【山鸟刻记】、`Props/WestWall/BigFragment` 可踩 → 站上去 → 裂开
    （`BoxCollapsed` 碎木头）→ 家丁限时三选一。过关：写 `wall_attempt_finished`、交还操作，
    墙下亮出 `Props/WestWall/FragmentPickup`（箱子碎片拾取物，见下）→ 按 E 画中画 → 再按一下 →
    梦奁 `travel_trunk_fragment` 阶段 0 + 一次性 Tab 用法提示。“木板收没收”只看
    `MemoryManager.has_memory(travel_trunk_fragment)`，不另记 Flag。
  - **前置条件**：`wall_attempt_finished` 且木板已收下之前 `InnerGateTrap` 处于
    `disarm()`，旋锁门按 E 只给一句念头、不弹锁；之后 `arm()` 并正常弹锁。
    开锁后仍由 `_apply_inner_gate_lock()` 永久撤掉陷阱。
  - 家丁限时三选一：`scenes/levels/courtyard_01_guard_encounter.gd`（RefCounted），
    倒计时从 DialogueBox 进入选择态开始算（`guard_choice_seconds`，默认 7），超时 = 不作声。
    选错 → `Cutscenes/GuardCaught`（`scripts/narrative/guard_caught_cutscene.gd`，
    演完停在全黑）→ Director 送回 SpawnPoint、木板复原、亮起。会话级 Flag
    `courtyard_01.guard_caught_once` 控制重来时先给猫叫提示。
  - 本关 `Bgm` 暂时 `autoplay_on_ready = false`（2026-11-16 用户要求先停掉）。
  - **c02 第二块**：`Props/BoxFragment`（箱子碎片拾取物，x2600 占位），收下写
    Flag `courtyard_02.box_fragment_taken`，`advance_memory` 到阶段 1。`ToCourtyard03` 的
    `required_flag` 就是这个 Flag：没捡之前碰到出口只给一句念头、不切关。
  - **c02 药圃笔记 = 石像暗格**（2026-12-20，PSD「第2次循环（主屋）」）：替换了原来的
    `Props/notebook`（花旁纸片）。`Props/StatueCompartment`（`scenes/props/courtyard_02/statue_compartment.tscn`，
    脚本 `scripts/components/statue_compartment_spot.gd`，继承 Interactable，不挂 class_name，
    x3700 对着三尊石像中间那尊）→ 按 E 锁输入（来源 `statue_compartment_inset`）→ 子节点
    `InsetView`（`scenes/ui/statue_compartment_view.tscn`，CanvasLayer 45，布局同箱子碎片画中画）
    → 鼠标点眉心机关（外圈有呼吸的提示光圈 `BrowGlow`，shader `assets/shaders/hint_ring_glow.gdshader`，
    按下后收掉）→ 下巴机关向下滑开、停在下面不消失（Frame 裁掉伸出画框的部分）→ 暗格露出 →
    点纸卷 → 收起、还输入 → 发
    `note_found` 再发 `text_requested(display_text)`（笔记原文在节点的 `display_text` 上，关卡照常
    送进对白框）。Director 接 `note_found`：写 Flag `courtyard_02.herb_note_found`、铺
    `PaperOverlay`，两页纸张图（`PaperNote` / `PaperNotePage2`，素材 `herb_note_page_1/2.png`）
    听对白框 `line_shown` 按 `HERB_NOTE_PAGE_START_LINES` 翻页，对白关掉时收起、复位并断开监听；
    两页一直叠着铺（当前页 z_index 1、原色；另一页 z 0、压暗 `PAPER_BACK_PAGE_TINT` 垫在后面，
    靠两张素材本身的错位露出边角，提示有两页），真换页时放 `PaperOverlay/PageTurnSound`；
    下巴起滑时放画中画里的 `ChinSlideSound`（机关被打断就停）。两个音效都是 CC0 录音，来源见
    `assets/audio/sfx/stone/SOURCES.md`、`assets/audio/sfx/paper/SOURCES.md`；
    字幕引号用“”，署名“云游”（母亲笔名）。笔记对白关掉的同一刻（`_on_herb_note_closed()`）三尊石像
    换成睁眼的：`Background/StatuesEyesOpen`（`statues_eyes_open.png`，从中景同位置裁出、只有眼睛
    不同，z -1 盖在 Backdrop 上、FlowerRig 照旧画在它前面），看笔记时纸张图底下仍是闭眼，收起才换；
    读档按 Flag `set_revealed(true)` 并保持睁眼。画中画里 E / Esc 离开，
    按过眉心就算打开。素材与 PSD 位置：`assets/art/sprites/interactables/courtyard_02/statue_compartment/`。
  - **箱子碎片拾取物**（2026-12-20）：`scenes/components/box_fragment_pickup.tscn`
    （`scripts/components/box_fragment_pickup.gd`，继承 Interactable，不挂 class_name）。
    按 E 或鼠标左键点地上那块（`click_to_open`，默认开；判定框 = 贴图外框各放宽
    `click_padding` 12 px；和按 E 同一套条件：玩家交互检测的当前目标正是这一块、玩家没被锁，
    离得远点中也不算；在 `_unhandled_input` 里接，GUI 先吃掉的点击不算）→ 锁输入（来源 `box_fragment_inset`）→ 子节点 `InsetView`
    （`scenes/ui/fragment_inset_view.tscn`，CanvasLayer 45，横向居中、纵向按 PSD 位置，
    缩放 0.6）弹出画中画 → 再按 E / 点鼠标左键 → 收起、还输入、发 `collected`。
    Flag / 梦奁 / 台词全由 Director 接 `collected` 处理。贴图 `ground_texture` /
    `inset_texture` 在关卡场景里填（`assets/art/sprites/interactables/courtyard_03/wall_box/`）。
    藏起来时 `can_interact()` 为 false（碰撞开关不一定补发 area_exited，靠这条让提示跟着消失）。
  - **香炉记忆第三块**：`courtyard_03_incense_memory_story_director.gd` 的
    `_grant_box_fragment()`，三段看完、回主庭院前发放：先一句对白 → 关卡根节点
    `FragmentInsetView`（同一个画中画场景）弹出盖子（`box_fragment_inset` = 画中画 3）→
    再按一下收下 → Flag `courtyard_03.box_fragment_taken`、阶段 2 → 后一句。整段锁着
    输入、必经；幂等，`_granting_fragment` 防重入。
  - **c03 第二次**（`courtyard_03_story_director.gd`，x6950 灯谜墙）：
    墙下固定着箱子的底座 + 后板 `Props/WestWall/BoxSkeleton`（拼好前一直显示，提示拼箱位置；
    拼好后由 `_apply_wall_box()` 换成 `BoxAssembled`）。
    `Props/WestWall/BoxSpot` → `BoxAssembly`（`scripts/ui/box_assembly_ui.gd`，复用
    CollageBoard，只发 `assembled`；Flag `courtyard_03.box_assembled`，即存档）→
    站上去 → `Cutscenes/WallMemory`（`scripts/narrative/mother_wall_memory_cutscene.gd`，
    会话 Flag `courtyard_03.wall_memory_seen` 控制只放一次）→ 咳嗽 →
    **神之力自动觉醒**：`WorldTimeManager.request_slow_time()`（约 3 秒），`SlowTint`
    提示，玩家解锁、发 `crisis_started` → `slow_time_ended` 后箱子塌、`WatchLantern`
    搜索 → 判 `HideSpot.overlaps_body(player)`。躲住：Flag
    `courtyard_03.wall_attempt_finished`，右闸门（`Bounds/GateWallRight`）才解除
    （同时要求香炉记忆完成）。没躲住：`GuardCaught` → 送回 SpawnPoint（x500），
    箱子保持拼好。
  - 梦奁：`mountain_bird_mark`（山鸟刻记，目前只有 c01 一个阶段）、
    `travel_trunk_fragment`（箱子碎片，三阶段）。
  - 回归：`tests/test_courtyard_01_wall.gd`、`tests/test_courtyard_03_wall.gd`；
    `test_courtyard_01.gd` 的 `_load_level()` 预置了野猫和翻墙完成两个 Flag。
- 正式关卡（2026-08-30）：`courtyard_01` → `02` → `03` →
  `hallway_chase`（第二次路过的游廊内部，2026-11 插入）→ `04` →
  `interior_01` → `interior_02`。四个 courtyard **共用**关卡脚本
  `scenes/levels/courtyard_level.gd`，各有自己的 StoryDirector。
  新游戏入口 = `SaveManager.NEW_GAME_SCENE_PATH` → courtyard_01，
  之前先播 `PROLOGUE_SCENE_PATH`（前情提要）。旧院降级为参考实现。
  - **所有正式关卡都写着 `player_can_jump = false`**（LevelBase 的关卡配置，
    和 `movement_mode` 并列，进关时下发）。玩法是行走探索 + 调查 + 机关，
    别假设能跳。唯一例外是 `hallway_chase`：整关 `player_can_jump = true`
    （2026-12-17，动线里要跳过花坑和河上的桩子）；追逐阶段另开追逐模式，
    换跑步 / 侧身待机（见下方丽娘 Sprite 一节）。
  - 横向推进方式：长卷 `Backdrop`（按世界高度反推 scale）+ `FollowCamera2D`
    的左右闸门，**一个场景一整条长卷**，不分屏不传送。老的
    `ExplorationArea` + `AreaFlowController` 多屏流转只有 `old_courtyard`
    还在用，新关卡不要再走那条路。
  - `courtyard_03` 的灯笼区会跳到子关卡（Director 常量 `INCENSE_MEMORY_SCENE`，
    2026-12-21 起指向 v2；旧版 `courtyard_03_incense_memory.tscn` 三个调查点依次开放 +
    白幕文字演出，留作参考，`test_courtyard_03_wall` 还直接拿它测碎片），
    做完写 Flag + 挂起返回对白标记，白幕回主庭院并落回 Director 常量里的
    坐标（**不沿用存档坐标**，因为回来后要能继续往前走）。
  - 香炉回忆 **v2**（2026-12-20 做，2026-12-21 接入流程替换旧版）：
    `courtyard_03_incense_memory_v2.tscn`。高饱和地图（`backgrounds/incense_memory/`
    等，坐标见 `incense_memory_map_layout.json`）× 0.5 正好铺满 1472×648 游戏区，
    固定 Camera2D；三扇花窗是普通 `Interactable`，Director 连到窥视回忆。
    点窗转场（都在 Director 里，参数在其 Back Pose / Window Zoom 组）：丽娘立刻换背影
    （关卡里隐藏的 `LiniangBackPose` + Director 的 `back_pose_texture`，按玩家帧规格
    512×512、脚底同 idle，照抄玩家 Sprite 的缩放偏移；现用
    `sprites/liniang/liniang_back.png`，由用户给的背影原图按 idle 裙摆中心和脚底平移
    进单格、像素未缩放；留空则不换造型）→ 镜头拉近窗下 `CameraFocus` 标记（夹在地图内）→ 渐入纯白
    （ScreenFade 临时换成 `memory_fade_color`，结束后还原）→ 换上回忆；离开时渐白、
    复位镜头 / 背影 / 交互提示后亮起。倒影用 `water_reflection.set_source()` 跟着换背影。
    丽娘入景调色：人物原画的纯黑在这张高饱和浅色地图里太重，Director 的
    `liniang_material`（`assets/shaders/sprite_scene_grade.gdshader`：纯黑抬到 `ink_color`、
    `gamma` 提亮中间调、乘一点 `ambient_color`）在本关套到玩家 Sprite 和背影上，
    玩家场景不动、别的关卡还是原画。倒影读原画，ReflectionMaterial 的
    `source_gamma` / `ink_lift_color` 要和它的 `gamma` / `ink_color` 保持一致。
    窥视回忆 = `scenes/ui/memory_peep_view.tscn`（layer 45，只管显示 / 前后两层视差
    晃动 / 离开键，发 `dismiss_requested`，不锁人不淡入）+
    `scenes/props/incense_memory/peep_*.tscn`（`Scene` 背景 + Skeleton2D 人物骨骼、
    `Foreground` 花窗洞）；骨骼微动脚本 `scripts/components/bone_idle_sway.gd`，
    幅度 / 周期 / 相位逐根在检查器调。木马回忆里的木马也挂一根骨骼
    （`Skeleton2D/WoodenHorseBone`，关节在摇板和画布底边交界处，1.5° / 2.8 秒前后轻摇；
    贴图被画布底边截断，关节放在截断线上，摇的时候截断处才不会露出来）。
    回归 `tests/test_incense_memory_v2.gd`。
    **叙事（2026-12-21，从旧版搬来）**：固定顺序 香炉 → 木马 → 岁安绦
    （`_story_step`）。没轮到的窗交互区关掉（改完刷新玩家交互检测）、窗画压到
    `locked_window_alpha`；轮到的那扇窗画 rgb 缓慢呼吸发亮（`active_window_glow`）；看过的
    随时可以再看，只放画面不放台词和旁白。**鱼群引路**：进关起鱼群（Director 的
    `fish_school_path`）就围在轮到的那扇窗下面绕圈（和木板同一深度，`fish_guide_y` 负数 =
    跟 FishFragment 走），每看完一扇 `glide_gather_to()` 整圈游到下一扇窗下
    （`fish_guide_speed`）；聚着时不单条受惊，所以平时自由游 / 受惊散开的样子要等木板那段
    惊散之后才看得到。测试要测自由游动时先 `release()`，测完 `refresh_fish_guide()` 围回去。第一次看：窥视回忆打开后先
    `MemoryPeepView.set_dismiss_enabled(false)`，由关卡里的 `MemoryLines`
    （`scripts/narrative/memory_line_player.gd`）把台词逐句放成 DialogueBox 下黑边字幕
    （春香淡蓝、旁白灰、其余白；有说话人的对白每页加“”（`quote_dialogue`），画外旁白不加；
    幼年丽娘的句子同步放录音 `YoungLiniangVoice`，
    一句录音拆几页时按字数分时长；E / 空格 / 点击跳到下一句）；放完才允许离开。
    台词里的 `cue` 交给回忆场景根节点的 `scripts/components/peep_cues.gd`：木马
    ride / soft / still 改骨骼摇幅，岁安绦 gust 让两根绦子起一阵风再落回。退出回忆后
    白幕不急着淡开，先在上面放旧版那段旁白（`NarrationOverlay`，`\n\n` 分页，本关开了
    E / 点击也能翻页），翻完才淡开；第一扇看完丽娘自己接一句 `ADULT_ECHO_TEXT`。
    台词和旁白都在 Director 常量 / `_lines_for()` 里，三句字幕按录音改过（死人 / 她量我
    有多高 / 我不知道）。年份卡片没做，香烟提示没做（没有单独的烟层）。
    **第三块箱子碎片 + 离场（2026-12-20 接上）**：三扇窗按顺序都看完（看完退出才算一扇）
    → Director 调 `Props/FishFragment`
    （`scripts/components/fish_fragment_reveal.gd`）开始：鱼群正围在最后那扇（岁安绦）窗下，
    离木板超过 `lead_min_distance`，就在原地再绕 `lead_hold_seconds`（没到齐先等，最多
    `lead_arrive_timeout`），然后 `glide_gather_to()` 慢慢游回木马花窗下（领路）；鱼群没在
    聚（关掉引路时）而丽娘离得远，就先聚到她脚边再领；离得近就直接去木板处。鱼群（`pond_fish_school.gd` 的
    `gather_at()`）在这个节点的位置绕扁椭圆圈，聚着时不单条受惊 → 丽娘在走动且左右进
    `approach_radius` 才惊（站着不动不惊），先在圆心荡开一圈大水纹，再 `scatter_from()`
    整群朝远离她的方向冲开 → 木板（拾取物 `Pickup` = `box_fragment_pickup.tscn`，
    水里那块用「墙边木头 4」、画中画用「画中画 3」盖子）从水下带青色、透明慢慢浮上来，
    浮稳后轻漂、才打开交互并刷新一次玩家交互检测，同时下黑边一句 `FRAGMENT_FOUND_TEXT`
    （占位）→ 按 E 或点木板画中画 → 再按一下收下 →
    Director 写 `courtyard_03.box_fragment_taken`、梦奁推进一阶、下黑边
    `DialogueBox.show_subtitle()` 一句（`FRAGMENT_TAKEN_TEXT`「她把它收进了梦奁。」）→ 白幕淡出，写完成 /
    回程 Flag，关卡根脚本已换成 `courtyard_03_incense_memory_level.gd` 的
    `return_to_courtyard()`。已经拿过这块时三扇看完直接淡出离场。木板位置固定在最左边
    木马花窗正下方的水里（`FishFragment` 节点的位置，拾取物原点在丽娘脚下那条线上，
    画由组件挪到水里）；和花窗交互区重叠，拾取物 `interact_priority = 1` 先提示木板；
    收下后丽娘还站在花窗范围里，Director 把交互提示藏到离场结束。鱼群按开始聚时的距离
    给每条鱼提速，最远的也在 `gather_max_seconds`（5 秒）内赶到圈上。
    地图氛围（都用真实时间，不接 DreamGap）：地上的云用补齐过切口的
    `ambient/incense_memory/*_full.png`（`tools/complete_incense_memory_clouds.py`
    镜像外延，原图不动，坐标见 `clouds_full_layout.json`），挂 `FloatingVisual`
    左右漂 + 上下浮；漂移幅度不能超过补齐的宽度。中景云 `MapFront/MidCloud` 例外：
    用 `tools/complete_incense_mid_cloud.py` 补成一整朵 `mid_cloud_whole.png`（左边
    补出云头，圆团平滑合并 + 喷枪颗粒边，接缝逐像素过渡；坐标见
    `mid_cloud_whole_layout.json`），开场摆在原图位置，`FloatingVisual.scroll_speed`
    一直往左走，`scroll_wrap` 两端都在画面外（飘出左边后从右边画面外接着进来）。
    每朵云一份 `cloud_billow.gdshader` 材质、各自的 `noise_seed`：翻涌扭动
    （`warp_pixels`）、边缘长消（`edge_breath`）、整朵浓淡起落（`opacity_breath`），
    改云的变化幅度就调这几个 uniform。
    小鱼 = `MapBack/Fish` 挂 `scripts/components/pond_fish_school.gd`（鱼 Sprite 要
    `centered`，metadata `art_heading_deg` 标贴图朝向；丽娘走动时
    左右 `startle_radius`、水下 `startle_depth`（默认 60，只算贴近水面的）方框内的
    鱼受惊掉头，深水鱼从头顶走过也不惊）。丽娘倒影 =
    `MapBack/PlayerReflection`（`scripts/components/water_reflection.gd` +
    `water_reflection.gdshader`），每帧照抄玩家 Sprite 镜像，不改玩家场景。贴脚：
    脚本按帧扫每列最低的不透明像素（裙摆下沿是一道弧），按最高那列裙边镜像、再把
    每列的高差交给 shader 逐列错开，整条裙边和倒影接上；离水面 `contact_snap_px` 以外
    （跳起）退回按水面线 y=483 镜像；整体不再漂移（漂了脚边会脱开）。shader 参照
    Kingdom 一类 2D 水面倒影：脚边 `still_px` 内不动、往下逐渐横向扭开并竖向拖长，
    远处有横向断纹，降饱和 / 压暗 / 往水色靠、描线压淡（`line_soften`），越往下越淡；
    都在 shader 的 uniform 上调。
    鱼激起的水纹 = `MapBack/Ripples`（`scripts/components/water_ripple_spawner.gd` +
    `water_ripple.gdshader`）：听鱼群 `fish_startled` 按 `startle_chance`（默认 0.5）荡开大圈，平时每条鱼隔 5–12 秒点一圈小的；画面上
    鱼的两种同时最多 `max_ripples` = 3 圈（满了时受惊的顶掉最早的小圈）。丽娘在地上
    左右走时每走约 `step_distance` = 95 px（约一步）脚下必点一圈又小又淡的
    （`step_chance` 默认 1，`step_line_px` / `step_alpha_scale` / `step_radius`），身后跟着
    一小串，同时最多 `step_max` = 5 圈（满了顶掉最早那圈），另算、不占鱼的名额；线条是 `tools/extract_incense_ripple_brush.py`
    从 far_wall 墙脚那条铅笔描边截出的 `ripple_brush.png`，沿压扁椭圆走、断成几笔、
    近实远虚。浓淡 / 粗细 / 断笔在 Ripples 节点的 Look 组调，脚步水纹在 Step Ripple 组调。
  - `interior_01`：药碗 → 失焦 → 黑幕 → 定格 CG → 黑底解说；架子顺序解谜
    （`SequencePuzzle`）解开后露出一封信；`ColorZoneX` 按世界 X 分段去色。
  - `interior_02`：十幕皮影舞台，**唯一自己写关卡脚本的关**
    （换幕是关卡机制不是剧情）。两层脚本：`interior_02.gd`（Interior02Level：
    十幕换幕、妈妈 / 爸爸皮影、字幕、终幕）+ 场景实际挂的
    `interior_02_collage.gd`（ShadowPlayCollageLevel，2026-11-14 从
    `tests/shadow_play_collage/` 移植）：每幕先在书本素材栏里把皮影拖上台、
    多块时点"开演"印才开演；第 2–4 幕可翻到幕后看妈妈的手，第 5 幕起不能往左、
    第一次按左播爸爸的手三帧定格，之后爸爸走在妈妈右前方。细节见
    `tests/README.md` 的 `test_shadow_play_collage` 条目。数值全在
    `scripts/globals/shadow_play_config.gd`，每幕摆什么在 `ACT_PIECES`；
    皮影零件图在 `assets/art/backgrounds/drama/pieces/`（由
    `tools/extract_shadow_play_pieces.py` 从原图切出，原图不动）；书本 / 开演印 /
    折角 / 幕后画面在 `scripts/ui/shadow_play/`。十幕贴图用 String 路径 +
    `CACHE_MODE_IGNORE` 逐幕加载 / 释放，**不要改成 preload**。
  - `hallway_chase`（游廊追逐，骨架，2026-11-03）：机制与
    编排从 `tests/chase_whitebox/` 移植进 `hallway_chase.gd`（继承
    CourtyardLevel；追逐相位流转是关卡机制不是剧情）。陷阱 A 的位置用
    "旅行秒"导出 × move_speed 换算（正好落在匾额画下）；河、花窗、全长
    跟着美术走。相机边界由布局喂 `world_bounds`。**正式美术**（2026-12-17，
    PSD「追逐战地图-妈妈的噩梦」按 0.6 倍导出，清单
    `assets/art/backgrounds/hallway_chase/hallway_chase_layout.json`）：各层
    Sprite2D 在场景 `Background/Art/{Far,Mid,Lanterns,Main,Near,Front,FrontText,Darken}`
    下，世界 y = 画布 y × 0.6 − 48（上下 80px 出血）；近景 / 前景 / 文字 /
    压黑层压在人物上面（照 PSD 层序）。灰盒的墙、地面色带、栏杆、门窗色块、
    倒放环境色块都藏起来了（逻辑照走）。**地形**（2026-12-17 用户定：碰撞贴美术、
    图上没画的地方没有碰撞）：`hallway_chase_route.gd` 是从地面图层（主体-地面
    1–4、佛像坑、近景-假山路、人头桩 / 莲花桩）的不透明像素量出来的上沿折线
    （莲花桩保留原宽和花心高度，承重面平整、两端缓斜；其余每列最上面的不透明点、1px 抽稀；生成脚本不在仓库里，改图要重量），
    常驻地面 3 段（裂缝两侧各一段、假山连右侧高台），每段一块
    CollisionPolygon2D（上缘贴图、下缘到 y 760）；河里的桩子、倒梁交给
    RiverCrossing；裂缝里长着浮游花，两侧尖顶以下是 `FlowerHazard`
    （`FLOWER_HAZARD`），必须跳过去，掉进去碰到花 = 失败（用户定）；家丁死后花 1 秒淡出隐藏（`vanish()`，整轮复位 `restore()`；2026-12-20 用户要求），
    裂缝成了 V 形空坑（人会卡在里面），脚底低于左沿 `CRACK_PIT_DEPTH` 进到 `CrackPit`（代码按地面轮廓建）就黑屏放回裂缝右侧，
    不走全复位、不还原家丁已死的状态（2026-12-20 用户要求）；`get_floor_y_at(x)` 是唯一的地面高度来源（落位、
    重开点、鬼魂、测试都问它），河段返回水面高度。右端游廊的八列规训文字由 hallway_chase_scrolling_text.gd 各自循环下滚。
    走上右端游廊一小段（PreceptsTrigger，x 5680–5880，坡顶平台约从 5550 起）时，Director 锁输入、
    让丽娘向左走一步再向右走一步（LookAround），随后解锁并播“这些话……”字幕。
    字列保持直立并继续下滚。镜头轻推，环境略暗，丽娘走开后恢复。与花窗家丁现身独立触发。
    Flag `hallway_chase.precepts_seen` 防止折返、重试和读档重复。继续走到花窗首次触发 WindowEncounter
    （scripts/narrative/hallway_window_cutscene.gd）：暂停，墙后 WindowServant 三次闪现、家丁三句对白、
    领口溢墨，Ghost/Visual.set_window_progress() 分批伸手、挤出躯干，落地时字列停住。
    确认丽娘震惊对白后 Director 写 hallway_chase.window_encounter_seen，start_window_chase(true)
    保留前摇，字列反向并播“快逃！”字幕。重试不重播。
    美术后续补齐（用户方向：之后会有更恐怖的庭院样貌，如地上血迹、纸人
    碎片）。位置（用户定）：`courtyard_03` 解开灯谜后的出口 → 本关（第二次
    路过的游廊内部；第一次是 `courtyard_02` 开头的游廊）→ `courtyard_04`。
    03 的右端和 04 的左端都画着游廊栏杆，接缝自然。出口 `ToCourtyard04`
    （LevelExit，走到即触发）在右墙前，`required_flag =
    hallway_chase.dream_fragment_taken`：捡起匾额下的碎片才放行（2026-12-15
    起；之前是 `ghost_defeated`），家丁死后不能绕过碎片直接走掉。
    **本关是一场幻境，只在追逐时存在**（用户设定，2026-11-10）：家丁死后
    不回这里；带着 Flag 进关（旧存档 / 回头走）黑着屏直接转去出口的
    target_scene，不重演教学和追逐。家丁死后左门**不开**（决策 28）。本关是神之力的
    **首次教学**（之前的关卡都没有用过它）：用户定的方向是陷阱 A 介绍效果
    和用法、陷阱 B 让玩家自己发现并练习。开场由 hallway_chase_story_director.gd 演（锁输入，全用丽娘对话框）：
    “我这是在哪？”（受惊脸）→ Player.scripted_jump() 原地试跳一次 → “身体突然变得轻快了很多……”（受惊脸）→
    “罢了，且往前头寻条出路罢。”（默认平静立绘）→ 读完交还操作（2026-12-20 用户定）。首次走到浮游花裂隙左沿前 42px 暂停，
    按住右方向再按空格起跳。首次接近匾额时停步，听到砸落后丽娘说话，读完对齐上升段，暂停等 Shift，恢复后沿用正常渐停。
    穿过匾额后才单独提示松手回充，松手后再提示未蓄满也可用，全程不停步。第一次施法蓄力条照常消耗
    （2026-12-20 试过冻住到穿过匾额，用户否掉：怕玩家不重视蓄力条）。
    两处只暂停一次，hallway_lesson_hint.gd 画键帽和引导轨迹，重试只保留短提示，追逐中不教学。河段提示默认关闭；
    B 是**断桥渡河**
    （`RiverCrossing`，用户设定：母亲的庭院本来就有断桥和水；平时可见水和倒梁，
    开神之力水上出现限时桩子，倒梁可歇脚，本关关闭刻痕 show_carving）：河挡路不杀人，在岸边呆站 4 秒才提示
    一句；画石 2.2 + 歇脚石 1.0 + 画石 2.2 旅行秒，一口气过不去，必须在歇脚石
    上松手等回满；落水只回 B 前，落水两次再提示歇脚石（文案均为占位）。
    家丁进河 = B 命中，硬直 `ghost_stun_seconds = 2.0`（玩家要在歇脚石上停约
    3 秒）。重来规则：教学段没过 A
    失败回最左端，过了 A 回 B 前；追逐中被抓或踩陷阱从窗前重开（不写存档，黑幕后才开始
    鬼魂前摇）；家丁死后闸门 A `stop_fallen()`：停在落地的样子、不再判定
    （倒放循环停止，决策 26），河 B **不能停用**（它是地形，停用了地上就是窟窿）而是 `settle()`：
    石头全部留下、水不再致命；重来时两者恢复。设计过程见
    `HALLWAY_CHASE_DESIGN.md`。**倒放演示（2026-12-15，灰盒，全部运行时生成）**：
    `TrapA/PlaqueVisual`（`hallway_plaque_visual.gd`，读相位画 plaque.png：升起、挂着抖动预告、砸下压地、落地扬尘，不碎不倒带（2026-12-17 用户定），挂起高度用画面常量 HANG_HEIGHT 240，GateVisual 隐藏）；
    `Background/RewindAmbience`（`hallway_rewind_ambience.gd`，读 TrapA 周期时间：正放 1.25 秒、倒带 0.5 秒，
    花瓣 / 茶盏 / 水滴 / 烟；神之力下随匾额渐停、
    收招即恢复，家丁死后 `stop_loop()`）；`LineArtLayer`（dream_line_art_layer.gd）通过 hallway_ink_layout.gd 将线稿 PSD 的裁切映射到原节点材质，
    两套画面共用位置、层序、动画和视差。丽娘保留原彩色动画。梦境进出时 dream_wave 从丽娘向外展开、向内收回，
    UI 下方仅绘制波前。TrapA 和 Ghost 的 `DreamAffectedComponent.ramp_seconds
    = 0.6`（逐渐变慢）。**收尾（决策 28，2026-12-15，灰盒）**：家丁死后
    `Background/DreamExit`（`hallway_chase_dream_exit.gd`，运行时生成）在匾额
    匾身中间那一块（`get_glow_piece_ground_point()`）处让它发光、生成触发区，捡起时那块从匾上缺掉；玩家走回去走到即捡起 → 锁输入、写
    `hallway_chase.dream_fragment_taken`、梦奁【箱子碎片】到阶段 3 →
    金光扫过空墙后淡去 → 慢黑 → 写下交接 Flag `courtyard_04.wake_after_hallway_chase` → 黑着屏直接
    `go_to_next_level()` 去 courtyard_04 的开头（离关存档在写 Flag 之后，读档
    也会醒来）。**醒来演出在 courtyard_04 的 StoryDirector**：进关第一帧
    `set_opaque` 黑屏 → 亮起 → 左右张望走几步（`WAKE_LOOK_STEPS`，走
    `scripts/narrative/look_around_sequence.gd`）→ 丽娘说“方才……是母亲的影子么？” →
    清掉 Flag 再存档。两处 Flag 字符串必须一致。
    家丁速度 `speed_ratio = 1.05`（2026-12-18 换成骨骼 boss 后从 1.2 降下来：碰撞变宽、手伸得远；场景内覆盖，组件默认仍 1.08）。追逐时
    相机只略拉远、始终以玩家为中心——用户明确不要偏向鬼魂（鬼魂落后太多
    时前方陷阱会出画）；`FollowCamera2D.look_offset_x` 钩子保留但本关
    不用。回归：`tests/test_hallway_chase.gd`
    （接线冒烟；机制全量断言仍在白盒，不在正式关里重复）。
- 新增的交互物与解谜组件（都在 `scripts/components/`）：
  `passage_gate.gd`（PassageGate，交互一次清掉挡路障碍，发 `cleared`）、
  `choice_text_interactable.gd`（多选调查点，发 `choice_requested`）、
  `animated_text_interactable.gd`（TextInteractable + 局部摇摆 / 附图）、
  `chase_ghost.gd`（ChaseGhost：Area2D 追击者，速度=玩家 move_speed 的
  比例导出、HP/硬直/死亡状态机、group `chase_ghost`，挂 DreamAffected 吃
  减速；命中去重与被抓后果归编排方；`set_ground_height_provider()` 让它贴着
  起伏地面飘，`take_trap_hit(stun_seconds)` 让陷阱给自己的硬直时长）、
  `river_crossing.gd`（RiverCrossing：断桥渡河，子节点全部运行时生成；
  平时只有水；神之力下限时石头可踩、岸边挡板撤掉、启用 show_carving 时歇脚石上方的刻痕
  `WallCarving` 显出，结束时站在限时石头上 = 落水 `player_hit`；
  歇脚石首次照见后留下（`rest_stone_persists`；`rest_stone_starts_solid`
  让它一开始就在），两侧有挡板；`set_custom_layout()` 按美术位置下发两组桩子
  （每根一条上沿折线，碰撞从上沿到水下）和歇脚斜梁折线，桩子画面由编排方 `attach_visual()` 挂上
  （游廊追逐关：人头桩 ×3 / 倒梁 / 莲花桩 ×3，原点在水面）；家丁进河面恒
  `ghost_hit`；`settle()` 让河平静、`reset_trap()` 复原）、
  `periodic_hazard.gd`（PeriodicHazard：周期石闸杀伤区，危险性=相位二值
  函数；神之力**原地冻结**它——相位按下时在哪就停在哪（全靠 DreamAffected
  `custom_time_scale=0`，组件不接 slow_time 信号改相位），安全窗内冻住
  才过得去，收力后从冻结处继续起落、刻意不回跳（防"落闸时松手白捡开门"）；
  落闸前 `telegraph_duration` 预告拍；信号 `gate_slammed`（落闸沿）、
  `ghost_passed_safely`（钉闸期间鬼魂安全进区，"开门也开给了鬼"反馈））、
  `screen_shake.gd`（ScreenShake：挂 Camera2D 下的震屏组件，
  `shake(强度px, 时长)`，只写 offset 不碰 position，真实 delta 衰减）、
  `illusion_hazard.gd`（IllusionHazard：幻象杀伤区，VISUAL_REVEAL +
  `auto_apply_reveal=false` 换脸式显形，显形时对玩家无害、对鬼魂恒杀伤）、
  `sequence_puzzle.gd` + `sequence_puzzle_item.gd`（按顺序点物品，
  **答案是 Inspector 里的数组顺序，不要写进代码**；正式架子谜题启动后右下角
  显示高亮“跳过谜题”，复用 `_complete()` 写原 Flag、恢复玩家并发 `solved`）。
- 家丁 boss 骨骼（2026-12-17，第一阶段；2026-12-18 接进 hallway_chase，当 `Ghost/Visual`）：
  `scenes/enemies/jiading_boss/JiadingBoss.tscn` + `jiading_boss.gd`（@tool）。
  读 `assets/art/sprites/jiading_boss/jiading_boss_layout.json`（PSD 原尺寸图层、
  画布坐标）和 `jiading_boss_rig.json`（骨骼点，PSD 画布坐标，从贴图自动算初值、
  可手调），运行时生成 Skeleton2D / Bone2D 和每层一个贴图网格 Polygon2D
  （格子网格、权重按到骨头距离算；内部子节点，不存进场景）。躯干 3 节 + 底座 +
  帽子、14 个肿块骨（眼睛和身体同一组权重，跟着鼓）、10 条手臂各 5 节。
  动作全程序驱动、走 WorldTimeManager 缩放时间：一涌一停往左爬（上身前倾、
  底座压扁）、手臂正弦摆（肩→腕相位滞后、各条按黄金角错开；rig json 的 `elbow`
  让最上面那条胳膊的肘部额外大幅上下弯；`reach_arms` 里的几条按随机间隔偶尔
  往左够：转平一些、从肩拉长、手掌不变形）、肿块小幅胀缩；两组眼睛各自按随机
  时长睁闭（`eye_open_range` / `eye_closed_range`，种子固定），四种组合不规则交替，闭眼先过
  `eye_close_half_seconds`（0.2s，慢）、睁眼过 `eye_open_half_seconds`（0.05s，快）的半睁眼（`eye_1_half` / `eye_2_half` 是用睁眼图合成的，
  不在 PSD 里：每只眼切掉上半截、画一条眼皮线）；
  参数都是导出项。`display_scale` 0.17 ≈ 400px 高（画布有留白），终值归用户。
  试看房 `tests/boss_rig/boss_rig_room.tscn`，测试 `tests/test_jiading_boss.tscn`。
  接进关卡的约定：`crawl_enabled = false`（位置归 ChaseGhost）；`get_hand_hit_points()` 给十个掌心的
  世界坐标、`hand_hit_radius`（14px）定手部圆大小；`get_surge()` 给 ChaseGhost 的 `crawl_sync`
  让追击一涌一停（平均速度不变）。ChaseGhost 对 Visual 是鸭子类型：有这些方法就自动建手部圆、
  同步涌动；往右追时 Visual 和身体碰撞一起镜像（原画朝左）。身体碰撞是关卡场景里的
  `Ghost/BodyShape` 多边形（身体 + 帽子剪影往里收 6px，boss 局部坐标、原点 = 底座贴地点）。
  受伤：`play_hurt()` / `end_hurt()` / `is_hurt()`（后仰、压扁、抖、泛红、手臂乱甩回缩、肿块猛胀、
  眼睛紧闭，之后停在 `hurt_hold` 余震；计时走真实时间）。hallway_chase 首击拉远、震屏、环境泛红并播放合成嘶叫；家丁真正落水 / 被砸中时才开始拉远（不提前），0.7s 拉开、1.1s 收回，倍率 0.70，家丁跑出画面时继续拉到能装下它（最低 0.56，2026-12-18 用户要求）。
  DialogueBox 的 `boss_speakers` 列出的说话人：不画对话框原图，改由 `boss_dialogue_frame.gdshader`
  从原图轮廓的距离场（`tools/build_boss_dialogue_sdf.py` → `ui/dialogue_frame_sdf.png`）长出一团纯黑，
  边缘蠕动、鼓包错拍胀缩、开框时涌出；白字，人名偏粉的鲜红（#ED3874，色相约 340°，配合画面紫调；2026-12-20 用户选定）。
  只有 hallway_chase 把“家丁”列进去，courtyard_01/03 的普通家丁照旧（2026-12-18 用户定）。
  `tremble_current_line()` 让当前句每个字各自颤动（换句 / 关框自动停）；花窗家丁末句用它，不再整框震动。
  灯笼闪烁：`hallway_lantern_flicker.gd`（关卡子节点 LanternFlicker）。`_start_chase()` 打开，家丁死后
  0.6 秒内回到常亮，整轮复位立即常亮（2026-12-20 用户要求）。每盏各自随机打颤 / 暗喘 / 近乎熄灭，
  隔 7–13 秒全体一起抖一下；只写 modulate，self_modulate 被压暗的回头灯笼视为已熄，不参与；走梦隙慢时间。
  线稿世界的佛泪与河水（Sky 的 `ink_water_paths`）是母亲的血泪：`dream_paint.gdshaderinc` 的 `ink_blood_tear`
  按线稿明暗换成 `INK_BLOOD_COLOR`（褪胭脂红 #9A4048，候选 D；先选过 B 暗朱漆红 #8E2420），泪和水同色，遇到家丁也不变（不再转青绿；2026-12-20 用户选定）。
  调色用 `tests/helpers/capture_blood_tears.tscn` 开窗截候选。
  字体：project.godot 里写的 `gui/theme/default_font` 不是 Godot 4 的设置项（应为
  `gui/theme/custom_font`），全局并未生效；hallway_chase 用 `resources/themes/game_font_theme.tres`
  （default_font = 汇文明朝体）挂在 DialogueBox/Root、UI/EnergyPanel、UI/MsgPanel 上，测试会检查本关所有文字控件的字体。
  河里首击通知 Director 通过 DialogueBox.show_subtitle() 在下黑边显示 5 秒丽娘独白，
  不锁输入、不暂停、不遮挡能量条，重试和击杀时清除。墙影由
  `hallway_mother_shadow.gd` 读取丽娘当前动画帧，裁切在两段墙面内，乘法混合压暗墙面（墙纹保留）。
  母亲的低髻由 `tools/build_hallway_shadow_art.py` 逐帧烘进 `shadow/*.png`：按每帧拟合颅骨圆，
  削掉丽娘的发量、补后颈再接髻（正面帧居中），所以发型故意与丽娘不同，脖子不错位。
  裙摆投到对应坡面的地面上，丽娘跳起时保留离地高度。
  匾额击杀走 `_play_plaque_kill()`。暂停世界，隐藏真实玩家和界面，固定镜头左侧放丽娘的无碰撞替身。
  追逐中先于家丁穿过匾额（丽娘过了 `_a_left - PLAYER_CLEAR_MARGIN`、家丁还在 `_a_left` 右边且只剩 1 HP）
  即胜负已定（2026-12-20 用户要求，免得继续往左跑掉进裂隙）：`_claim_plaque_victory()` 锁 `VICTORY_LOCK`、
  收掉神之力，把丽娘走到替身站位 `_kill_stand_x()`（匾额左边 y 505 的平地，法线竖直）停稳、向右回头，
  停 `VICTORY_TURN_HOLD_SECONDS` 后补上匾额那一击进击杀演出，放完才还输入；这期间不计抓人和陷阱命中，
  家丁被挡在匾额判定区右边（`GHOST_HOLD_MARGIN`）。
  终击时墙影换成 SubViewport 里的五件剪影（`shadow/rig_*.png`，同一脚本切出，静止姿势与替身帧重合）。
  家丁扣住腰后，关卡按真实时间调 `pose_struggle(t, 掌心)`：被拽开、后仰、反拧伸手够丽娘持烛的手
  （停在手外，不碰实体），泄力后被拖走；关键帧只写在 `hallway_mother_shadow.gd`。
  散墨与家丁同一进度，墨丝顺纤维吸向掌心，掌下最后散。改剪影后要重跑脚本并把打印的枢轴抄回脚本常量。
  匾额落地后自动还原镜头和界面，发 `ghost_hurt_scene_finished`。碎片点亮空墙，影子不再出现。
  复位时 `_reset_kill_presentation()` 还原 crush 和匾额。匾额落地画面的绳子 = 贴图上部（到 500 行）
  去掉匾身轮廓，右绳不再缺一截。
- 拼贴摆放组件（`scripts/components/`，目前只有测试场景在用）：
  `collage_board.gd`（CollageBoard：一幕的「摆放阶段」——素材栏升起 → 鼠标拖
  `CollagePiece` 到 `CollageSlot` 吸附或在 `free_area` 里自由放下 → 全部摆好 →
  收素材栏、发 `placement_finished`。不碰 Player / Flag / 换幕。
  `require_confirm = true` 时全部摆好后不自动收尾，发 `ready_changed(true)`，
  等关卡调 `confirm_placement()`；这期间自由零件还能挪、吸附过的固定零件不能
  再拿起；`close_tray()` 之后零件不能再回栏，落到区域外回拿起前的位置）、
  `collage_piece.gd` / `collage_slot.gd`（零件 / 落点）、
  `ratchet_wall.gd`（RatchetWall：`armed` 时跟着玩家推进、挡住回头，玩家未锁时
  按左发 `backtrack_attempted(count)`）。
  使用方：`tests/collage_whitebox/`（灰盒）与正式关卡 `interior_02`
  （`scenes/levels/interior_02_collage.gd`）。
- 演出件（`scripts/ui/`，全部只管画面：不锁玩家、不写 Flag、不切场景，
  编排权在 Director）。层号是硬约定，新增前先想清楚该压在谁上面：
  `FrameBars`(50，影院黑边，@tool) → `DialogueBox`(60) →
  `RotaryLockUI`(70) → `NarrationOverlay`(80，白幕居中逐句文字) →
  `ScreenFade`(95，唯一可复用的全屏淡入淡出)；另有 `FocusBlur`(49，
  只糊游戏画面，压在黑边之下)与 `CGSequence`（定格 CG + 字幕，
  用默认层，靠 ScreenFade 先黑幕遮住、再淡回来露出它）。
  **不要让 NarrationOverlay 去复用 DialogueBox**，两者是并列的两种演出。
- 纯表现组件（只改自身变换或材质，不读输入、不碰剧情碰撞）：
  `floating_visual`（上下浮，可选 `drift_amplitude` 左右漂、`scroll_speed` +
  `scroll_wrap` 匀速平移循环，默认都是 0 = 旧行为）/
  `brightness_pulse` / `eye_follow_visual` / `flower_rig` /
  `shadow_puppet_actor` / `color_zone_x` / `arch_bridge`（@tool 拱桥地形）/
  `bone_idle_sway` / `pond_fish_school` / `water_reflection` / `water_ripple_spawner`。
- 暂停菜单：`scenes/ui/pause_menu.tscn`（PauseMenu）。由
  `LevelBase._install_pause_menu()` 自动挂，**且只在关卡自己就是
  `current_scene` 时才挂**——测试把关卡当子场景实例化时不该多出全屏 UI。
  关卡场景里不要再手动放一个。
- 画廊：`scripts/ui/gallery_screen.gd` + `scenes/ui/gallery.tscn`，从主菜单
  直接进，静态数据 `resources/cg/*.tres`（CGEntry，自动注册）。
  **解锁 CG 是剧情后果，只能由 StoryDirector 调 `GalleryManager.unlock_cg()`**，
  Cutscene 和 UI 不许自己解锁。
- 玩家表现层：`scenes/player/player_visual.gd`（PlayerVisual）——只听
  `state_changed` / `direction_changed` / `chase_mode_changed`，把状态映射到
  动画、朝向映射到左右两套或 `flip_h`（规则见下方素材规范）。
  **移动逻辑不得依赖动画资源名**，映射表只存在于这个文件。素材没接上时自动
  退化为灰盒 Polygon2D。
  `tests/helpers/` 只剩纯测试脚本，正式关卡不再从测试目录引用实现。
- 丽娘 Sprite：`assets/art/sprites/liniang/` 下横向排列的精灵图，全部切分在
  `resources/sprite_frames/liniang.tres`（AtlasTexture）。

  | 动画 | 文件 | 帧 | fps / 循环 | 朝向 |
  |---|---|---|---|---|
  | `idle` | `liniang_idle.png` | 4 | 3 / 循环 | 只有朝右，`flip_h` 镜像 |
  | `walk` | `liniang_walk_centered.png` | 6 | 6.67 / 循环 | 只有朝右，`flip_h` 镜像 |
  | `jump_*` | `liniang_jump_right/left.png` 第 3–6 帧 | 4 | 12 / 不循环 | 左右两套 |
  | `fall_*` | 同上第 7 帧 | 1 | 不循环 | 左右两套 |
  | `land_*` | 同上第 8–10 帧 | 3 | 12 / 不循环 | 左右两套 |
  | `run_*` | `liniang_run_right/left.png` | 10 | 12 / 循环 | 左右两套 |
  | `chase_idle_*` | `liniang_chase_idle_right/left.png` | 8 | 6 / 循环 | 左右两套 |

  跳跃图集共 10 帧，第 1、2 帧（起跳前蓄力）目前不用。`*` = `right` / `left`。
  **用途**：跑步（run）、跳跃（jump/fall/land）和侧身待机（chase_idle）目前
  **只在追逐阶段使用**（`hallway_chase` 打开追逐模式时）；其余所有场合都是
  正面的 idle / walk，且不能跳。
  **素材交付规范**（改素材必须同步这几个数）：
  - 单帧 512x512，人物脚线在单帧 y=484，身体中轴对齐单帧横向中心 x=256。
    头顶：idle/walk 约 y=15；侧身的 jump/run/chase_idle 统一缩放 0.2025
    （PSD 像素 → 单帧），站姿头到脚约 459px、头顶约 y=25。
  - **朝向**：SpriteFrames 里同时有 `<名>_right` 和 `<名>_left` 就按朝向挑一套、
    **不翻转**；只有 `<名>` 才用 `flip_h` 镜像。侧身动作的辫子在一侧，左右
    **不能镜像**，必须两套都画、都接。半空转身会接着当前帧换另一套。
  - 从 PSD 打包：每帧是整张画布的一层。原地画的循环（run、chase_idle）
    整段共用一个偏移，保留原画的起伏和呼吸；画里自带位移的动作（jump）
    逐帧把最低点对到脚线、质心对到中轴，因为位移和高度交给物理。
  - **追逐模式**：`Player.set_chase_mode(true)` 打开跳跃，同时让表现层把
    idle→`chase_idle`、walk→`run`；关掉后恢复关卡下发的 `jump_enabled`。
    目前只有 `hallway_chase` 在追逐阶段打开（`_phase` 的 setter 负责同步），
    **不改移动速度**（陷阱与鬼魂节奏按 `move_speed` 排）。
  - 下落帧和落地收势只在真正起跳之后播；出生下落、禁跳关卡里踩空仍显示 idle。
  - 跳跃手感（体弱的府中小姐）：`jump_velocity = -540`、重力 1600，跳高约 91px、
    滞空约 0.68s；`air_speed_scale = 0.8` 让空中横向最高只到地面速度的八成。

  player.tscn 里 `PlayerVisual/Sprite` 用 `centered = true` +
  `offset = (0, -228)` 把脚线钉在 Player 原点（原点 = 着地点），
  `scale = 0.5`；碰撞盒 `RectangleShape2D` 61x222、`position = (0, -111)`，
  整体站在原点之上。人物在画面里的大小 = `scale` 这一个数，调手感只动它 +
  碰撞盒高度，别去改 offset。
  INTERACT 目前没有单独素材，player.tscn 里把 `anim_interact` 指回 `idle`。
  验证房：`tests/test_player_visual.tscn`（37 条断言：帧数/图集切分/脚线对位/
  walk/idle 与 flip_h、跳跃左右两套与收势、追逐模式切换）。房间里移动速度
  单独设为 300、两侧有墙；手动检查时按 C 切换追逐模式。
- 截图调试工具：`tests/helpers/capture_scene.gd/.tscn` —— 开窗跑任意场景、
  等若干帧、存 PNG 后退出（无头模式不渲染，必须开窗）。用来肉眼检查
  人物大小/脚线/朝向这类断言判断不了的东西：
  `Godot --path . --resolution 1152x648 res://tests/helpers/capture_scene.tscn
  -- --scene=res://scenes/levels/courtyard_01.tscn --out=user://shot.png
  --frames=40 [--hold=move_right]`。
- **尚未实现**（不要假装存在，也不要在没有任务要求时顺手创建）：
  SceneManager（场景切换目前直接使用 `get_tree().change_scene_to_file()`，
  已有十余处；子关卡往返再多两处就该造了）、
  独立的 PlayerStateMachine 脚本（当前为 player.gd 内的轻量枚举，够用前不拆）、
  BGM / 环境音 / 脚步的音频接入与总线规划（目前只有旋锁两个 SFX 事件）、
  全局 EventBus（**明令禁止**，Signal 直连 Director 已够用）、
  Quest / Narrative Graph / Story DSL 之类的大型叙事框架（**明令禁止**）。
- 输入动作：`move_left`(A/←) `move_right`(D/→) `move_up`(W/↑)
  `move_down`(S/↓) `jump`(空格) `slow_time`(**Shift**) `interact`(E)
  `open_memory_box`(Tab)（见 `project.godot`）。`move_up`/`move_down`
  只有 DEPTH_2_5D 移动模式会读，横版关卡完全无视它们。

## 1. General

- 修改代码前必须先检查相关场景和脚本的**实际内容**，优先通过 Godot AI MCP
  读取真实状态，不要凭文件名或旧上下文推测。
- 不要创建功能重复的 Manager、Autoload 或组件。新建任何 Manager 前，先确认
  `SaveManager`、`WorldTimeManager` 是否已覆盖该职责。
- 不要无理由修改已有公共 API（函数签名、Signal、Autoload 名称）。
- 不要无理由重命名已有文件、节点、Signal、资源路径和存档字段。
- 不要修改与当前任务无关的文件。
- 一个脚本只承担一种主要责任。
- 优先使用组合，不建立过深的继承结构；不要为了使用继承而使用继承。
- 避免硬编码绝对节点路径；优先使用类型明确的 `@export` 变量、`@onready`
  引用和 Signal。
- 所有新增脚本使用 typed GDScript（参数、返回值、变量都带类型标注），
  并在文件头写 `##` 文档注释说明职责边界（沿用现有脚本的风格）。
- 所有持久化 ID（存档字段名、checkpoint_id、未来的 story flag 名）一旦
  写入过存档，不得随意更改。
- 不要编辑 `.godot/` 下的文件；不要修改 `addons/godot_ai/` 内部；
  不要直接修改美术源文件。
- 修改过程中始终保持项目处于可启动状态。

## 2. Player（`scenes/player/player.gd`）

- 玩家基础移动、跳跃、重力、地面检测、移动参数、出生点/respawn 属于玩家
  控制脚本（未来拆分后属于 PlayerController）。
- 玩家**永远使用真实 delta**，绝不调用 `get_scaled_delta()` —— 这就是玩家
  不被世界减速影响的机制，不存在"补偿"代码，不要添加补偿代码。
- 玩家脚本对世界变慢只做一件事：检测 `slow_time` 输入的上升沿并调用
  `WorldTimeManager.request_slow_time()` / `stop_slow_time()`。持续时间、
  冷却、状态机全部在 WorldTimeManager 内，不要搬回玩家脚本。
- 剧情 Flag、对话内容、存档格式、世界减速实现、UI 显示，都不允许写进
  玩家脚本。
- 对话、过场、菜单必须通过玩家的**带来源输入锁**控制玩家：
  `lock_input(&"dialogue")` / `unlock_input(&"dialogue")`，全部锁解除才恢复
  控制。不要让各系统直接翻转 `can_move` 之类的布尔值。交互/对话流程用
  `begin_interaction()` / `end_interaction()` 配对（状态显示 INTERACT）。
  LevelBase 进关时调用 `clear_input_locks()` 兜底，防止锁跨场景残留。
- 过场里让角色自己动：持锁期间用 `set_scripted_direction(-1..1)`（按
  move_speed 比例走，0 停；只在锁定时生效，解锁后真实输入优先）和
  `face(±1)`（原地转身）。脚本行走期间状态照常报 RUN；
  `clear_input_locks()` 会顺手清零。仅横版模式。
- **原点约定**：玩家节点原点是**脚底（接触地面的那一点）**，不是身体中心。
  横版模式下碰撞盒站在原点之上（`CollisionShape2D` 偏移 -24），2.5D 模式下
  改用居中于原点的浅脚印（`DepthCollisionShape2D`，32×28），两者由
  `_apply_mode_geometry()` 按模式互斥启用；交互范围同理（横版挂在身体中心、
  纵深挂在接触点）。因此出生点 Marker、存档坐标、传送坐标一律表示“角色站的
  那一点”。要读取当前模式下的半高/半宽用 `get_body_half_extents()`，
  **不要硬编码 24**。改动玩家碰撞几何必须同步这条约定和存档迁移。
- 移动模式（`MovementMode.Mode`）只允许由关卡通过
  `player.set_movement_mode()` 设置（LevelBase 已代劳）。玩家脚本内部**不许**
  出现 `if 当前关卡名 == ...` 之类的判断；其他系统（存档、信物、交互、对话、
  切场景）不得读取 `movement_mode`。新增移动手感参数时，横版参数与纵深参数
  分开导出，不要让一套数值同时服务两种模式。
- 状态机为 player.gd 内的轻量枚举 `State { IDLE, RUN, JUMP, FALL, DISABLED,
  INTERACT }` + `signal state_changed(previous_state, current_state)`。
  动画/音效监听该信号；移动逻辑不得依赖具体动画资源名称。在明确需要前
  不拆成独立状态脚本，不建层级状态机。

### 输入检测约定（重要）

玩家侧输入（player.gd 的跳跃、DreamGapAbility 的能力键、
InteractionDetector 的交互键）都用 `Input.is_action_pressed()` + 手动
上升沿追踪，**故意不用** `is_action_just_pressed()`：godot-ai MCP 的输入
注入只能注入按住状态、无法产生 just_pressed 边沿，手动边沿检测让真实键盘和
自动化测试走同一条代码路径。新增"按一下触发"的动作请沿用这个模式。

## 3. DreamGap / 世界变慢（`WorldTimeManager`）

游戏的世界变慢能力统一命名为 **DreamGap**。当前实现载体是 Autoload
`WorldTimeManager`，重命名前需用户明确许可。

**当前架构是方案 A（局部时间倍率），必须保持：**

- `Engine.time_scale` 从未被使用。**不要引入它**，也不存在需要迁移的兼容层。
- 世界对象通过在自己的 `_physics_process` 中调用
  `WorldTimeManager.get_scaled_delta(delta)` 主动拉取缩放后的 delta。
  这是唯一的接入方式，天然保证 UI、存档、暂停菜单、玩家不受影响
  （它们不调用它就不受影响）。
- 状态机：`READY → ACTIVE → COOLDOWN → READY`，持续时间和回充用真实
  时间在 `_process` 中计算，无额外 Timer 节点。
- 能量模型：`energy` 0..1（`get_energy_ratio()` 供恢复条 UI 读取）。
  ACTIVE 按 `max_slow_duration` 放电，提前收招保留剩余能量；COOLDOWN 按
  `cooldown_duration`（空→满的满充秒数）回充，**回满才回 READY**——
  能量不满不能再次激活。`reset_state()` 直接回满。
- 防重复激活已内建：`request_slow_time()` 非 READY 时返回 false。
- 已有 Signal（表现层只允许通过这些监听，禁止反向耦合）：
  `slow_time_started`、`slow_time_ended`、
  `slow_time_state_changed(new_state)`、
  `slow_time_energy_changed(active_remaining, cooldown_remaining)`。

规则：

- 世界减速和视觉显形效果保持可分离（参考 `slow_time_visual_test.gd`：
  纯 Signal 单向监听，Manager 不知道表现节点的存在）。
- 不允许任何脚本逐个查找并控制敌人或平台；不要每帧遍历场景树寻找受影响
  对象。新对象自己拉取 scaled delta，或未来通过统一组件接入。
- 新增的敌人/平台/机关通过 `DreamAffectedComponent`（子节点）统一接入：
  `enum DreamEffectType { TIME_SCALE, VISUAL_REVEAL, BOTH }`、
  `custom_time_scale`（<0 用全局倍率）、`get_scaled_delta(delta)`、
  开启/关闭 Signal 回调、`auto_apply_reveal` 自动切换父 CanvasItem 可见性。
  它内部基于 WorldTimeManager，不是第二套时间系统。旧对象
  （moving_platform / test_enemy）直连 manager，保留不强迁。
- 玩家侧 `DreamGapAbility` 组件只负责输入、激活/提前结束请求和 UI 信号
  （`ability_started/ended`、`ability_denied`（按下但能量未满，UI 拿去做
  可见反馈——静默 no-op 看起来像 bug）、`cooldown_*`、`duration_changed`）。
  持续时间与冷却的状态机**留在 WorldTimeManager**（充当 DreamGapManager
  角色），不要把计时逻辑搬进能力组件或玩家脚本。能力 UI 一律监听
  DreamGapAbility。松开判定带 2 物理帧防抖（Windows 对按住的扩展键自动
  重复时会合成假 Shift 抬键事件，一帧假松开不该收招）。
- 场景切换、玩家死亡、读档、返回主菜单时不得残留 ACTIVE 状态：调用
  `WorldTimeManager.reset_state()`。LevelBase `_ready` 和
  `SaveManager.load_game()` 已自动调用；不走 LevelBase 的旧场景或自定义
  流程必须自行调用。
- DreamGap 的临时激活状态不写入存档；读档后应处于未激活状态。

## 4. Save System（`SaveManager`）

- 现有存档/读档功能已测试可用，**必须保持兼容，不要重写**。
- 存档文件：`user://save_slot_%d.json`，槽位 1–3，JSON 格式。
- 现有字段（一个都不许改名）：`save_slot_id`、`created_at`、
  `last_saved_at`、`current_scene`、`checkpoint_id`、`player_position_x`、
  `player_position_y`、`play_time_seconds`。
- 字段 `use_level_spawn`：新档写 `true` 表示"还没有真实坐标，用关卡自己的
  SpawnPoint"，`save_game()` 每次自动清成 `false`。旧档缺字段默认 `false`，
  行为不变。**不在 `REQUIRED_KEYS` 里**，改它不需要升 `save_version`。
- **陷阱警告**：`REQUIRED_KEYS` 校验缺字段即判定存档损坏。因此**新增字段
  绝不能加进 `REQUIRED_KEYS`**（会让所有旧存档失效），读取时一律用
  `data.get("new_field", 安全默认值)`。
- `save_version` 当前为 **2**（`SaveManager.SAVE_VERSION`）。无该字段的旧存档
  读为版本 0，新字段全部走安全默认值，旧存档永远不失效。调整存档格式
  必须递增版本号并附迁移逻辑。已有迁移（都在 `_read_validated()` 内，
  只改值不改盘上的 `save_version`，下次 `save_game()` 才落新版本号）：
  - **< 2**：`player_position_y` 加 `LEGACY_CENTRE_ORIGIN_OFFSET_Y`（24）。
    玩家原点从身体中心改到脚底，旧档存的是中心坐标，不补偿会读档后悬空
    半个身位。
- 写入安全已实现：先写 `.tmp` 再替换正式文件，写入失败不破坏已有存档。
  保持这个路径，不要改回直接写。
- 所有文件 I/O 只在 SaveManager 内进行；UI 和关卡脚本只调用其公共 API
  （`create_new_save` / `save_game` / `load_game` / `delete_save` /
  `save_exists` / `get_save_summary`）。已有 API 名称保留，不要为了对齐
  别的命名习惯而改。
- 只写基础类型（int/float/String/bool）进 JSON，不写节点引用或 Object。
- 需要持久化的系统提供 `get_save_data() -> Dictionary` /
  `load_save_data(data: Dictionary)` 接口，由 SaveManager 在
  save_game/load_game 里汇总（StoryFlagManager 已按此接入，字段
  `story_flags`）；不建自动序列化框架。
- 明确区分关卡临时状态（不入档）与跨存档持久状态（入档）。
- 读档前后：强制恢复正常世界速度、清除 DreamGap 计时、玩家输入状态正常。

## 5. Interaction（已实现）

- 基类 `Interactable extends Area2D`（`scripts/components/interactable.gd`）：
  `can_interact(player)`、`get_interaction_prompt()`、`interact(player)`。
  子类只重写 `_on_interact()` 和可选的 `_on_blocked_interact()`（Flag 条件
  不足时的替代反馈）；一次性消耗、`interact_priority`、`required_flag`
  门槛由基类处理。注意：优先级字段叫 `interact_priority`（Area2D 原生已有
  `priority`，勿撞名）。
- 玩家只挂一个 `InteractionDetector`（player.tscn 已内置，检测半径 56）：
  进出注册候选、按 interact_priority + 距离选目标、`prompt_changed` /
  `target_changed` 信号发提示、E 键调用 `interact()`。输入锁激活期间
  不触发（对话中不会重复交互）。
- 玩家不需要也不允许知道对象是门、记忆物、机关还是剧情道具 —— 具体结果
  由交互对象自身处理，不把这些逻辑硬编码进玩家脚本。
- 新交互物一律继承 Interactable，不建第二套检测系统。回归测试：
  `tests/test_interaction.tscn`。
- **调查状态**（2026-12-20，基类内建）：`get_inspect_state()` 返回
  `InspectState.UNSEEN`（没成功调查过）/ `SEEN`（当前内容看过）/ `UPDATED`
  （看过旧内容，之后版本涨了）。只表达「这里还有没有新东西」，**不影响能不能点**
  ——看过的东西照样能再调查；真正一次性的仍用 `one_shot`。
  - 成功交互才算看过；门槛没过走 blocked 路径**不算**。基类在 `_on_interact()`
    之前记成看过，`is_revisit()` 在 `_on_interact()` / `interacted` 回调里告诉
    子类这次是不是在重看。
  - `revisit_prompt_text`：SEEN 时的提示，留空沿用 `prompt_text`；UPDATED 回到
    `prompt_text`。TextInteractable（及 AnimatedTextInteractable）另有
    `revisit_text`：SEEN 后再看放短版回顾，留空重放 `display_text`。
  - 剧情让这里多出新东西：Director 在 `_apply_<节点>()` 里调
    `set_content_revision(n)`（幂等，现场链路和恢复链路都调它，**不要另造
    「有新内容」Flag**）。
  - 持久化：填 `inspected_flag`（如 `courtyard_01.inspected.old_painting`），
    基类把「看过的内容版本」当 int 写进 StoryFlagManager 持久层，随
    `story_flags` 入档，不改存档格式。留空 = 只在节点存活期间记得，重进关卡
    回到 UNSEEN。这个 Flag 名入过档就不许改。
  - **哪些点填 `inspected_flag`**（2026-12-20 已给现有关卡填了 34 个，Flag 名 =
    `<level_id>.inspected.<节点名转 snake_case>`）：纯调查点（看 / 读 / 回忆，
    TextInteractable、花窗、信件、Director 驱动的调查点）填；**动作点不填**——
    `one_shot`、门与出口（LevelExit / StoryDoor / 翻窗离开）、机关或拼图入口
    （BoxSpot、ShelfTrigger、佛像暗格）、踩木板、PassageGate 清杂草、
    「进不进窗」的选择、NPC 对话。原因：动作没做完就变淡，等于告诉玩家
    「这里没事了」。多分支阅读的 ChoiceTextInteractable（interior_01 书架）也没填：
    看了一支就变淡，另一支就被藏了。
  - 已接 `set_content_revision()` 的地方：旧院侧窗（丫鬟谈过、成了入口 → 1）。
    courtyard_01 墙根打完墙后换成「墙外有人守着了」，**没有**抬版本（重新亮起会把
    玩家从该捡的木板那里引开，要不要亮由用户定）。
  - 表现层（眼睛图标、光圈）监听 `inspect_state_changed(state)` 或在目标切换时读
    `get_inspect_state()` 自己决定怎么变；基类不碰视觉。**图标怎么表现由用户
    定**。已定（2026-12-20）：`InteractionPrompt`（`scripts/ui/interaction_prompt.gd`）
    的眼睛在 SEEN 时**变淡、停呼吸**（`seen_alpha` 默认 0.35），UNSEEN / UPDATED
    照常呼吸；看过 ⇄ 有新内容之间按 `seen_fade_speed` 渐变，切换目标直接到位。
    只改 `Eye` 的 modulate——根节点 modulate 是 Director 藏提示用的，别占。

### 5.5 叙事编排：StoryDirector（已实现）

- 交互物、Cutscene、NPC、DialogueBox 只回答"我怎么工作"；
  **"为什么现在发生这件事"一律归 StoryDirector**。剧情依赖汇聚到 Director，
  不要让演员之间互相操作（NPC 直接开门、Cutscene 直接推信物都是错的）。
- 每个正式关卡一个 `<level>_story_director.gd`，继承 `StoryDirector`，
  作为关卡根的**直接子节点**。**不要做成 Autoload**，也不要做全局
  StoryController。
- 子类实现三个钩子：`_connect_actors()`（只连线，禁止读剧情状态）、
  `_restore_story_state()`（幂等摆终态）、`_on_story_ready()`（可选开场）。
- **时序**：Godot `_ready()` 子先于父，Director `_ready()` 时玩家还没放置、
  `clear_session()` 还没跑。所以恢复挂在 `LevelBase.level_started` 上，
  基类已代劳，**不要把恢复逻辑写进子类的 `_ready()`**。
- **每个剧情节点写成两个函数**（读档不重播的唯一保证）：
  `_on_<事件>()` 现场触发一次（幂等闸门 → 写 Flag/Memory → 触发表现）；
  `_apply_<节点>()` 幂等摆终态、不播表现，现场链路和恢复链路都调它。
  演员配套提供成对方法：`enter_scene()`/`set_present()`、`open()`/`set_unlocked()`。
  **不要为了恢复表现另造 Flag。**
- `Cutscene` 禁止写剧情 Flag、推进信物、解锁门、生成 NPC、决定下一段剧情；
  演完发 `finished`，后果由 Director 决定。它持独立输入锁来源 `cutscene`，
  与 `dialogue_box` / `memory_box` / `area_switch` 并存，只释放自己那一把。
- `StoryNPC` 禁止在 `_process` 里查 StoryFlagManager 决定自己出不出现。
- DialogueBox 不当导演：它只管显示/分页/推进/关闭/玩家锁。
  "读完文字后触发某事"的 pending 标记**放在 Director 里**，不要留在关卡脚本。
- 关卡脚本（`old_courtyard.gd` 一类）只留：相机跟随、提示 Label、
  文本布线、场景切换机制。剧情判断一律不许写进去。

## 6. Narrative / Story Flags（已实现）

- 剧情进度统一由 `StoryFlagManager`（Autoload）管理，接口：
  `set_flag` / `has_flag` / `get_value` / `set_value` / `clear_flag`，
  ID 用 `StringName`。`persistent` 参数区分入档与 session（session 由
  LevelBase 进关时 `clear_session()` 清除）。
- Flag 命名有层级、可读：`chapter_01.intro_finished`、
  `chapter_02.shoe_received`。禁止 `flag_1`、`event_a`、`done_03`。
- 可派生的条件用函数计算，不重复存储。
- 已接入 SaveManager（字段 `story_flags`）；旧存档无该字段时默认空字典。
- 不在各场景散落独立布尔变量；对话文本不硬编码在玩家或关卡脚本中。
- Flag 值只允许 JSON 基础类型（bool/int/float/String）。

## 7. Level（LevelBase 已实现）

- 新关卡和测试房一律继承 `LevelBase`（`scenes/levels/level_base.gd`）：
  `level_id`、`movement_mode`（默认 SIDE_SCROLL）、出生点
  （`spawn_point_path`）、存档位置恢复（仅当存档
  `current_scene` 指向本场景）、进关自动 `WorldTimeManager.reset_state()` +
  `StoryFlagManager.clear_session()` + `clear_input_locks()`、
  `on_level_started()` / `on_level_completed()` 钩子。子类重写 `_ready`
  必须调用 `super._ready()`。
- 旧场景（TestLevel、dream_platforming_test）暂不强制迁移；逐步迁移。
- 基础系统测试放独立测试场景（`res://tests/` 或
  `res://scenes/levels/` 下的 test 场景），不要在正式剧情关卡里测试。

## 8. 目录规范

当前采用"按职责分目录"（见 CLAUDE.md）：`scenes/`（levels / player / ui /
components / props）、`scripts/`（autoload / components / globals）、
`assets/`、`resources/`。

- 新文件放进符合职责的现有目录即可；未来若迁移到 `autoload/`、`core/`、
  `player/`、`gameplay/` 等结构，采用渐进方式：先放新文件，不批量搬旧文件。
- 移动已有文件必须确认所有 `.tscn` / `.gd` 中的 `res://` 路径引用同步更新，
  风险高时保留旧路径。优先保证项目持续可运行。

## 9. 修改流程

每次修改前：

1. 阅读本文件。
2. 通过 Godot AI MCP 检查相关场景、脚本和依赖的实际状态
   （`editor_state`、`scene_get_hierarchy`、读脚本内容）。
3. 复用已有系统（先查第 0 节的清单）。
4. 明确本次会修改的文件；不碰无关功能。

每次修改后：

1. 检查 GDScript parser error（Godot AI `logs_read` / 脚本校验）。
2. 运行相关测试场景，查看 Debugger 和输出日志。
3. 确认存档/读档仍然工作。
4. 确认 DreamGap 仍然工作（激活、结束、冷却、玩家不减速）。
5. 检查节点路径、资源路径、Signal 连接有效；编辑器改动后保存场景。
6. 列出修改文件、说明新增数据流、说明仍存在的风险或技术债务。

### 验证诚实性

- Godot AI 可用时直接运行场景验证；连接失败时明确说明，并区分
  "静态检查结果"和"已在 Godot 中实际运行验证的结果"。
- MCP 无法注入按键边沿（只能注入按住状态），依赖 just_pressed 的行为
  需人工按键测试 —— 本项目玩家输入已按第 2 节的约定规避了这一点。
- 不要声称功能通过测试，除非实际运行过或明确说明了验证方式。

## 10. 后续开发复用指引

| 新增内容 | 复用什么 |
| --- | --- |
| 新移动平台 | AnimatableBody2D + 子节点 `DreamAffectedComponent`，运动用组件的 `get_scaled_delta()`（旧例 `moving_platform.gd` 为直连写法） |
| 新敌人/机关 | 同上：挂 `DreamAffectedComponent`，`_physics_process` 拉取组件 scaled delta，碰撞发 Signal |
| 新 DreamGap 显形物体 | `DreamAffectedComponent` + `effect_type = VISUAL_REVEAL`（或 BOTH）；自定义表现关掉 `auto_apply_reveal` 听 `reveal_changed` |
| 新剧情交互物 | 继承 `Interactable`，重写 `_on_interact()`，不写进玩家脚本 |
| 新记忆收集物 | `MemoryPickup`（`scripts/components/`，`one_shot = true`）；**不要**再配一个 `got_xxx` Flag |
| 新的画廊 CG | `resources/cg/` 加一个 `CGEntry` `.tres`（自动注册）；在 Director 里 `GalleryManager.unlock_cg(id)` |
| 新关卡（横版连续滚动） | 复制 `courtyard_01.tscn`，换背景 / Props / Director；相机用 `FollowCamera2D`，出口用 `LevelExit` |
| 关卡禁跳跃 | 关卡根节点设 `player_can_jump = false`（LevelBase 会下发给玩家），**不要**新增 MovementMode |
| 全屏淡入淡出 | `ScreenFade`（`scenes/ui/screen_fade.tscn`），`await fade_out()` / `await fade_in()`；不要再内联 Tween |
| 单向通路 / 回不了头的区段 | `BacktrackTrap` + 一面 StaticBody2D 硬边界；数值进配置脚本，解锁时 `disarm()` |
| 新的机关谜题 UI | 参照 `RotaryLockUI`：自己 pause + 玩家输入锁，只发 `solved`，Flag 和后果交给 Director |
| 新的门 | `StoryDoor`（`scripts/components/`）：`required_flag` 和 / 或 `required_memory`，两者叠加 |
| 新剧情节点 | 写进该关的 `StoryDirector`：一个 `_on_<事件>()` + 一个 `_apply_<节点>()`，后者进 `_restore_story_state()` |
| 新演出 / 幻觉 | 继承 `Cutscene`，只写 `_perform()`，演完调 `finish()`；剧情后果交给 Director |
| 新剧情 NPC | 继承 `StoryNPC`，实现自己的进出场与台词；入场时机由 Director 决定 |
| 新剧情 Flag | 命名分层：`story.*`（跨关卡持久）/ `<level_id>.*`（本关持久）/ `<level_id>.now.*`（session）/ `test.*`（测试场景，**不许占用正式命名空间**） |
| 新记忆信物 | `resources/memories/` 加一个 MemoryEntry `.tres`（自动注册）；剧情处调 `MemoryManager.unlock_memory()` / `advance_memory()` |
| 信物文案随剧情变化 | `advance_memory(id)` 推进同一信物的阶段，**不要**新建重复道具 |
| 新存档字段 | `data.get("field", 默认值)` 读取；**勿加入 REQUIRED_KEYS**；需要时递增 `save_version` |
| 新正式关卡 | 继承 `LevelBase`，设 `player_path` / `spawn_point_path` / `level_id`；多区域横版探索参照 `old_courtyard.tscn`（AreaFlowController + exploration_area） |
| 新 2.5D 关卡 | LevelBase 的 `movement_mode` 设为 `DEPTH_2_5D`，场景结构（YSortRoot / 固定前后景 / 可行走区边界 / 相机 X 跟随 Y 固定）参照 `tests/whitebox_25d/whitebox_25d.tscn`；参与排序的物件原点放在接触地面的那一点 |
| 新探索区域 | 在关卡 AreaContainer 下复制一个区域节点（exploration_area.gd + SpawnPoint + ExitTrigger），平移到新位置即接入流转 |
| 纯文本调查物 | `text_interactable.gd`，文案写在 `display_text` 导出属性；重看的短版写 `revisit_text`，要跨读档记住填 `inspected_flag` |
| 调查点「看过 / 有新东西」 | 基类 `get_inspect_state()` + `inspect_state_changed`；剧情更新内容用 `set_content_revision()`（写在 `_apply_*` 里） |
| 能力 UI（冷却条等） | 监听玩家 `DreamGapAbility` 的 `cooldown_changed` / `duration_changed` 等信号 |
| 对话/过场锁玩家 | `player.begin_interaction()` / `lock_input(&"来源")` 配对解锁 |
| 拖放摆放 / 拼贴谜题 | `CollageBoard` + `CollagePiece` + `CollageSlot`；摆放期间关卡自己锁玩家；多块需玩家确认才开演时开 `require_confirm` |

## 11. 特别限制

- 不要推翻已经可运行的存档系统和世界变慢系统。
- 不要未经检查就新建重复的 SaveManager、DreamGapManager 或第二套时间系统。
- 不要引入 `Engine.time_scale`。
- 不要修改与架构无关的美术资源；不要重写正式关卡。
- 不要一次性把旧脚本拆成大量小文件；不要一次性批量移动已有资源。
- 不要建大型依赖注入框架、巨型 EventBus，或不必要的第三方插件。
- 不要只创建空脚本/空目录而不接入实际功能。
- 修改输入映射、Autoload、渲染或导出设置前必须征得用户同意。
- 关卡最终构成、剧情含义、视觉象征、恐怖节奏、手感终调、美术方向
  由用户决定，Agent 不独立拍板。
- Before making changes, analyze the required modifications. Batch all file edits first. Minimize MCP calls. Only run Godot once after completing the implementation.
