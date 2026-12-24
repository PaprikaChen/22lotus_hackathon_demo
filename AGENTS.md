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
    跳跃）。`ask()` 的选项文字全都能用鼠标点（移上去高亮、点下去选定），不受 `advance_on_click` 管。
    **所有**交互与对话文字统一走这个框，禁止各处自画浮动文字。
    立绘：丽娘、丫鬟春香有默认立绘；家丁没有，只有调用方递了才显示（目前只有 c01 窗边偷听的
    剪影 `jiading_silhouette_portrait.png`，由 `tools/build_jiading_silhouette.py` 从 c03 突脸图生成，
    调色改脚本顶部的常量再重跑）。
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
  触发/重置/硬边界/重生 x、45° 档位与半档阈值、各段时长、谜底格数、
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
    解开的那一刻写 Flag `courtyard_02.arrival_pending`，c02 开头（`_play_arrival()`）停一拍，
    丽娘说三句关于这把锁的话（`ARRIVAL_THOUGHT`），说完清掉 Flag 再存档，所以只说一次。
  - `scripts/ui/screen_fade.gd` + `scenes/ui/screen_fade.tscn`（ScreenFade，
    layer 95）：**项目唯一可复用的全屏淡入淡出**，`fade_out()` / `fade_in()`
    均可 await，重入自动掐掉上一个 Tween。只管画面黑白，不锁玩家不切场景。
  - `scripts/ui/rotary_lock_ui.gd`（RotaryLockUI）+ `rotary_lock_ring.gd`
    （RotaryLockRing）+ `scenes/ui/rotary_lock.tscn`（layer 70）：三层共用
    同一个 ring 脚本（四叶草 / 圆环 / 瓷瓶三种占位画法），命中按
    内→中→外询问 `contains_point()`，外层花瓣不遮挡里层；判定依据是
    **三层各停在离起点第几格**，不分先后（2026-12-23 用户定；拨过头可以退回来，
    点「开锁」才结算，不对就先抖一下、抖完归位）。
    固定背板 `Root/LockCenter/Plate`（`rotary_lock_plate.gd` +
    `rotary_lock_plate.gdshader`，八瓣 = 八格）只显示不判定：转动时按格亮起
    花瓣，松手后退光，由每瓣三个圆孔（由内到外：瓶 / 圆环 / 花）记住各转了几格。素材在
    `interactables/courtyard_01/lock/`（960×960，图心 = 锁心）；花瓣层缩到 0.88，
    否则会盖住圆孔。每次打开界面三层都回起点。换正式美术只需给
    ring 的 `visual_texture` 挂图，旋转逻辑不动；音效是两个独立
    AudioStreamPlayer（`detent_sfx` / `unlock_sfx`，**当前无素材，安全静默**）。
    界面右下角有“跳过谜题”；点击后必须复用正常成功链路发 `solved`，
    仍由 Director 写 Flag 和切关，UI 不得自行改剧情状态。
    **转错后的三步提示**（2026-12-23 用户定，次数在 `InnerGateLockConfig.HINT_*`）：
    第 1 次锁界面左下出一句念头；第 2 次再出一句提醒出去看，此后关掉界面门口 4 瓶 / 5 花 / 2 灯笼
    依次发光（`Background/LockClueGlow` = `scenes/components/lock_clue_glow.tscn`，
    发光图在 `interactables/courtyard_01/lock_clues/`，位置 = 中景原图像素 × 0.6，
    中景重画挪了位置要跟着改）；第 4 次“跳过谜题”亮一次。锁只数次数、发
    `rejected`，给什么提示由 Director 决定；一层都没动就点「开锁」不算；
    次数不进存档，重进关卡清零。
  - 月洞门牌匾 `Props/MoonGatePlaque`（x=8300）：TextInteractable + 子节点 `InsetView`（共用
    `keyframe_inset_view.tscn`，单帧 `moon_gate_plaque.png`）；字走对白框，
    Director 的 `_show_inset_with_dialogue()` 让图随字开关。大门 `Props/GateSpot` 同一做法，
    两帧 `gate_knocker_01/02.png`（第二帧 = 两格都在，已按原画布位置合成）。
  - 门本身仍是 `LevelExit`：`required_flag` = `courtyard_01.inner_gate_unlocked`，
    锁着时按 E 走基类的 blocked 路径 → Director 接 `interaction_blocked`
    弹锁界面；`solved` → Director 写 Flag（**唯一写它的地方**）→
    `_apply_inner_gate_lock()` 摆终态。读档恢复走同一条路。
  - 回归：`tests/test_courtyard_01.gd`（陷阱 / 档位 / 判定 / 门槛，headless
    可跑）；`tests/test_rotary_lock_view.tscn` 是占位视觉的肉眼检查房。
