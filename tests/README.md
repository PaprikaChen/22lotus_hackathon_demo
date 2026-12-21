# Tests

Graybox test rooms for the base systems. Run each scene directly from the
editor; automated checks print `[TEST:*] PASS/FAIL` lines to the output.

- `test_player_movement.tscn` — movement, states, input lock.
- `test_dream_gap.tscn` — DreamGap slow-time, reveal, cooldown, reset.
- `test_interaction.tscn` — Interactable / InteractionDetector, plus
  inspection state (UNSEEN → SEEN → UPDATED, revisit prompt/text, save
  round trip; probes are TextInteractables built at runtime) and the eye
  prompt dimming/stopping its pulse on SEEN targets (runtime InteractionPrompt).
- `test_save_load.tscn` — save versioning, legacy/corrupt saves, flag round trip.
- `test_main_menu_settings.tscn` — 玩家设置（GameSettings：音量落 Master 总线、
  持久化、坏文件回退、英文未开放被拒）+ 主菜单「设置」布条打开设置界面、
  Esc / 返回 / 点外面关闭、焦点回到布条（自动备份并还原 `user://settings.json`）。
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

- `test_courtyard_01_wall.tscn` — courtyard_01 野猫 + 西墙第一次翻墙：翻墙前陷阱
  不生效、门只给念头；野猫只演一次；墙根 → 山鸟刻记 → 踩大木板 → 裂开 → 家丁超时失败 →
  被抓演出 → 送回开头、木板复原 → 走回去重来（带猫叫提示）→ 学猫叫过关 → 墙下留着木板
  （没捡之前陷阱不生效、门只给念头）→ 站到木板旁鼠标点它弹画中画 → 再按一下 → 箱子碎片阶段 0、
  梦奁用法提示、陷阱生效、门能弹锁；读档恢复终态（含“没捡就存档”）；本关 BGM 已关。
  家丁限时在测试里调短。

- `test_courtyard_02_statue.tscn` — courtyard_02 石像暗格 → 药圃笔记：旧的花旁纸片已换掉；
  站在石像前交互目标是石像；按 E 画中画（锁输入）→ 暗格没开点纸卷无效 → 离开键收起、还输入、
  不写 Flag → 眉心外圈亮着提示光圈 → 点眉心 → 光圈收掉、下巴起滑时石头声在放、滑下去停住
  （不消失）、暗格露出 → 点纸卷 → 收起、还输入 → 对白放笔记原文、
  铺纸张图（第一页在上、第二页压暗垫在后面）、写 `courtyard_02.herb_note_found` → 第二句不响、
  第三句翻到第二页时响翻页声并换第一页垫后面 → 读完纸张图收起；石像看笔记时还闭眼、对白关掉
  才睁眼；再看直接是开的；读档恢复开 / 合（睁眼 / 闭眼）两种。截图工具 `shot_c02_statue.tscn`
  （开窗跑，`-- --out=目录`，七张，最后一张是读完回到场景的睁眼石像；加 `--glow`
  再连拍 12 张眉心光圈的呼吸明暗）。

- `test_courtyard_03_wall.tscn` — 箱子碎片后两块 + c03 回程墙下第二次翻墙：c02 没捡碎片
  出口不放行；按 E 画中画 → 再按一下收下（阶段 1，读档不再出现）；香炉记忆第三块（对白 → 盖子画中画 → 收下，阶段 2，幂等）；c03 右闸门先关 → 拼箱界面
  （CollageBoard 测试接口拖拽）→ 站上去进记忆 → 咳嗽 → 神之力自动觉醒（慢时间、能动、
  灯笼按慢时间移动）→ 躲进暗处 → 箱子塌、右闸门开；没躲住 → 被抓 → 送回出生点，
  箱子保持拼好、记忆不重放。记忆时长调短，慢时间用 `stop_slow_time()` 提前结束。

