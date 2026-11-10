# Tests

Graybox test rooms for the base systems. Run each scene directly from the
editor; automated checks print `[TEST:*] PASS/FAIL` lines to the output.

- `test_player_movement.tscn` — movement, states, input lock.
- `test_dream_gap.tscn` — DreamGap slow-time, reveal, cooldown, reset.
- `test_interaction.tscn` — Interactable / InteractionDetector.
- `test_save_load.tscn` — save versioning, legacy/corrupt saves, flag round trip.
- `test_memory_box.tscn` — 梦奁 memory keepsakes: unlock/advance stages,
  NEW/UPDATED badges, Tab/Esc box UI, save round trip (uses slot 3 with
  automatic backup).
- `test_old_courtyard.tscn` — drives the real 旧院 chapter level
  (`scenes/levels/old_courtyard.tscn`): area switching, camera limits,
  placeholder interactions, and the full StoryDirector narrative chain
  （药圃 + 侧窗 → 母亲幻觉 Cutscene → 丫鬟入场 → 对话 → 侧窗解锁成主屋入口）。
  含两组关键回归：**读档恢复不重播**（重新实例化关卡，验证 Cutscene 不重演、
  丫鬟在场/离场状态正确），以及**新游戏落点**（`use_level_spawn` 让新档用
  关卡自己的 SpawnPoint，真实存档仍用存档坐标）。
- `test_integration.tscn` — all systems together in one level slice
  (save point → moving platform over a pit → enemy → key → locked door →
  goal). Manual playthrough plus a headless smoke test of the wiring.
  `helpers/test_key_pickup.gd`, `test_door.gd`, `test_memory_door.gd` and
  `test_save_point.gd` double as reference implementations for real
  interactables. `test_memory_door.gd` gates on 梦奁 keepsake ownership
  (`MemoryManager.has_memory`) instead of a story flag.

- `whitebox_25d/whitebox_25d.tscn` — 2.5D 白盒验证房（`MovementMode.DEPTH_2_5D`）：
  纵深移动、可行走区边界、Y Sort、固定前/后景、现有信物与存档在 2.5D 下照常
  工作。纯几何素材，不是正式关卡内容。手动：A/D 左右，W/S 前后，E 交互，
  F1 调试叠层，F2 Y Sort 原点标记。

- `test_courtyard_01.tscn` — 第一个正式关卡与新流程的回归：禁跳跃下发、
  A/D 行走与朝向翻转、**相机贴边**（中段人物居中；到左右边缘画面停住、人物
  继续走）、边界墙、E 调查走共用对话框、梦奁信物照常拾取、出口的信物门槛、
  前情提要逐段推进、画廊解锁 + NEW 角标 + 全局落盘。
  注意：相机断言按**视口宽度**推算贴边位置，不能写死像素——headless 是
  64×64 假窗口，写死值根本进不了钳制区。

- `bg_pacing/bg_pacing_lab.tscn` — 手感调参台（不是关卡）：一整张长幅背景
  草图 `assets/art/backgrounds/testbg.jpg` + 一条地面碰撞体 + 现有玩家方块。
  运行时可调背景缩放、人物体型、移动速度、相机 zoom、地面线高度，HUD 实时
  给出"走完全程几秒 / 一屏几秒 / 人物占屏高比例 / 一跳能跨多远"，用来判断
  人物速度与场景建筑密度的关系。headless 运行会打印一次 `[LAB:bg_pacing]`
  参数快照后自动退出（注意 headless 是 64×64 假窗口，镜头相关数字不可信），
  同时跑一遍 `[TEST:bg_pacing]` 信物门槛断言。房间里另有 3 个可拾取的信物
  方块（甲/乙/丙）和一扇 `helpers/test_memory_door.gd` 的方块门——门槛是
  “持有信物 乙”，丙在门后，用来验证门真的挡路。

- `chase_whitebox/chase_whitebox.tscn` — 走廊追逐战白盒验证房（调参台，
  不是关卡）：教学段向右用神之力过两个陷阱（A `PeriodicHazard` 周期石闸，
  神之力原地冻结——要在安全窗内钉住才过得去；B `IllusionHazard` 幻象贴片，
  显形后可过），右端窗户触发
  家丁鬼魂（`ChaseGhost`，速度为玩家的比例倍率、吃减速）追逐，往左回跑把
  它引进两个陷阱反杀（HP=2，同一陷阱只计一次）。被抓/教学段踩陷阱 → 黑幕
  重置回最左端，鬼魂/陷阱/神之力全复位。编排全在房间脚本（正式关里归
  StoryDirector）。布局用"旅行秒"导出，自动随 `move_speed` 换算像素。
  手动：A/D 走，按住 Shift 神之力（能量满才能开、松开即收）；调参键见
  HUD（鬼魂速度比/闸门周期/安全窗/硬直/能量回充、传送、F1 杀伤区着色）。
  演出层：闸门落下前预告拍、幻象盖违和感呼吸、鬼魂渐显/抽搐/消散、
  追逐时相机后视偏移 + 近身暗角心跳、命中震屏（`ScreenShake`）；
  反杀成功左端锁门打开，走到门口报"段落完成 + 追逐用时/被抓次数"。
  钉住闸门时鬼魂也会安全通过（有提示消息）——及时松手是技巧点。
  headless 跑 `[TEST:chase]` 全量断言后自动退出。注意：测试里玩家采样点
  必须落在陷阱杀伤区之外；玩家与鬼魂瞬移就位要分两帧（见 `_stage()`）。

- `test_hallway_chase.tscn` — 游廊追逐正式关
  （`scenes/levels/hallway_chase.tscn`）的接线冒烟测试：布局次序、地形
  起伏（河最低、花窗在高台、A 在平地、最陡坡 < 40°、家丁贴地飘）、相机
  边界、窗户触发、击杀去重（河里硬直更长）、黑幕全复位，
  断桥渡河（平时只有水、墙上唯一的刻痕在歇脚石上方且只在神之力下显出、
  没开神之力被岸边挡住、呆站够久提示、开神之力踩画石到歇脚石、
  收力后歇脚石留下且能站稳、回满后过到对岸、画石上收力 = 落水回 B 前；
  玩家靠 `set_scripted_direction()` 真走过去，不是瞬移），
  神之力教学（A 前讲解只讲一次、按键提示穿过 A 后消失、B 上失败回 B 前、
  失败两次才提示），以及重来规则（追逐中失败窗前重开，教学段没过 A 回
  最左端，家丁死后闸门消失、河平静下来，都不再伤人，重来时恢复），以及家丁死后
  吓晕、黑着屏直接切去 courtyard_04 并写下醒来交接 Flag，以及带着家丁已死的
  Flag 重进关卡直接转走、不重演。醒来演出本身在 `test_courtyard_04_wake`。
  机制全量断言在 chase_whitebox，这里不重复。开窗运行 = 直接加载关卡
  当观察房。

- `test_courtyard_04_wake.tscn` — courtyard_04 开场醒来（从游廊追逐吓晕
  过来）：带着交接 Flag 进关第一帧就黑、醒在关卡开头、锁输入期间左右张望
  （≥ 3 次转身、只挪几步）、丽娘说出念头、演完还锁并清掉 Flag；不带 Flag
  的正常进关什么都不演。courtyard_04 的花枝骨骼会打印 `det == 0` 报错，
  与本测试无关。

Never test these base systems inside real story levels.