- 箱笼碎片 / 两次翻墙（2026-11-16，灰盒，台词全部占位）：流程见
  `DEMO_STORY_FLOW.md` c01 表第 5a、11–15 步，c02 表第 5a 步，c03 表第 9a、10a–10e 步。
  - **c01 落地**（2026-12-24 用户定稿）：新档第一次进关，等前情提要的黑幕淡完，丽娘说要找出路（三页，`_play_landing()`）。
    靠存档的 `use_level_spawn` 认“刚落地”，写 `courtyard_01.landed` 只说一次；F6 单开没有新档，不会出。
  - **c01 第一次**（`courtyard_01_story_director.gd`）：Flag
    `courtyard_01.cat_encountered` / `wall_examined` / `wall_attempt_finished`。
    墙下固定着 `Props/WestWall/BoxSkeleton`（箱子的底座 + 后板，和 c03 同一副；纯静态、一直显示，
    画在大木板后面）。
    调查墙根 → 【山鸟刻记】、`Props/WestWall/BigFragment` 可踩 → 站上去 → 裂开
    （`BoxCollapsed` 碎木头）→ 家丁限时二选一。过关：写 `wall_attempt_finished`、交还操作，
    墙下亮出 `Props/WestWall/FragmentPickup`（箱子碎片拾取物，见下）→ 按 E 画中画 → 再按一下 →
    梦奁 `travel_trunk_fragment` 阶段 0 + 一次性 Tab 用法提示。“木板收没收”只看
    `MemoryManager.has_memory(travel_trunk_fragment)`，不另记 Flag。
  - **前置条件**：`wall_attempt_finished` 且木板已收下之前 `InnerGateTrap` 处于
    `disarm()`，旋锁门按 E 只给一句念头、不弹锁；之后 `arm()` 并正常弹锁。
    开锁后仍由 `_apply_inner_gate_lock()` 永久撤掉陷阱。
  - 家丁限时二选一（学猫叫 / 不作声）：`scenes/levels/courtyard_01_guard_encounter.gd`（RefCounted），
    倒计时从 DialogueBox 进入选择态开始算（`guard_choice_seconds`，默认 7），超时 = 不作声。
    选错 → `Cutscenes/GuardCaught`（`scripts/narrative/guard_caught_cutscene.gd`，
    演完停在全黑）→ Director 送回 SpawnPoint、木板复原、亮起。会话级 Flag
    `courtyard_01.guard_caught_once` 控制重来时先给猫叫提示。
  - **c01 柳树石像闪现**（2026-12-24 用户指定，照录屏做）：`Background/MiddleAmbient/StatuePeekWillow`，用
    `peek_scare.gd` 的「全屏闪黑」组，节奏和 c03 墓碑妈妈同一段录屏：黑 0.035 / 0.07 / 0.2 / 0.37 秒，中间正常画面
    0.1 / 0.17 / 0.4 秒，石像趁第三下黑出现、趁第四下黑消失；不锁玩家，写 `courtyard_01.scare.statue_willow` 只播一次。
    音效 `sting` = `assets/audio/sfx/scare/statue_flash_scrape.wav`（琴弓刮铁丝，用户 2026-12-24 从四个备选里选的 D），第三下黑开始时放。
    触发线 x3370：丽娘一直往右走时，石像露面刚好在画面七成处。位置（画布 6526, 700）由录屏和长卷配准量出。
    贴图 `assets/art/sprites/courtyard_01/jumpscare_statue/statue_willow.png` 是**从录屏里抠的**（本机没有
    「石像突脸」原图层），已换算到画布原尺寸；拿到原图后裁到同样范围覆盖即可。回归在 `tests/test_courtyard_01.gd`。
  - **c01 香炉**（2026-12-23 用户改，可选）：`Props/IncenseBurner` 用 `ChoiceTextInteractable`。看香炉 → 翻到
    “香灰里似乎有什么东西。”时选项同时出（Director 听 `line_shown` 自动推进一步）→ 选“翻出来看看”才铺
    `PaperOverlay` 并放纸条文字（`option_texts[0]`），写 `courtyard_01.incense_note_read`；选“算了”下次再问，
    眼睛提示保持“还有东西”（抬内容版本）。拿出来过之后由 `_apply_incense()` 清掉选项，再调查直接看纸条。
    第一次读完丽娘接一段 `INCENSE_NOTE_THOUGHT`。
  - **说明后面接丽娘的话**（2026-12-24）：`TextInteractable.thought_text` 不空时发 `thought_requested`，由
    `courtyard_level.gd` / `interior_01.gd` 等说明关掉再用她的对话框放。只有固定的一段话才填它；要看 Flag、只说一次的归 Director。
  - 本关 `Bgm` 暂时 `autoplay_on_ready = false`（2026-11-16 用户要求先停掉）。
  - **c02 第二块**：`Props/BoxFragment`（箱子碎片拾取物，x2600 占位），收下写
    Flag `courtyard_02.box_fragment_taken`，`advance_memory` 到阶段 1。`ToCourtyard03` 要
    读过药圃笔记（2026-12-23 用户定）**并且**捡了这块才放行：`required_flag` 由 Director 的 `_apply_exit()`
    切换（先 `herb_note_found`，读过再换成这个 Flag），缺哪样碰到出口就提醒哪样、不切关，都缺一次说全。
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
    字幕引号用“”，署名“云游”（母亲笔名）。
    **先后顺序（2026-12-23 用户改）**：石像一开始不能调查 → 调查药圃 `Props/FlowerSpot`，字关掉的
    同一刻三尊石像换成睁眼的（`Background/StatuesEyesOpen`，`statues_eyes_open.png`，从中景同位置裁出、
    只有眼睛不同，z -1 盖在 Backdrop 上、FlowerRig 照旧画在它前面），写 `courtyard_02.statues_awake` →
    走开 `notice_walk_distance`（260 px，左右都算，石像还在画面里才触发）丽娘自语“刚刚这些石像就是
    睁着眼睛的吗？”，写 `courtyard_02.statues_noticed` → 中间那尊的微光 `Background/StatueGlow` 亮起
    （叠加混合 + 现成的 `BrightnessPulse`；`statue_glow.png` 由 `tools/build_courtyard_02_statue_glow.py`
    烤出）、`StatueCompartment` 才能调查，等待期间优先级高于重叠的药圃 → 读完笔记微光收掉，丽娘接一段
    自语 `HERB_NOTE_THOUGHT_*`（“云游……又是云游……”，只在第一次读完说；没拿出 c01 香炉纸条的则去掉“又是云游”，
    查 `courtyard_01.incense_note_read`）。
    全部状态由 Director 的 `_apply_statues()` 按 Flag 摆，后一个 Flag 包含前面的；旧存档只有
    `herb_note_found` 也算走完。读过笔记时 `set_revealed(true)`。画中画里 E / Esc 离开，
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
    （`courtyard_03` 的 `Bgm` 暂时 `autoplay_on_ready = false`，2026-12-23 用户要求先停掉。）
    墙下固定着箱子的底座 + 后板 `Props/WestWall/BoxSkeleton`（拼好前一直显示，提示拼箱位置；
    拼好后由 `_apply_wall_box()` 换成 `BoxAssembled`，图是 `wall_box/wall_box_assembled.png`，0.6 倍、
    按 PSD 原位和底座对齐，2026-12-24；站位 `BOX_TOP_Y`、`BoxBodyShape`、`ServantCrowd.fall_offset.y`
    三处按这张图的箱面配好，换图要一起改）。香炉回忆结束前它用 `BOX_DORMANT_TINT`（0.5）压暗、
    不抢眼，回忆结束恢复原亮度（用户 2026-12-21 要求）。
    `Props/WestWall/BoxSpot` → `BoxAssembly`（`scripts/ui/box_assembly_ui.gd`，复用
    CollageBoard，只发 `assembled`；Flag `courtyard_03.box_assembled`，即存档）→
    站上去（用户 2026-12-22：从站上箱子到摔下去一直是**背影**——Director 的 `back_pose_texture` =
    `sprites/liniang/liniang_back.png`，`_set_back_pose()` 在 PlayerVisual 下现建 Sprite2D `BackPose`、
    照抄玩家 Sprite 的缩放偏移并藏起 Sprite，摔落转 PlayerVisual 时跟着转；黑下来后删掉换回）→
    `Cutscenes/WallMemory`（`scripts/narrative/mother_wall_memory_cutscene.gd`，2026-12-23 换成用户的
    17 帧逐帧动画「妈妈跳墙假回忆.psd」，每帧停多久在 `frame_seconds`；素材 `assets/art/cg/wall_memory/`
    由 `tools/split_wall_memory_psd.py` 拆成一张共用夕阳底 + 每帧裁好的线稿 + 嘴 / 叶子小补丁，
    后台线程边放边读、只留当前帧和下一帧，**别改成 preload 或写进 .tscn**，否则进关就全部占着显存；
    会话 Flag `courtyard_03.wall_memory_seen` 控制只放一次）→ 扒墙撑不上去 → 心声 →
    **被家丁发现**：`Cutscenes/ServantCrowd`（`scripts/narrative/servant_crowd_cutscene.gd`，
    不挂 class_name，2026-12-22 换掉墙头那张代码画的占位脸）：上下黑边收到 590 → 灯谜墙左边三扇花窗里，
    家丁脑袋（复用 `courtyard_03_loop2/jumpscare_servant/servant_face.png`）**分批**出现（用户 2026-12-22：
    “几个几个一起出现，总共四五帧”）：默认 `wave_count` 4 批（看过 5 批后定 4 批）、按 1:2:3:4 递增（36 个 = 4/7/11/14），
    **只在冒脑袋时闪**（用户 2026-12-22：“闪一下就多几个脑袋，都出现之后就不用再闪”）：每批闪一下 =
    黑 0.1 秒（趁黑放好这批）→ 冷白过曝 0.08 秒 → 回到静止画面（自建 CanvasLayer 40，黑色压暗 + 叠加冷白，
    在 FrameBars / 对白框之下；静止时的底子随脑袋增多从 0 压到 0.3，只在每次闪完换一档），批与批之间画面不动；
    `wave_flicker_beats` 调每次闪几下明暗，`flicker_between_waves` 打开退回旧草稿的从头到尾乱闪；
    批间隔 0.8 → 0.65 → 0.5 秒，第一批后约 2 秒挤满，挤满后不再闪；
    `wave_count` = 0 退回一个一个从最近的窗沿滑进来、把旁边的往外顶（现建在 `Background/BehindMiddle` 下，PSD 坐标；每扇窗一个
    `clip_children` 多边形 = 窗洞凸包，脑袋不会漏到墙头天空里）→ 挤满发 `crowd_filled`，Director 放
    诡异版对话框「小姐，找到您了……」（用户 2026-12-22 给定原文，不再打马赛克；c03 场景的
    `DialogueBox.boss_speakers` 列了「家丁」→ 游廊同款 Boss 黑团框；Director `_say_guard_line()` 照搬游廊花窗家丁
    第三句的动法：`tremble_current_line(2.4, 14)` 字逐个打颤、`set_boss_agitation` 1.17 + 渗墨 0.4 + 约 1.06 秒一跳的
    心跳 0.34，关框复原 1.0；同时放 `guard_laugh_sound` = `assets/audio/sfx/laugh/servant_laugh.ogg`，CC0 录音
    三截叠成一群人笑，用户 2026-12-22 选的 D；来源和备选见同目录 SOURCES.md），说完 `release()` → 丽娘摔下箱子（只动 `PlayerVisual` 的位移 + 绕脚底旋转，
    物理身体不动；默认定住待机帧不换帧——现有 fall / land 跳跃帧手里拿着蜡烛，c03 里她空手）→
    落地只震屏、不闪（`impact_flash` 默认 0）→ 硬切黑（ScreenFade 不透明）→ 演出停在全黑、现建节点全删、丽娘画面复原 →
    Director 黑着写 `courtyard_03.wall_attempt_finished` 和交接 Flag `hallway_chase.enter_fade_pending`、切 hallway_chase
    （用户 2026-12-24 定：**一共黑 2 秒，再用 2 秒慢慢亮起**，亮完丽娘才开口。2 秒从 c03 黑下来算起、含加载：c03 调
    `mark_black_start()` 记时刻，本关过场 `black_hold_seconds` 因此设 0；数字在 hallway_chase_story_director.gd 的
    `ENTER_BLACK_SECONDS` / `ENTER_FADE_IN_SECONDS`；离开 c03 的存档带着这个 Flag，读回来照样从黑幕演起）。整段 Director 把交互提示
    `UI/InteractionPrompt` 的 modulate 藏掉（人站在箱子交互区里）。**草稿**：脑袋数量 / 大小 / 批数 / 每批多少 / 快慢、
    每次闪的时长和明暗、摔落都是导出参数（`random_seed` 非 0 时每次一样），终稿归用户；音效只有家丁冷笑
    （过场的 `head_sound` / `impact_sound` / `flicker_loop` 还留空，要配真实录音）。肉眼检查：
    `tests/helpers/capture_servant_crowd.tscn`（开窗跑，从站上箱子走真实流程，逐帧存 PNG）。
    旧版躲灯（神之力自动觉醒、`WatchLantern`、`HideSpot`、`BoxCollapsed`、`SlowTint`）和
    `Cutscenes/GuardCaught` 节点还在场景里，只是收起不用。
  - 梦奁：`mountain_bird_mark`（山鸟刻记，目前只有 c01 一个阶段）、
    `travel_trunk_fragment`（箱子碎片，阶段 0–4；阶段 4 = 主屋里木头「醒了」，写箱子的来历）。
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
    左上角操作提示（`scenes/ui/control_hint.tscn`，LevelBase 自动挂）默认只写移动 / 交互 / 梦奁；
    本关用关卡根的 `control_hint_text` 换成带「空格 跳跃」「按住 Shift 神之力」的整行（用户 2026-12-24）。
  - 横向推进方式：长卷 `Backdrop`（按世界高度反推 scale）+ `FollowCamera2D`
    的左右闸门，**一个场景一整条长卷**，不分屏不传送。老的
    `ExplorationArea` + `AreaFlowController` 多屏流转只有 `old_courtyard`
    还在用，新关卡不要再走那条路。
  - **c03 = 第二次经过走廊**（2026-12-21，PSD「第二次循环新增东西+突脸」）：c01 和 c03 是同一张
    16366 宽的走廊长卷（第一次 / 第二次循环）。新增层由 `tools/split_courtyard_03_loop2_psd.py`
    导出到 `assets/art/sprites/courtyard_03_loop2/<组>/`，坐标见 `courtyard_03_loop2.json`（PSD 画布坐标）。
    挂法：几个容器节点 `scale = 0.6`，子节点直接填 PSD 坐标。
    `Background/BehindMiddle`（z -2，画在远景之后、中景之前）放灯笼区那处家丁突脸——从中景花窗的镂空里露出来；
    去程假山花窗那处家丁要夹在假山和墙之间（用户 2026-12-24 指定，也是 PSD 的叠放顺序），但假山和墙合在同一张中景图里，
    所以挂在 `Background/Loop2Middle/WindowOpening/ServantPeekWindows`：画在中景之上，`WindowOpening`（clip_children 只裁切、自己不画）
    用窗洞蒙版 `window_opening_mask.png` 把家丁限在两扇窗的镂空里，假山在后、窗棂和墙在前。蒙版由
    `tools/build_courtyard_03_loop2_patches.py --only=window_opening_mask` 从 PSD 墙层透明度导出；中景的窗改了要重导。
    `Background/Loop2Middle/FloatingFlowers` 用绝对 z 103 画在桥栏和丽娘前，复用药圃的 `FlowerRig`，
    裁切后花根线 y 600、摆动高度 570。其子节点 `BridgePond`（绝对 z -1）随花显隐，用 PSD 花层下的原始
    水面和小舟盖住中景里的两丛黑花（`tools/build_courtyard_03_loop2_patches.py` 导出，轮廓在 Polygon2D 上）。
    `Background/Loop2Middle` 其余物件（z -1，在中景之上、玩家之下）有倒地木马、`RibbonCleanPatch` + `RedRibbons`
    （4 帧 strip_animation，fps 1）、两处妈妈突脸。中景里还画着旧的浅色布条，红布条摆动时会露边，
    所以垫一块补底图：`tools/build_courtyard_03_loop2_patches.py` 用 c01 第一次循环的分层素材
    （middle_noanim + 烟第 0 帧 + 海棠枝）拼出无布条底图、按周围色差调色后只抠布条位置；美术若出了不带布条的
    c03 中景，换图后删掉补底即可。石像眼睛：`StatueEyes`（z 1，画在 Front 之后）下两组 `EyeFollowVisual`
    （左 / 右石像各两颗同一张眼珠图），上面压镂空的 `StatueFront`，眼珠只从眼眶里露出来；眼珠静止位置 =
    眼眶中心，向玩家方向最多偏 10 画布 px（玩家在左边时正好是 PSD 里的姿势）。旧的整幅眼珠图
    （`followeye.png` / `eye.png`）不再引用。红色人头灯笼 + 红光（PSD「灯笼（无用图层」虽标了无用，但用户
    点名要，分割脚本按名字单独放行，一层切成 6 张 `head_lantern_01..06`）：`Lanterns/LanternOne|Two/Art/
    HeadLanterns`（每盏各挂一个和所属灯笼同参数的 BrightnessPulse）+ `RedGlows`（PSD 不透明度 72% 设在 modulate
    上），挂在灯笼长图下面所以跟着漂、跟着回忆后右挪 450。**只在香炉回忆结束（settled）后出现**：Director 的
    `_show_lanterns()` 此时把灯笼长图贴图置空（蓝灯笼撤掉，Backdrop 算好的 scale 不变）、显示这两组；回忆前和
    解灯谜（灯谜版灯笼）期间都收着。人头灯笼放在灯笼原来的层（z 101，黑暗覆盖之上）。PSD 里它压在「黑暗覆盖」
    下面，但用户确认保持在上面（2026-12-21），别改回去。PSD 里的「黑暗覆盖」「回廊灯笼光」和现有的
    `Cover` / `LanternLight` 逐像素相同，没有重复挂。
    突脸 = `scripts/components/peek_scare.gd`（不挂 class_name）：玩家第一次走过 `trigger_x` → `Art` 按
    `positions` 逐个闪现 → 淡出，写持久 Flag `courtyard_03.scare.*` 不再播；`required_flag` 可加门槛，
    `sting` 接音效：两处妈妈都用 c01 柳树石像那声 `sfx/scare/statue_flash_scrape.wav`（用户 2026-12-24 定），两处家丁静默。**触发点、时长和先后都是占位，节奏归用户定**：去程 花窗家丁 x1600（见下）、柳树妈妈 x3600（用户要求妈妈别贴画面边，从 x3300 右挪：丽娘停在下桥处，妈妈约在画面七成处）；回程（`incense_memory_finished` 之后）墓碑妈妈 x4850、灯笼区花窗家丁 x6350。
    花窗家丁：`Art` 下 `Servant1..5` 是 PSD 里的五个位置（用户给图定的：第一扇窗三个、第二扇两个，全部正着）。用户 2026-12-24 定的五帧：
    左窗一个 → 右窗两个 → 五个一起 → 还是五个 → 硬切消失（`step_children` 写每帧亮谁，每帧 0.35 秒，共 1.4 秒），静音，不停住玩家。
    触发线 x1600：保证右窗已经进画面、五个全出来时丽娘还没走到窗前挡住。
    试过、没留下的：单人依次换位、六帧乱换人数、歪头倒挂、配“哼”声、五个齐出闪两下。别自己加回来。
    柳树妈妈带演出（用户 2026-12-21 指定，用 peek_scare 的「演出」组参数）：玩家当场停住、站着播待机（begin_interaction 锁输入、水平速度清零；裸 lock_input 会保持走路动画在原地迈腿）
    → `FrameBars` 上下黑边收到 590（同追逐战击杀演出：0.22 秒收、0.2 秒放）→ 妈妈自己快闪两下（亮 0.07 / 灭 0.12，参数在「自己快闪」组）→ 现身、2 秒淡出 → 放开黑边、解锁，全程约 2.8 秒；
    屏幕不闪（用户 2026-12-24 从全屏闪黑改回），不暂停关卡、不换镜头。
    墓碑妈妈仍是全屏闪黑：整个屏幕硬切纯黑四下（照用户 2026-12-22 给的录屏逐帧量的：黑 0.035 / 0.07 / 0.2 / 0.37 秒，
    中间正常画面 0.1 / 0.17 / 0.4 秒；没有泛白），妈妈趁第三下黑出现、只露面 0.4 秒、趁第四下黑消失；
    不锁玩家、不收黑边。参数在 peek_scare 的「全屏闪黑」组。
    回程墙下被家丁发现（10d）的过场复用同一张花窗家丁图，见上方「c03 第二次」。回归 `tests/test_courtyard_03_loop2.gd`。
  - **c03 灯谜与借火**（2026-12-23 用户改版）：灯谜和火是两件事，先后不限，都齐了才能点香炉。
    · 灯谜：`Props/LanternChangeTrigger` 打开 `scenes/ui/lantern_riddle.tscn` 的 `Puzzle`
    （`scripts/ui/lantern_puzzle.gd`）。三盏灯三则独立灯谜，点进去三选一；**谜面、选项、答案只改
    `scripts/globals/lantern_riddle_config.gd`（五通神 / 纸扎人 / 走马灯，均已定稿）**。选项是吊着的纸签（`lantern_riddle_tag.gd`），错签染血断线掉落、不再出现，没有失败。
    答错一次字条洇成半红；两次灯灭、镜头推近、灯笼发抖、血从嘴里淌满字条、全黑后流血泪的整脸（`face_blood_tears.png`，用户给图）扑近一闪（`riddle_strip_blood` shader，
    时长和抖幅是 Puzzle 的导出参数）。**灯笼本身不变红**（用户 2026-12-23 否掉，别加回来）。底图虚化是 `riddle_backdrop`。
    自己写 `COLOR` 的 canvas shader 要乘回 vertex 里的 COLOR，否则节点的 modulate 失效。
    答对得一块画像碎片，写 `courtyard_03.riddle_1..3_solved`；三则齐了写 `courtyard_03.lanterns_changed`（沿用旧名，**不再表示持烛**）。
    素材由 `tools/split_lantern_riddle_psd.py` 从「灯谜界面.psd」导出；`photo_1..3.png` 是同一脚本拿关卡原画拼的占位照片，三张同画布，重画直接替换。
    · 借火：`InvestigationPoint03`（墓碑）说完问「借火 / 不借」，借到写 `courtyard_03.fire_borrowed`；该 Flag 有且回忆未完即持烛
    （`lantern_candle.gd` 换 `liniang_candle.tres`）。
    · 香炉：`Props/IncenseMemoryTrigger` 没火提示点不燃；有火没照片不知道点哪件；都有才开三只香炉的近景（同一 tscn 的 `View`，
    `lantern_riddle.gd`），选对香炉由 Director 渐白进回忆。2026-12-24 用户给「香炉.psd」，可选的从罐子 / 花瓶 / 香炉换成三只香炉：
    左 `xianglu_2.png`、中 `xianglu.png`（照片上那只，唯一点得燃）、右 `xianglu_3.png`，由 `tools/split_courtyard_03_burners_psd.py` 导出，
    关卡里是 `Background/IncenseBurner2` / `3`；PSD 里罐子和花瓶还在，留作布景、不能点。选错出 `WRONG_BURNER_TEXT`。香炉未燃、火星、横条烟分别填 `unlit_texture`、`ember_texture`、
    `smoke_sheet`，空时借 c01。回忆结束撤烛，灯笼右移。回归 `tests/test_courtyard_03_riddle.tscn`。
  - `courtyard_03` 的香炉会跳到子关卡（Director 常量 `INCENSE_MEMORY_SCENE`，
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
    `locked_window_alpha` 并去成灰色（`window_grey.gdshader` + 墙后 `WindowGreyPane*` 灰底盖住
    窗洞里的绿底，灰度在 ColorRect 颜色上调）；轮到的那扇窗画 rgb 缓慢呼吸发亮（`active_window_glow`）；看过的
    随时可以再看，只放画面不放台词和旁白。**鱼群引路**：进关起鱼群（Director 的
    `fish_school_path`）就围在轮到的那扇窗下面绕圈（和木板同一深度，`fish_guide_y` 负数 =
    跟 FishFragment 走），每看完一扇 `glide_gather_to()` 整圈游到下一扇窗下
    （`fish_guide_speed`）；聚着时不单条受惊，所以平时自由游 / 受惊散开的样子要等木板那段
    惊散之后才看得到。测试要测自由游动时先 `release()`，测完 `refresh_fish_guide()` 围回去。第一次看：窥视回忆打开后先
    `MemoryPeepView.set_dismiss_enabled(false)`，由关卡里的 `MemoryLines`
    （`scripts/narrative/memory_line_player.gd`）把台词逐句放成 DialogueBox 下黑边字幕
    （春香淡蓝、旁白灰、其余白；有说话人的对白每页加“”（`quote_dialogue`），画外旁白不加；
    三段回忆均不播放人声，`young_liniang_voices` 留空，字幕按每页字数计时；
    E / 空格 / 点击跳到下一句）；放完才允许离开。
    台词里的 `cue` 交给回忆场景根节点的 `scripts/components/peep_cues.gd`：木马
    ride / soft / still 改骨骼摇幅，岁安绦 gust 让两根绦子起一阵风再落回。退出回忆后
    白幕不急着淡开，先在上面放旧版那段旁白（`NarrationOverlay`，`\n\n` 分页，本关开了
    E / 点击也能翻页），翻完才淡开；第一扇看完丽娘自己接一句 `ADULT_ECHO_TEXT`。
    台词和旁白都在 Director 常量 / `_lines_for()` 里（2026-12-24 改过词，和早先的童声录音已对不上，真人录音取消）。年份卡片没做，香烟提示没做（没有单独的烟层）。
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
    `DialogueBox.show_subtitle()` 一句（`FRAGMENT_TAKEN_TEXT`「把它收进了梦奁。」）→ 白幕淡出，写完成 /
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
  - `interior_01`：书案上的药碗 → 失焦 → 黑幕 → 定格 CG → 黑底解说；架子顺序解谜
    （`SequencePuzzle`）解开后露出一封信；`ColorZoneX` 按世界 X 分段去色。
    **屋里的美术是分层的**（2026-12-24，素材「妈妈房内（合并版.psd」，`tools/split_interior_01_room_psd.py` 导出，
    顶替原来合并的 `interior_01_middle.png` / `interior_01_front.png` / 满画布的架子和机关图；旧图还在、没人用了）：
    背景类在 `assets/art/backgrounds/interior_01/`，探索物在 `assets/art/sprites/interactables/interior_01/room/`，
    每张按不透明范围裁剪，PSD 坐标记在 `interior_01_layout.json`。场景里 `Background/Room`（z -1）和
    `Background/Front`（z 2）缩放 0.6，子节点的 `position` = PSD 像素坐标，节点顺序 = PSD 图层顺序；要给某件东西做效果
    就动它自己那个 Sprite2D。`Background/WallGround` 是整幅墙地，兼相机边界。PSD 的「黑暗覆盖」= `Front/Darkness`
    （纯竖向渐变，只存 8 px 宽再拉伸）。架子机关图四周留了 22 px 余量给外发光，别裁紧。
    靴子和箱子（`Front/BootsChest`）、书桌和药材（`Desk/WritingDesk`）、药碗和桌子在 PSD 里就是同一层，要分开得画师拆。
    屏风上的画有两张：没展开过显示 `PortraitScreen/PortraitRolled`，落了 `portrait_unrolled` 换成 `PortraitUnrolled`
    （`_apply_portrait_art()`）。
    最右侧的床有碰撞 `Terrain/BedBlock`（2026-12-24 用户要求，左缘 x 5337 对着左床柱，人停在 x≈5291）；它故意往右伸出屋外，
    旧存档站在床里时会被往左挤回屋里，别收窄。
    **点选细看**（2026-12-23，素材「物品探索.psd」，`tools/split_interior_01_inspect_psd.py` 导出）：
    `scripts/ui/inspect_inset_view.gd` 是共用画中画（CanvasLayer 45；`Hotspots` 与 `Details`
    子节点按**同名**配对，坐标 = 1472×648 的 PSD 画布；平时眼睛图标，鼠标移上去换成手；
    只做鼠标点击，E / Esc 离开；没有同名 Details 的热点只发 `hotspot_pressed`，由 Director 再开一张）。
    **书案 = 一个大调查点** `Props/medicine`（2026-12-24 用户定，范围盖住药碗到药包，眼睛在药碗上方；左边矮桌上原来的
    `Props/MedicineBowl` 已拿掉）→ `desk_inspect_view.tscn`（层 44，底图 `medicine_desk.png`）→ 里面点药碗开
    `bowl_inspect_view.tscn`（旁白关掉后可点碗里 / 碗底，细节图顶替大图、再点一下回正面），点打开的药包（`OpenPacket`）开
    `packets_inspect_view.tscn`（`medicine.png`，旁白关掉就收起），点没打开的药包（`SealedPackets`）开 `sealed_packet_view.tscn`，看完都回到案前；期间书案那张 `pause_inspecting()`。
    **撕药签**（2026-12-24，素材「药包探索.psd」，`tools/split_sealed_packet_psd.py` 导出）：`scripts/ui/sealed_packet_view.gd` 继承点选细看的画中画，
    旁白关掉后按住“安神花”签往里拖（`scripts/ui/peel_slip.gd` 管鼠标，`paper_peel.gdshader` 画卷起来的纸，绳子压在签上面）；没撕过头松手会贴回去，
    撕过头整张飘走露出“浮游花”，停 `reveal_seconds` 再由丽娘说 `SEALED_PACKETS_THOUGHT`。没撕就离开不算看过；撕过落 `interior_01.sealed_packets_seen`，
    之后再看直接是“浮游花”，只说丽娘那句。签背 `slip_top_back.png` 是脚本从正面推出来的，不是画师画的；背后压暗的书案就是还开着的案面画中画，没有另导。
    **案上一次只开放一处**（2026-12-24 用户定）：打开的药包 → 没打开的药包 → 药碗，看完一处才换下一处出眼睛图标，没看完就一直是它；
    Director 的 `_open_next_desk_hotspot()` 按现有 Flag 推出轮到哪处，再调 `limit_hotspots()`，没有另存进度。回忆放过之后三处全部开放，随便重看。
    **案上的线索全看过才接失焦和回忆**（2026-12-24 用户定，原来看过碗里就接）：碗里、碗底、打开的药包、撕开药签的药包，
    最后一样收起、回到案前时接上（`_is_desk_explored()` → `_play_desk_memory()`），回忆完也回到案前。碗里 / 碗底落 `interior_01.bowl_inside_seen` /
    `interior_01.bowl_bottom_seen`，两种药包都看过落 `interior_01.medicine_packets_seen`；还差一样，
    调查点就保持「还有东西」（`_apply_medicine_desk_unread()`）；木头该不该醒等离开书案再看。旁白在 Director 的
    `BOWL_TEXT` / `BOWL_DETAIL_TEXTS` / `OPEN_PACKET_TEXT` / `SEALED_PACKETS_TEXT`。
    窗边石头 `Props/stones` → `stones_inspect_view.tscn`（2026-12-24，顶替 `StoneOverlay`）：四块石头各说来处，纸条点开换近景，文字在 `STONE_TEXTS`。屏风画像
    `Props/ScreenPortrait`（x3500）→ `portrait_inspect_view.tscn`，第一次看（2026-12-24 用户定稿）：
    合上的画卷 + 两个选项「伸手揭开 / 先绕到画前仔细观察」（选后者多一句过渡；`ask("")` = 只出选项、不带问句；
    鼠标点画卷 = 伸手揭开，念过渡句时点也直接揭开：`Cover/Press` → `cover_pressed`）→
    `open_cover()`：旧绳淡掉、画从天杆往下慢慢垂开（`assets/shaders/scroll_unroll.gdshader` 挂在 Base 上，
    用时 `untie_seconds` / `unroll_seconds`）→ 三句旁白 → 簪子 / 衣服 / 落款三处特写留在画旁，点开哪处就出哪处的旁白
    （Director 的 `PORTRAIT_DETAIL_TEXTS`，键 = 热点节点名；说完才能点别处或离开）。展开过落
    `interior_01.portrait_unrolled`，之后再看直接是展开的画、不再问；锁 `screen_portrait`。**第一次看到题字**：
    三句旁白念完，画中画 `pause_inspecting()`，丽娘当场用对白认出是娘（`PORTRAIT_LINES`），落
    `interior_01.portrait_seen`，再接着看；**在那之前只开放题字这一处**（`limit_hotspots()`），
    看衣服时丽娘直接叫“阿娘”，认出之后才开放。三处都看过再说一段（`PORTRAIT_EXPLORED_LINES`，落 `interior_01.portrait_explored`，不挡后面的进度）；没看题字就离开不算数；三处没看全，调查点继续提示有东西没看。离开时手里有山鸟簪才推到阶段 1。
    **铜镜**（2026-12-22）：架子上镜台和插屏互换过位置（和 PSD 相反，用户定）：
    现在是 `ShelfPuzzle` 下的 `MirrorArt` / `TableScreenArt` / `ShelfArt` 三张，导出时用
    `tools/swap_interior_01_shelf_ornaments.py` 的 `take_apart()` 拆开摆好。
    `Props/MirrorGlint`（`scripts/components/mirror_glint.gd`，写法照 `peek_scare.gd`）：
    玩家第一次走进镜子左边 `trigger_band`（-300～-60 px，镜子在画面中心偏右）镜面扫过一道
    斜光 + 镜缘星芒（`assets/shaders/mirror_glint.gdshader`，叠加；画在跟随相机的独立
    CanvasLayer 里躲开 CanvasModulate 压暗），不锁玩家，播过写 `interior_01.mirror_glint_seen`。
    `Props/MirrorPoint`「查看铜镜」→ Director 锁输入（`mirror_memory`）→ `MirrorInsetView`
    （`scenes/ui/keyframe_inset_view.tscn`，CanvasLayer 45，关键帧画中画：第一帧停
    `hold_seconds` 1.6 秒 → 交叉淡化 `crossfade_seconds` 1.2 秒成第二帧；素材
    `interior_01/mirror_inset/`，由 `tools/split_interior_01_mirror_psd.py` 从「铜镜画中画.psd」导出）
    → 换完才出字幕 → 关字幕收起、还输入。第一次看完落 `interior_01.mirror_memory_seen`
    并存档；`ShelfPuzzle/ShelfTrigger`「查看架子」**只在这个 Flag 在、架子未解时开放**。
    架子解开后铜镜跟着整组挪走，`MirrorPoint` 关掉。
    **木头 → 娘的独白 → 坠墙真相 → 灵堂**（2026-12-23）：信 / 画像 / 药碗三样齐了（`require_portrait` / `require_medicine` 可关），
    `_try_wake_fragment()` 落 `interior_01.fragment_awake`、信物到阶段 4、`Player/KeepsakeGlow`
    （`scripts/components/keepsake_glow.gd`）发金光并隔 9 秒响一声 → 梦奁那一页出现「拿出来看」
    （`MemoryBoxUI.set_entry_action()` / `entry_action_pressed`：UI 只报 id，不知道会发生什么；
    放「按 Tab 打开梦奁」的提示之前调 `open_through_dialogue(对话框)`，字一出来按 Tab 就能直接开，c01 收木板那句也用它）→
    `LidGapView`（`scripts/ui/lid_gap_view.gd`，箱盖缺角被金光填上，没有台词，停 `lid_gap_hold` 秒自己接下去）→ `Cutscenes/MotherMonologue`
    （`scripts/narrative/mother_monologue.gd`：台词、街声时机、哪几句垫画都在它的 `LINES` 里；自己建一块
    NarrationOverlay 垫在 57 层，说到箱子来历那句配 `travel_box.png`
    （`tools/render_travel_box.gd` 用拼箱子的 3D 模型拍的），“攀上墙头”到“一墙之隔”那几句黑底换成假回忆第 1 帧那张画（`add_picture()` / `set_text_style()`，
    素材和位置直接借 `mother_wall_memory_cutscene.gd` 的常量），中间一屏没有字、只听街声（`wordless_seconds`），放完停在全黑，丽娘叫一声“阿娘……”，真相（58 层）直接从黑里亮起来，演完 Director 再 `close()`；
    `street_far` / `street_open` 是闷着 / 清楚两版等长街市声，换声音要两版一起换；整段的音乐是关卡的 `TruthBgm`，
    点「拿出来看」时 Director `fade_in()`，真相开演前用 `use_music()` 交过去，第一次花屏卡住、褪色时停，之后不再响）→ `Cutscenes/WallTruth`
    （`scripts/narrative/mother_wall_truth_cutscene.gd`，**继承** c03 的假回忆演出，只改写帧数 / 图层 /
    画面位置三个钩子；灵堂出现时放 `bell_sound`（单独一个播放器，余音和木鱼叠着）、飘白纸钱
    `scripts/components/paper_coins.gd`（2026-12-24 用户定：盖在香炉上面，所以在压暗层之外，由演出按压暗程度给它调暗）；灵堂现在没有台词，静停 `mourning_hold` 秒自己往下演，要加回来用 `wait_for_release` / `mourning_shown` / `release()`）→ 落
    `interior_01.wall_truth_seen` → 黑一会儿、亮回屋里 → 香炉。读档停在哪一步都能接上。
    素材 `assets/art/cg/wall_truth/` 由 `tools/split_wall_truth_psd.py` 从「妈妈跳墙真回忆.psd」导出，
    和假回忆相同的帧直接用 `wall_memory/`；同样别 preload。
    **和离书下的香炉 = 去皮影戏关的入口**（2026-12-22 用户定，**顶替了原来的屏风出口**：
    `Props/ScreenPassage`、「屏风那里好像有声音」的提示和锁响 `CueSound` 都已拿掉）。
    **看过坠墙真相**（`interior_01.wall_truth_seen`，2026-12-23 改；原为读完信），屋里一开始亮回来
    （`incense_appear_delay` 0.8 秒，头半秒几乎全黑）不管人站在哪，`Props/IncenseBurner`
    （`scripts/components/incense_burner_art.gd`；2026-12-24 起炉身用里屋 PSD 自己的黑白香炉
    `room/censer.png`，烟仍是 c01 的 censer_smoke 七帧，`strip_animation.gd` 播）在信龛下方地上闪两下现身，
    `Props/IncenseBurnerPoint`「调查香炉」打开（点和眼睛在炉身正中）；人在 `incense_notice_distance`
    （200 px，烛光照得到）以外，还操作后丽娘说一句闻到香来指路。黑白香炉不调色、点燃不换图，香头红火星由
    `tip_dot_radius` 画（Ember Tip 组）。灵堂那只（`mother_wall_truth_cutscene.gd` 的
    `censer_*`）也是同一张黑白图，烟的大小用 `censer_smoke_scale` 单独调。组件默认仍是 c01 的彩色香炉（现在没有地方在用）：炉身套
    `assets/shaders/prop_grade.gdshader`（去色 / 压对比 / 乘纸色，参数在 Grade 组），只有
    `ember_keep_rect` 里香头那粒红火星保留原色，另挂一盏会轻微跳动的小暖光 `EmberTip`
    （Ember Tip 组）；烟不调色。调查 → 锁输入（`incense_burner`）→ 第一次先出丽娘两句
    （「这香炉，何时出现在这里的？」「这一次……又是与娘有关的回忆吗？」）→ `DialogueBox.ask` 问
    「是否点燃香炉？」是/否（选项和问题同时出）；选是 → 换点燃图、炉口火光、烟升起，落
    `interior_01.incense_lit` → 再问「是否进入浮烟回忆？」；任何一步选否都直接还输入，
    下次调查跳过两句对白，已点燃就直接问进不进。进入 → `IncenseFade` 白幕 → 颜色沉成黑
    （`incense_to_black_duration`）→ `Interior01Level.go_to_next_level(shadow_play_scene)`
    去 `interior_02`（它进关先黑再亮，黑对黑接上），不还输入。香炉位置 (4877.2,433.3) 是占位（炉脚高度照 PSD，横向对着信龛），
    缩放 0.51 = PSD 大小的 85%（2026-12-24 用户定；屏风旁那只布景仍是 PSD 原大小）；
    PSD 里这只香炉原本画在屏风右边：那一只和它的烟（`PortraitScreen/Censer`、`CenserSmoke`，纯布景、不能调查）
    一直在，和离书下那只闪现的同一刻消失，像香炉自己挪了过去，屋里始终只有一只（2026-12-24 用户定；
    director 的 `screen_censer_paths`，读档照 `wall_truth_seen` 恢复）。
    `_set_area_enabled` 现在同时切 CollisionShape2D.disabled：只改 layer/monitorable 时，
    玩家已经站在区域里会配不上对（Godot 4.4 物理不会重新配对），调查点不出。
  - `interior_02`：十幕皮影舞台，**唯一自己写关卡脚本的关**
    （换幕是关卡机制不是剧情）。两层脚本：`interior_02.gd`（Interior02Level：
    十幕换幕、妈妈 / 爸爸皮影、字幕、终幕）+ 场景实际挂的
    `interior_02_collage.gd`（ShadowPlayCollageLevel，2026-11-14 从
    `tests/shadow_play_collage/` 移植）：每幕先在书本素材栏里把皮影拖上台、
    多块时点"开演"印才开演；第 2–4 幕可翻到幕后看妈妈的手，第 5 幕起不能往左、
    第一次往左走满一秒播爸爸的手三帧定格；妈妈换上灰衣后爸爸走在她右前方，爸爸永远朝右。第 1 幕有拖动 / 左右走的教学，亮起 2 秒后才出
    （`first_act_lesson.gd`，继承游廊的 `hallway_lesson_hint.gd` 画法）。细节见
    `tests/README.md` 的 `test_shadow_play_collage` 条目。数值全在
    `scripts/globals/shadow_play_config.gd`，每幕摆什么在 `ACT_PIECES`；
    美术（2026-12-23 换成重绘版）：`tools/split_shadow_play_psd.py` 把分层 PSD 按每层
    实际大小裁到 `assets/art/backgrounds/drama/acts/`，位置 / 前后层级写在那里的
    `manifest.json`，`_build_scenery()` 按清单把布景挂到 Middle（妈妈后）/ Front（前）。
    人物大小、脚的高度跟 PSD 一致（`player_scale` 1.0 = PSD 原大）；第 2 幕地面是按
    「妈妈动线」建的斜坡（`ground_line`）。旧的 `drama/py_*.png`、`drama/pieces/` 已不用
    （`drama/book_tray.png` 还在用）；书本 / 开演印 /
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
    “罢了，且往前头寻条出路罢。”（默认平静立绘）→ 读完交还操作（2026-12-20 用户定），
    同时 `Bgm`（原 c04 那首，2026-12-24 用户挪来）慢慢淡入，被抓重试不断；家丁死亡演出一开始（`chase_won`）用 `bgm_win_fade_seconds`（默认 4 秒，在 StoryDirector 上调）
    慢慢淡到停，之后到离关都不再响（2026-12-24 用户定）；c04 自己的 `Bgm` 关了自动播放。首次走到浮游花裂隙左沿前 42px 暂停，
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
    `TrapA/PlaqueVisual`（`hallway_plaque_visual.gd`，读相位画 plaque.png：升起、挂着抖动预告、砸下压地、落地扬尘，不碎不倒带（2026-12-17 用户定），挂起高度用画面常量 HANG_HEIGHT 240，GateVisual 隐藏；
    平时 z 1 画在人物前，家丁死后落地停住改成 z 0、退到人物后面，捡碎片时不挡丽娘（2026-12-24 用户定））；
    `Background/RewindAmbience`（`hallway_rewind_ambience.gd`，读 TrapA 周期时间：正放 1.25 秒、倒带 0.5 秒，
    花瓣 / 茶盏 / 水滴 / 烟；神之力下随匾额渐停、
    收招即恢复，家丁死后 `stop_loop()`）；`LineArtLayer`（dream_line_art_layer.gd）通过 hallway_ink_layout.gd 将线稿 PSD 的裁切映射到原节点材质，
    两套画面共用位置、层序、动画和视差。丽娘保留原彩色动画。梦境进出时 dream_wave 从丽娘向外展开、向内收回，
    UI 下方仅绘制波前。TrapA 和 Ghost 的 `DreamAffectedComponent.ramp_seconds
    = 0.6`（逐渐变慢）。**收尾（决策 28，2026-12-15，灰盒）**：家丁死后
    `Background/DreamExit`（`hallway_chase_dream_exit.gd`，运行时生成）在匾额
    匾身中间那一块（`get_glow_piece_ground_point()`）处让它发光、生成触发区，捡起时那块从匾上缺掉；玩家走回去走到即捡起 → 锁输入 →
    金光扫过空墙后淡去 → 画中画 `LastFragmentView`（2026-12-24 用户要求；`scenes/ui/last_fragment_view.tscn`，
    `scripts/ui/last_fragment_view.gd` 继承箱子碎片画中画：「画中画 3」箱盖旁悬着金色的那一角，断口对着缺口、不拼回去，
    碎片是代码拼的占位）+ 字幕 `FRAGMENT_TEXT` → 按 E / 点击确认才写
    `hallway_chase.dream_fragment_taken`、梦奁【箱子碎片】到阶段 3 →
    字幕 `FRAGMENT_TAKEN_TEXT` → 慢黑 → 写下交接 Flag `courtyard_04.wake_after_hallway_chase` → 黑着屏直接
    `go_to_next_level()` 去 courtyard_04 的开头（离关存档在写 Flag 之后，读档
    也会醒来）。**醒来演出在 courtyard_04 的 StoryDirector**：进关第一帧
    `set_opaque` 黑屏 → 亮起 → 左右张望走几步（`WAKE_LOOK_STEPS`，走
    `scripts/narrative/look_around_sequence.gd`）→ 丽娘说“方才，是云游的影子吗？” →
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
  （游廊追逐关：人头桩 ×3 / 倒梁 / 莲花桩 ×3，原点在水面）；`set_player()` 下发玩家后，
  从空中踩上桩子会连桩带人沉 `post_sink_depth`（14px）再弹簧式浮回；家丁进河面恒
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
  **答案是 Inspector 里的数组顺序，不要写进代码**；正式架子谜题累计点错
  `skip_after_mistakes`（3）次后，右下角才淡入“跳过谜题”（2026-12-24 用户定；原来一开始就在），复用 `_complete()` 写原 Flag、恢复玩家并发 `solved`）。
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
  hallway_chase 把“家丁”列进去，courtyard_01 的普通家丁照旧（2026-12-18 用户定）；courtyard_03 也列了——
  c03 里“家丁”只说回程墙下那一句「小姐，找到您了……」，用户 2026-12-22 要它用这套诡异框。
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
  终击时墙影换成画师的四张关键帧（妈妈影子.psd 图层 1–4，2026-12-21 用户提供，替换旧的五件分件剪影）：
  `tools/build_mother_shadow_grab.py <psd>` 把关键帧按裙摆对齐到墙影帧坐标，蜡烛手按 ICP 拟合的刚体变换
  带着袖子走、脸不动，其余部分做距离场混合，每段补 9 张，连 4→1 一起烘成 `shadow/grab_sheet.png`（8 列 40 格）。
  四张是一圈挣扎（两只手反复挣，2026-12-21 用户要求循环播放）：硬切进演出时换上第 1 张；家丁扣住腰后，
  关卡按真实时间调 `pose_struggle(t, 掌心)`，1→2→3→4→1 循环推进格号，一直挣到散完；每圈时长见
  `STRUGGLE_CYCLES`（前两圈没反应过来、慢，之后越挣越急，四圈合计正好挣到散完，2026-12-21 用户要求），
  小数部分在着色器里与下一格混合（`frame_next` / `frame_mix`）；时间轴只写在 `hallway_mother_shadow.gd`。
  家丁的手停在 PSD“boss手”参考层的掌心（`GRIP_POINT`，脚本会打印），不再拖拽影子。
  散墨与家丁同一进度，墨丝顺纤维吸向掌心，掌下最后散。改 PSD 后重跑脚本，打印的 GRIP_POINT 抄回脚本常量。
  `shadow/rig_*.png` 与 `build_hallway_shadow_art.py` 里的切件代码已无人使用。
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
  `collage_piece.gd` / `collage_slot.gd`（零件 / 落点；自由零件给了 `home_spot` + `home_spot_radius`
  时，靠近原位松手会对齐过去，原位可以在 `free_area` 外）、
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
  **持烛一套**在 `resources/sprite_frames/liniang_candle.tres`（c03 借火后、interior_01 整关），只有
  `idle` / `walk`，帧数和 fps 同上，朝左靠 `flip_h`：`walk` = `liniang_Candle_centered.png`；
  `idle` = `liniang_Candle_idle.png`，是步行第 6 帧接上 `liniang_idle.png` 第 2、3 帧的眼睛
  （平移 -2, +5），四帧只有眼睛在动。重画待机时烛芯若移位，同步改 `lantern_candle.gd` 的 `IDLE_WICK`。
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
- **庭院地面线**（2026-12-22）：c01–c04 室外平地的地面碰撞顶面统一在 **y=600**
  （对齐画上踏脚石路的中线；墙根约 y≈545，原来的 560 贴着墙根，人物显得偏高）。
  桥面 / 土包等起伏碰撞跟着整体下移；道具交互区只移了 `CollisionShape2D`，
  贴图和 EyeAnchor 不动（它们对齐背景）。c02/c04 左侧游廊斜坡段没动。
  新放的出生点、NPC 站位、测试里的落点一律按 600 算。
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
    courtyard_01 墙根打完墙后换成「墙外有护卫开始巡逻了」，**没有**抬版本（重新亮起会把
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