- `test_incense_memory_v2.tscn` — 香炉回忆 v2（c03 现在进的就是这一关）：高饱和地图按 0.5 倍铺满游戏区、
  固定机位；丽娘（玩家 Sprite 和背影）套了本关的入景调色（抬黑、提亮），玩家场景本身
  没改，倒影做同样的抬黑 / 提亮；丽娘落在站位图脚线、左右墙挡住；三扇花窗各自成为交互目标 → 点窗后
  立刻换背影（第一扇不给图验证留空兜底，后两扇塞测试色块）、倒影跟着换、提示藏起 →
  镜头拉近该窗且不出地图 → 先拉近再泛白、全白时才换上回忆 → 窥视回忆打开并锁玩家；前景洞比后面场景晃得多（视差）；每根骨骼都在动且不超过
  各自幅度（木马回忆里木马挂在骨骼上前后轻摇）；按 E 上升沿离开 → 收起、镜头 / 背影 / 提示 / 幕布颜色复位、解锁、可再看。
  叙事顺序：开场只有香炉窗可交互且窗画发亮，木马 / 岁安绦窗没有交互区、窗画压暗；每看完
  一扇 `_story_step` 加一、下一扇才开。引路：进关时鱼群就围到香炉窗下（和木板同一深度）、
  都游到圈上；每看完一扇，鱼群一路（不回头）游到下一扇窗下绕圈，木板还不出现；测自由游动 /
  受惊 / 水纹前先 `release()`，测窗前 `refresh_fish_guide()` 围回去。第一次看：离开键先禁用、提示不出；第一句字幕 =
  带引号的第一页、幼年丽娘的录音对上；木马那段的画外旁白不带引号、后面一句对白照样带；按 E 跳到下一句而不是离开；木马第二句摇幅变大、岁安绦
  第二句绦子起风；`skip_all` 后字幕清掉、离开提示才淡入。退出后白幕上放旁白（白幕不透明
  时旁白先出来、逐页翻完，页数 = `\n\n` 分页数），第一扇后接丽娘一句回声、后两扇没有。
  看过的再看：不放台词、不放旁白、步数不变。地上的云用补齐贴图、在漂移幅度内
  动，每朵一份材质、各自的翻涌种子，边缘长消 / 浓淡起落 / 扭动都开着；中景云用补全的
  整朵贴图、开场在原图位置、一直往左走（只上下轻浮），循环两端在画面外，挪到左端后
  从右边画面外接着进来再继续往左；小鱼一直游且不出水面范围，丽娘站着不惊鱼、走近时附近的鱼朝远离她的方向游，
  只有贴近水面（水下 `startle_depth` 以内）的鱼受惊，从深水鱼正上方走过也不惊；
  受惊的鱼按概率当场荡开水纹（概率 0 不出、0.5 约一半）、平时鱼也点小水纹，两种同时
  最多 3 圈（满了时受惊的顶掉最早的小圈）、播完回池；丽娘走路时每一步脚下点一圈细淡的
  小水纹，身后同时有一小串（3 圈以上、不超过 `step_max`）、一圈隔一步、停下自己散、
  站着不出，另算不占鱼的名额；
  倒影同步动画 / 帧 / 朝向、画在水面和鱼之上；贴脚：沿丽娘下沿镜像，抽查裙边各列
  都和倒影起点对上（差不过 1.6 px），整体不漂；人离水面远时退回按 y=483 镜像。
  箱子碎片：同一扇看两遍只算一扇（鱼群还在下一扇窗下）；三扇看完鱼群从最后那扇（岁安绦）窗下
  出发、先在那里聚齐绕一会儿，再一路游回最左边（木马）花窗正下方绕圈（领路，聚点单调靠近木板）；
  丽娘站着不惊、走进 `approach_radius` 才惊，整群朝远离她的方向冲、
  圆心荡开大水纹；木板越浮越实越高、浮稳才能调查（站在旁边等它浮稳，提示直接出现）、
  浮稳时下黑边一句“浮上来”的心声、
  和花窗重叠时先提示木板；点木板旁边的水面、或走远了点中木板都不弹；站在旁边鼠标点木板 →
  盖子画中画（打开那一下不顺手收下）→ 收下（Flag、梦奁推进一阶；还站在花窗范围里
  但提示藏着，离场全程不冒眼睛）→
  下黑边换成“她把它收进了梦奁。”（前一句还挂着也要换掉）→ 自动淡入纯白、写完成 / 回程 Flag、交给关卡回主庭院；已拿过时三扇看完
  直接离场、鱼群不去木板那里、梦奁不重复推进。退出时 `level_bgm.gd`
  的淡出播放器会报一条 ObjectDB 泄漏警告，是该组件的离场交接，不影响结果。
  shader 编译错误 headless 看不到，改 shader 后要开窗跑一次截图助手看 stderr。
  肉眼检查用 `helpers/capture_incense_memory_v2.tscn`（开窗跑，截地图、隔几秒再截
  一张看云漂、丽娘走过鱼群一张，再按顺序截三段回忆：窗前（看亮 / 暗）一张，点窗后的
  拉近 / 泛白各一张，回忆里第一句、第二句字幕各一张，离开提示一张，白幕旁白一张，
  第一扇后的回声一张，回来后窗的状态一张；`--peeps=0` 只截地图；`--only=ripples` 只在水面放几圈水纹截图，调笔触用；
  `--only=steps` 截丽娘站着 / 走路时的脚下水纹；`--only=reflection` 截站着（含一张
  关掉前景雾的，看接缝）/ 走路时的倒影；`--only=clouds` 隔 `--drift` 秒截三张看云的
  变化，再把中景云挪到右边刚进画处截两张，看补全的云头往左飘进来；`--only=grade`
  截丽娘原画 / 本关调色各一张，加 `--variants=<json>` 一次比多组调色参数；
  `--only=fragment` 跳过三扇窗，把鱼群放到岁安绦窗下再开始，截鱼在窗下绕圈 / 领路途中 / 鱼绕圈 / 惊散 / 木板浮到一半 / 浮稳带提示 /
  画中画 / 下黑边那句 / 淡出纯白）。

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

- `collage_whitebox/collage_whitebox.tscn` — 皮影拼贴白盒（调参台，不是关卡，
  色块代替美术），给 interior_02 十幕改造打样：每幕素材栏从下方升起 → 鼠标拖
  零件到合法落点（每块 2–3 个，靠近即吸附，远处松手回栏）→ 全部摆好收栏才开演
  → 走到右端换幕。压缩成 7 幕曲线：全由你摆 / 一半预放 / 爸爸预放锁定 /
  灰衣拖到人物身上换装 + 怀孕（从此 `RatchetWall` 挡住往左，第一次按左出
  「戏文里，没有回头这一折。」）/ 两幕各一扇窗让戏幕加深 / 终幕素材栏为空直接开演。
  零件在玩家走过时"活"一下——落点不同演出时机不同。手动：鼠标拖、A/D 走、
  N 下一幕、R 重演。组件：`scripts/components/collage_board.gd` /
  `collage_piece.gd` / `collage_slot.gd` / `ratchet_wall.gd`。
- `test_collage.tscn` — 上面白盒的 headless 回归（`[TEST:collage]`）；开窗运行 =
  直接玩白盒。

- `test_shadow_play_collage.tscn` — **interior_02 十幕皮影戏（拼贴版）的 headless 回归**
  （`[TEST:shadow_collage]`），直接测正式关卡 `scenes/levels/interior_02.tscn`；
  开窗运行 = 直接玩 interior_02。关卡脚本 `scenes/levels/interior_02_collage.gd`
  （`ShadowPlayCollageLevel extends Interior02Level`），只在每幕 `_apply_stage()` 后
  叠摆放阶段。2026-11-14 从 `tests/shadow_play_collage/` 原型移植进正式关卡；
  那里只剩一个挂同一脚本的旧场景壳。被测行为：
  - **每幕摆什么**：第 1 幕鱼（自由，妈妈走近会跳）+ 船（吸附到脚下后照常载人）；
    第 2–3 幕布景与爸爸全部自由摆；第 4 幕只摆月洞门；第 5 幕只摆灰衣（红衣
    mom1 → mom2，此后不能往左）；第 6–9 幕只摆本幕整张 front 层（窗）；第 10 幕直接开演。
    零件图由 `tools/extract_shadow_play_pieces.py` 从原图粗切到
    `assets/art/backgrounds/drama/pieces/`（原图不动；改切法后重跑脚本再 `--import`）。
  - **素材栏 = 一本摊开的线装书**（`scripts/ui/shadow_play/book_tray.gd`，代码画）：皮影分在左右两页
    （右页先），用纸相角夹住；拖出书后这一格（皮影 + 相角）整个不显示，拖回来再出现。
    两侧有书页厚度，书口露出夹在别页里的皮影角。
  - **开演**：只有一块皮影的幕摆上就开演。多于一块的幕全部摆上台后不自动开演：
    书淡出且不再回来，只留朱红“开演”印（`start_seal.gd`，用
    `CollageBoard.require_confirm` + `close_tray()`）；点之前自由摆的皮影还能在台上挪
    （拖到下方会回原处），吸附到固定落点的不能再动。字幕等开演时才淡入。
  - **幕后**（占位手形，代码画的，`paper_corner.gd` / `backstage_view.gd`）：第 2–4 幕
    开演后右上角纸折一角，点了翻到背面——妈妈第一人称看自己四指握竿的双手轻摇，
    左上折角翻回。第 5 幕起第一次按左 → 慢黑幕进幕后 → 三帧硬切定格，爸爸更大的
    两只手从左右两侧压进来盖住她的拳头（四周逐帧压暗）、妈妈的手停住 → 幕后幕布上
    浮出爸爸的话“戏文里，没有回头这一折。”→ 点折角翻回台前；此后台前再没有折角，
    不能再回幕后。去幕后时背景音乐渐弱暂停，回台前从停处渐强续播。
  - **爸爸**：第 5 幕起妈妈按左转身时爸爸不跟着转；定格之后有爸爸的幕里，爸爸换到
    妈妈右前方（从妈妈带着他变成他带着妈妈）。
  - **其他**：妈妈皮影身下有三根操纵杆（终幕没有）；第 5 幕妈妈和爸爸从中间偏左
    （x=560）开始，字幕在右下空白处（都写在 `ShadowPlayConfig`）。

- `boss_rig/boss_rig_room.tscn` — 家丁 boss 骨骼试看房：boss 从右往左爬、爬出左边
  回到右边。手动：Shift 神之力（看变慢），E 开关自动睁闭眼，空格暂停。
- `test_jiading_boss.tscn` — boss 骨骼冒烟：18 层（含合成的半睁眼）都绑上骨骼、权重和为 1、10 条
  手臂同一帧方向不同、根部连着躯干、一涌一停往左爬、神之力下变慢、顶上胳膊肘部
  大幅上下弯、几条手臂偶尔往左够、两组眼睛随机
  时长各自睁闭（四种组合都有、中间过半睁眼）。

Never test these base systems inside real story levels.
