extends StoryDirector
## courtyard_01（前院）的剧情编排。**打开这个文件应该能一眼读出这一关的故事
## 按什么顺序发生。**
##
## 新游戏第一次落地：前情提要的黑幕淡完，丽娘先说接下来要找出路（`_play_landing()`）。
## 本关必经顺序（DEMO_STORY_FLOW.md 第一节 c01 表）：
##   1. 野猫（x≈2150，强制一次）—— 给后面的「学猫叫」埋伏笔
##   2. 西墙（A 段，x6750–7400）：调查墙根 → 梦奁【山鸟刻记】
##   3. 踩上墙下那块很大的箱板 → 踮脚还差一点 → 木板裂开、摔下来
##   4. 家丁限时二选一（只有学猫叫能过；选错 → 被家丁抓住的演出 → 送回关卡
##      开头，走回去再踩一次；重来先给一声猫叫提示）
##   5. 家丁走远：写 FLAG_WALL_ATTEMPT_FINISHED，操作交还；墙下留着裂开的木板里
##      最大的那块（`FragmentPickup`）。按 E → 画中画 → 再按一下收进梦奁【箱子碎片】
##      → 一次梦奁用法提示 + 收尾念头
##   6. 木板收下之后尾部回头陷阱才生效，旋锁门才翻得出锁界面（没收下之前门只给一句
##      念头，免得玩家空手走到东边、被陷阱关住再也回不来拿）
## 其余碎片在 c02 和 c03 的香炉回忆里；收齐后在 c03 回程的同一面墙下拼箱子。
## 其余：进关自动存档、调查过的物件记 Flag、拔草放开西侧镜头。
## 香炉（可选，2026-12-23 用户定）：看香炉 → 发现香灰里有东西、同时给选项 → 选“翻出来看看”
## 才出纸条，看完丽娘接一段（只在第一次）；选“算了”下次再问。翻出来过之后再调查直接看纸条。
## 所有台词都是占位，终稿归用户。
##
## 写新剧情节点时照这个模板：
##   `_on_<事件>()`   现场触发，一次性，幂等闸门 → 写 Flag/Memory/CG → 触发表现
##   `_apply_<节点>()` 幂等摆终态，无表现，现场链路和恢复链路都调它
##   `_restore_story_state()` 把所有 `_apply_*` 跑一遍
## 详见 NARRATIVE_LAYER_DESIGN.md §4。

# 本关剧情节点。持久层，命名 <level_id>.<过去式>。
const FLAG_GATE_EXAMINED := &"courtyard_01.gate_examined"
const FLAG_WELL_EXAMINED := &"courtyard_01.well_examined"
## 西侧杂草已拔除 —— 拔完相机左边界才放开、才走得过去。
const FLAG_WEEDS_CLEARED := &"courtyard_01.weeds_cleared"
## 首次走到西侧窗边时触发过的偷听事件；选不偷听也不再重复询问。
const FLAG_WINDOW_ENCOUNTERED := &"courtyard_01.window_encountered"
## 里院的门已经开锁。**Flag 名和小关卡的全部数值都归 `InnerGateLockConfig`**，
## 这里只引用，不另抄一份字符串。
const FLAG_INNER_GATE_UNLOCKED := InnerGateLockConfig.FLAG_DOOR_UNLOCKED
## 锁刚解开时留给 c02：开头让丽娘说那三句，说完由 c02 清掉。
## 与 courtyard_02_story_director.gd 的 FLAG_ARRIVAL_PENDING 必须一致。
const FLAG_C02_ARRIVAL_PENDING := &"courtyard_02.arrival_pending"

## 新游戏落地那几句已经说过。
const FLAG_LANDED := &"courtyard_01.landed"
## 第一次经过 x≈2150 的野猫一幕已经演过。
const FLAG_CAT_ENCOUNTERED := &"courtyard_01.cat_encountered"
## 调查过西墙墙根（看见山鸟刻记）。之后墙下的大木板才能踩。
const FLAG_WALL_EXAMINED := &"courtyard_01.wall_examined"
## 西墙这一段（踩大木板 → 裂开 → 家丁）整段过关。回头陷阱和旋锁门都等它。
const FLAG_WALL_ATTEMPT_FINISHED := &"courtyard_01.wall_attempt_finished"
## 香炉灰里的纸条拿出来看过了（落款“云游”；c02 丽娘那句“又是云游”查的就是它）。
const FLAG_INCENSE_NOTE_READ := &"courtyard_01.incense_note_read"
## 会话级（不存档）：被家丁抓过一次，之后重来先给一声猫叫提示。
const FLAG_GUARD_CAUGHT_ONCE := &"courtyard_01.guard_caught_once"
const MEMORY_BIRD_MARK := &"mountain_bird_mark"
## 箱子碎片：这里拿到第一块（阶段 0），c02、香炉回忆各推进一阶，c03 回程拼箱。
const MEMORY_TRUNK_FRAGMENT := &"travel_trunk_fragment"

const SPEAKER_LINIANG := "丽娘"
const LANDING_LOCK := &"courtyard_01_landing"
const CAT_LOCK := &"courtyard_01_cat"
const WALL_LOCK := &"courtyard_01_wall_attempt"
const GuardEncounter := preload("res://scenes/levels/courtyard_01_guard_encounter.gd")

## 前情提要之后落地说的话，分三页（用户 2026-12-24 定稿）。
const LANDING_THOUGHT := "……总算是躲进来了。\n春香拖不了他们太久，\n得赶紧四处找找，看看有没有能出去的路。"

# --- 占位台词（终稿归用户）---
## 第一次把香炉灰里的纸条翻出来、看完之后。
const INCENSE_NOTE_THOUGHT := "这字条好似在说这香炉的用法。\n“引魂入梦”？当真是神奇，真想亲眼见识见识。\n先收起来罢，万一之后用得上呢。"
const CAT_LINES := "一道黑影从脚边窜过，很快躲入草丛不见踪迹。"
const CAT_THOUGHT := "这荒院如今的主人倒变成了狸奴儿，也不知曾经住着谁。"
const WALL_FIRST_TEXT := "墙外隐约传来西街上的叫卖声。\n墙根处有一块大木板，此时已经被杂草覆盖，若非仔细观察还未能发现。\n木板旁的砖上，刻着一只小小的飞鸟，看起来像是山雀。"
const WALL_FIRST_THOUGHT := "墙不算太高……墙根那块大木板，也许能垫一垫脚。"
const WALL_AGAIN_THOUGHT := "那块大木板……也许能垫一垫脚。"
const WALL_AFTER_THOUGHT := "墙外有护卫开始巡逻了，接下来得小心点了。"
const STAND_THOUGHT := "（努力踮起脚）……就差一点。"
const CRACK_TEXT := "脚下的木板“咔”地一声裂开了——\n连人带板狠狠地摔了下来。"
const CLOSING_TEXT := "脚步声走远了。"
## 木板还没收下就去试旋锁门时的念头（占位）。
const FRAGMENT_REMINDER := "墙下那块裂开的木板……还是带上吧。"
const MEMORY_BOX_HINT := "（按 Tab 打开梦奁，可以随时翻看收起来的东西。）"
const CLOSING_THOUGHT := "这块木板……像是从一个箱子上拆下来的。\n不知这院中是否还有其他部分，要是能找齐其余几块，是不是能重新拼成一只箱子……"
const LOCKED_GATE_THOUGHT := "这扇门被锁住了。先在院子里找找别的路吧。"
## 旋锁第一次转错的念头（占位）。
const LOCK_CLUE_THOUGHT := "瓶形、海棠花形、圆形……\n刚才在月洞门口好像见过类似的物品。"
## 第二次转错的念头（占位）：提醒退出锁界面，去看门口亮起来的东西。
const LOCK_LOOK_AGAIN_THOUGHT := "光对着锁也想不出来……\n再去门口看看，说不定能有什么头绪。"

## 站在大木板上时脚底的高度（地面 y=560，木板厚 34）。
const FRAGMENT_TOP_Y := 525.0
## 站上去之后停一下再出念头。
const STAND_BEAT_SECONDS := 0.5
## 被抓后在全黑里停多久再亮起（关卡开头）。
const SENT_BACK_BLACK_SECONDS := 0.6

## 落地后等多久开口：前情提要的黑幕约 1.1 秒淡完，再停半秒。
const LANDING_BEAT_SECONDS := 1.6

signal cat_scene_finished ## 野猫一幕演完（测试钩子）
signal wall_attempt_completed ## 西墙这一段整段过关、操作已交还（测试钩子）
signal guard_failed ## 家丁事件选错一次（测试钩子）
signal sent_back ## 被抓后已送回关卡开头、操作已交还（测试钩子）
signal fragment_collected ## 木板收进梦奁、用法提示和收尾念头放完（测试钩子）

## 家丁事件的限时（秒），从进入选择态开始算。测试会调短。
@export var guard_choice_seconds: float = 7.0

## 杂草未清除时画面最左侧停在哪。和场景里 WeedBlocker 的右侧面对齐。
const WEST_GATE_X := 1350
## 拔完草之后镜头滑开用多久。
const WEST_GATE_SLIDE := 1.4
## 滑镜头期间的输入锁来源。
const LOCK_CAMERA_SLIDE := &"west_gate_slide"

@export var dialogue_box_path: NodePath
## 窗边偷听时家丁那句的立绘：隔着窗只看得见一道影子，没有五官
##（由 tools/build_jiading_silhouette.py 从 c03 的突脸图生成）。
@export var servant_silhouette: Texture2D

@onready var _courtyard: CourtyardLevel = get_node(level_path) as CourtyardLevel
@onready var _gate: Interactable = get_node_or_null(^"../Props/GateSpot")
@onready var _well: Interactable = get_node_or_null(^"../Props/WellSpot")
@onready var _exit: LevelExit = get_node_or_null(^"../Props/ToNextLevel")
@onready var _weeds: PassageGate = get_node_or_null(^"../Props/WeedsGate") as PassageGate
@onready var _incense: ChoiceTextInteractable = \
	get_node_or_null(^"../Props/IncenseBurner") as ChoiceTextInteractable
@onready var _window_trigger: Area2D = get_node_or_null(^"../Props/WindowListeningTrigger") as Area2D
@onready var _window_sfx: AudioStreamPlayer = \
	get_node_or_null(^"../Props/WindowListeningTrigger/ListeningSfx") as AudioStreamPlayer
@onready var _camera: FollowCamera2D = get_node_or_null(^"../FollowCamera2D") as FollowCamera2D
@onready var _trap: BacktrackTrap = get_node_or_null(^"../Props/InnerGateTrap") as BacktrackTrap
@onready var _lock: RotaryLockUI = get_node_or_null(^"../RotaryLock") as RotaryLockUI
@onready var _dialogue: Node = get_node_or_null(dialogue_box_path)
## 月洞门上的牌匾：文字走共用对白框，图是它底下的 `InsetView`。
@onready var _plaque: Interactable = get_node_or_null(^"../Props/MoonGatePlaque") as Interactable
@onready var _paper_overlay: Control = get_node_or_null(^"../PaperOverlay/Root") as Control
@onready var _locked_middle_overlay: Sprite2D = get_node_or_null(
	^"../Background/LockedMiddleOverlay"
) as Sprite2D
## 门口瓶 / 花 / 灯笼的提示光（`lock_clue_glow.gd`）。
@onready var _lock_clue_glow: Node2D = get_node_or_null(^"../Background/LockClueGlow") as Node2D
## 锁没开之前挡在门后的实体墙。开锁后撤掉。
@onready var _gate_blocker: CollisionObject2D = \
	get_node_or_null(^"../Terrain/InnerGateBlocker") as CollisionObject2D
@onready var _liniang: Player = get_node_or_null(^"../Player") as Player
@onready var _fade = get_node_or_null(^"../ScreenFade")
# --- 野猫 + 西墙 ---
@onready var _cat_trigger: Area2D = get_node_or_null(^"../Props/CatTrigger") as Area2D
@onready var _cat_shadow: Node2D = get_node_or_null(^"../Props/CatTrigger/Shadow") as Node2D
@onready var _wall_spot: Interactable = get_node_or_null(^"../Props/WestWall/WallSpot") as Interactable
@onready var _big_fragment: Interactable = \
	get_node_or_null(^"../Props/WestWall/BigFragment") as Interactable
@onready var _fragment_visual: CanvasItem = \
	get_node_or_null(^"../Props/WestWall/BigFragment/Visual") as CanvasItem
@onready var _box_body: StaticBody2D = get_node_or_null(^"../Props/WestWall/BoxBody") as StaticBody2D
@onready var _box_collapsed_visual: CanvasItem = \
	get_node_or_null(^"../Props/WestWall/BoxCollapsed") as CanvasItem
## 裂开之后墙下那块最大的木板：按 E 出画中画，再按一下收进梦奁。
@onready var _fragment_pickup: Interactable = \
	get_node_or_null(^"../Props/WestWall/FragmentPickup") as Interactable
@onready var _caught_cutscene: Cutscene = get_node_or_null(^"../Cutscenes/GuardCaught") as Cutscene
@onready var _spawn_point: Node2D = get_node_or_null(^"../SpawnPoint") as Node2D

## 西墙这一段正在演（闸门，防重复触发）。
var _wall_attempt_running: bool = false
var _guard_encounter: RefCounted = null


func _connect_actors() -> void:
	if _gate != null:
		_gate.interacted.connect(_on_gate_examined)
		_gate.interacted.connect(_show_inset_with_dialogue.bind(_gate))
	if _well != null:
		_well.interacted.connect(_on_well_examined)
	if _weeds != null:
		_weeds.cleared.connect(_on_weeds_cleared)
	if _incense != null:
		_incense.interacted.connect(_on_incense_examined)
		_incense.option_chosen.connect(_on_incense_option_chosen)
	if _plaque != null:
		_plaque.interacted.connect(_show_inset_with_dialogue.bind(_plaque))
	if _window_trigger != null:
		_window_trigger.body_entered.connect(_on_window_trigger_entered)
	# 门锁着时按 E 的反馈就是「把锁翻出来」：门自己只回答能不能走，
	# 「现在该弹锁界面」是编排，不是门的事。
	if _exit != null:
		_exit.interaction_blocked.connect(_on_locked_gate_tried)
	if _lock != null:
		_lock.solved.connect(_on_gate_lock_solved)
		_lock.rejected.connect(_on_gate_lock_rejected)
		_lock.opened.connect(_apply_lock_clue_glow)
		_lock.closed.connect(_apply_lock_clue_glow)
	if _trap != null:
		_trap.activated.connect(_on_trap_activated)
	if _cat_trigger != null:
		_cat_trigger.body_entered.connect(_on_cat_trigger_entered)
	if _wall_spot != null:
		_wall_spot.interacted.connect(_on_wall_examined)
	if _big_fragment != null:
		_big_fragment.interacted.connect(_on_big_fragment_used)
	if _fragment_pickup != null and _fragment_pickup.has_signal(&"collected"):
		_fragment_pickup.connect(&"collected", _on_fragment_collected)


func _restore_story_state() -> void:
	_apply_west_passage()
	_apply_window_encounter()
	_apply_cat_encounter()
	_apply_west_wall()
	# 先摆翻墙事件（决定陷阱生不生效），再摆门锁（开锁后无论如何撤掉陷阱）。
	_apply_inner_gate_lock()
	_hide_paper_overlay()
	_apply_incense()


func _on_story_ready() -> void:
	# 进关自动存一次。放在恢复之后，存下来的就是玩家真正看到的状态。
	# 没有活动槽位时（F6 单开、headless 测试）不写盘。
	# 是不是第一次落地要在存之前问：这一存就会清掉新档的 use_level_spawn。
	var first_landing := _is_first_landing()
	if first_landing:
		StoryFlagManager.set_flag(FLAG_LANDED)
	if _courtyard != null:
		_courtyard.autosave()
	if first_landing:
		_play_landing()


## 新档还没存过真坐标（use_level_spawn）= 刚从前情提要落地。读档、被抓送回开头、
## F6 单开都不算。
func _is_first_landing() -> bool:
	return not StoryFlagManager.has_flag(FLAG_LANDED) \
		and bool(SaveManager.current_save.get("use_level_spawn", false))


## 等黑幕淡完、画面停一拍，丽娘开口。先开对话框（它自己持锁）再还这里的锁，
## 中间不留可操作的空隙。
func _play_landing() -> void:
	if _liniang != null:
		_liniang.lock_input(LANDING_LOCK)
	await get_tree().create_timer(LANDING_BEAT_SECONDS, false).timeout
	_say(LANDING_THOUGHT, SPEAKER_LINIANG)
	if _liniang != null:
		_liniang.unlock_input(LANDING_LOCK)


# --- 现场链路 -------------------------------------------------------------------

func _on_gate_examined(_player: Node) -> void:
	if StoryFlagManager.has_flag(FLAG_GATE_EXAMINED):
		return
	StoryFlagManager.set_flag(FLAG_GATE_EXAMINED)


func _on_well_examined(_player: Node) -> void:
	if StoryFlagManager.has_flag(FLAG_WELL_EXAMINED):
		return
	StoryFlagManager.set_flag(FLAG_WELL_EXAMINED)
	# 占位接线：让画廊管线能被真正走通一遍（解锁 → NEW 角标 → 跨档保留）。
	# 剧情定稿后换成真正该在这里解锁的那张 CG。
	GalleryManager.unlock_cg(&"cg_placeholder_01")


func _on_weeds_cleared() -> void:
	# 障碍物自己已经把碰撞关掉、把 Flag 写好（PassageGate）。
	# Director 只决定"清完之后世界怎么变"——这里是把画面往西缓缓放开。
	if _camera == null:
		return
	# 滑动期间锁住玩家：让玩家看清楚西边多出来的那截路，也免得他一边走
	# 一边镜头在动，两个位移叠在一起看着晃。
	var player := get_node_or_null(^"../Player")
	if player != null and player.has_method("lock_input"):
		player.lock_input(LOCK_CAMERA_SLIDE)
		_camera.left_gate_opened.connect(
			func() -> void: player.unlock_input(LOCK_CAMERA_SLIDE),
			CONNECT_ONE_SHOT)
	_camera.slide_left_gate_open(WEST_GATE_SLIDE)


func _on_incense_examined(_player: Node) -> void:
	if _dialogue == null:
		return
	# 文字在 interacted 之前已经送进共用对话框，第一句已经在屏幕上。
	if StoryFlagManager.has_flag(FLAG_INCENSE_NOTE_READ):
		_show_incense_paper()
		return
	if not _dialogue.is_connected(&"line_shown", _on_incense_line_shown):
		_dialogue.connect(&"line_shown", _on_incense_line_shown)
	_hide_paper_when_closed()


## 翻到“香灰里似乎有什么东西”时，选项跟着同时出来，不用再多按一下空格。
func _on_incense_line_shown(line: String) -> void:
	if not _incense.display_text.strip_edges().ends_with(line):
		return
	_dialogue.disconnect(&"line_shown", _on_incense_line_shown)
	_dialogue.call_deferred("advance")


## 选完才到这里，纸条的文字由香炉紧接着送进对白框。
func _on_incense_option_chosen(index: int) -> void:
	if index == 0:
		StoryFlagManager.set_flag(FLAG_INCENSE_NOTE_READ)
		_show_incense_paper()
	_apply_incense()
	if index == 0:
		await Signal(_dialogue, &"closed")
		_say(INCENSE_NOTE_THOUGHT, SPEAKER_LINIANG)


## 拿出来过：以后调查直接看纸条，不再问。没拿：眼睛提示照样呼吸，表示这里还有东西。
func _apply_incense() -> void:
	if _incense == null:
		return
	if StoryFlagManager.has_flag(FLAG_INCENSE_NOTE_READ):
		_incense.display_text = _incense.option_texts[0]
		_incense.options = PackedStringArray()
		return
	_incense.set_content_revision(int(StoryFlagManager.get_value(_incense.inspected_flag, -1)) + 1)


func _show_incense_paper() -> void:
	if _paper_overlay != null:
		_paper_overlay.visible = true
	_hide_paper_when_closed()


func _hide_paper_when_closed() -> void:
	if not _dialogue.is_connected(&"closed", _hide_paper_overlay):
		_dialogue.connect(&"closed", _hide_paper_overlay, CONNECT_ONE_SHOT)


func _hide_paper_overlay() -> void:
	if _paper_overlay != null:
		_paper_overlay.visible = false
	# 说明在第二句之前就被关掉时，别去翻下一段无关对话的页。
	if _dialogue != null and _dialogue.is_connected(&"line_shown", _on_incense_line_shown):
		_dialogue.disconnect(&"line_shown", _on_incense_line_shown)


## 带图的调查点（大门、牌匾）：字在 `interacted` 之前已经送进对白框，
## 这里只管它底下的 `InsetView`：和字一起开，丽娘接的那句也说完才收。
func _show_inset_with_dialogue(_player: Node, spot: Interactable) -> void:
	var view := spot.get_node_or_null(^"InsetView")
	if view == null or _dialogue == null:
		return
	view.play()
	# 关卡先收到 closed 接上丽娘那句，所以这里醒来时框要么还开着，要么真说完了。
	while bool(_dialogue.call("is_showing")):
		await Signal(_dialogue, &"closed")
	view.close()


func _on_window_trigger_entered(body: Node2D) -> void:
	if body is not Player or StoryFlagManager.has_flag(FLAG_WINDOW_ENCOUNTERED):
		return
	# 先落 Flag 并关掉触发器，防止对话锁住玩家时 Area2D 重复触发。
	StoryFlagManager.set_flag(FLAG_WINDOW_ENCOUNTERED)
	_apply_window_encounter()
	if _window_sfx != null and _window_sfx.stream != null:
		_window_sfx.play()
	_run_window_listening()


func _run_window_listening() -> void:
	var dialogue: Node = get_node_or_null(dialogue_box_path)
	if dialogue == null or not dialogue.has_method("ask"):
		return
	var choice: int = int(await dialogue.call(
		"ask",
		"窗户外好像有什么声音，要偷听吗？",
		PackedStringArray(["偷听", "算了"])))
	if choice != 0:
		return
	# 共用对话框会在每一句显示期间持有自己的输入锁；按空格推进并在末句释放。
	dialogue.call("show_text", "“小姐当真还在房中？”", servant_silhouette, "家丁")
	await dialogue.closed
	dialogue.call("show_text", "“小姐刚喝了药，睡得正沉，你们巡逻路过小姐院前小声些，别把小姐吵醒了。”", null, "丫鬟春香")


func _apply_window_encounter() -> void:
	if _window_trigger != null:
		# 会从 body_entered 回调里走到这里：回调期间引擎不许直接改 monitoring，只能延迟改。
		_window_trigger.set_deferred(&"monitoring",
			not StoryFlagManager.has_flag(FLAG_WINDOW_ENCOUNTERED))


## 门锁着时按 E：把三重旋锁翻出来。UI 自己有 `can_open()` 闸门，
## 连按或按住不放都只会有一个界面，也不会开完立刻被同一次输入关掉。
## 翻墙事件没做完之前，这扇门只是一扇锁死的门：给一句念头，不翻出锁。
func _on_locked_gate_tried(_player: Node) -> void:
	if not StoryFlagManager.has_flag(FLAG_WALL_ATTEMPT_FINISHED):
		_say(LOCKED_GATE_THOUGHT, SPEAKER_LINIANG)
		return
	if not _is_fragment_taken():
		_say(FRAGMENT_REMINDER, SPEAKER_LINIANG)
		return
	if _lock != null:
		_lock.open()


## 转错之后的提示，按累计次数一步步给（次数在 `InnerGateLockConfig`）。
## 第二步这里只出念头，光不在这里：锁界面关掉时由 `_apply_lock_clue_glow()` 点亮。
func _on_gate_lock_rejected(failed_attempts: int) -> void:
	match failed_attempts:
		InnerGateLockConfig.HINT_THOUGHT_AFTER:
			_lock.show_thought(LOCK_CLUE_THOUGHT)
		InnerGateLockConfig.HINT_GLOW_AFTER:
			_lock.show_thought(LOCK_LOOK_AGAIN_THOUGHT)
		InnerGateLockConfig.HINT_SKIP_AFTER:
			_lock.pulse_skip_button()


## 门口的提示光：转错够次数、锁没开、锁界面也没开着时才亮。幂等。
func _apply_lock_clue_glow() -> void:
	if _lock_clue_glow == null or _lock == null:
		return
	_lock_clue_glow.call("set_active", not _lock.is_open() and not _lock.is_solved()
		and _lock.get_failed_attempts() >= InnerGateLockConfig.HINT_GLOW_AFTER)


# --- 野猫 ---------------------------------------------------------------------

func _on_cat_trigger_entered(body: Node2D) -> void:
	if body is not Player or StoryFlagManager.has_flag(FLAG_CAT_ENCOUNTERED):
		return
	StoryFlagManager.set_flag(FLAG_CAT_ENCOUNTERED)
	_apply_cat_encounter()
	_run_cat_scene()


## 黑影一闪 → 丽娘僵住 → 爪印 → 念头。全程锁输入；先开对话框（它自己持锁）
## 再还这里的锁，中间不留可操作的空隙。
func _run_cat_scene() -> void:
	if _liniang != null:
		_liniang.lock_input(CAT_LOCK)
	if _cat_shadow != null:
		_cat_shadow.visible = true
		var tween := create_tween()
		tween.tween_property(_cat_shadow, "position:x", 260.0, 0.35).from(-260.0)
		await tween.finished
		_cat_shadow.visible = false
	await get_tree().create_timer(0.5).timeout
	await _say_and_wait(CAT_LINES, "")
	_say(CAT_THOUGHT, SPEAKER_LINIANG)
	if _liniang != null:
		_liniang.unlock_input(CAT_LOCK)
	cat_scene_finished.emit()


func _apply_cat_encounter() -> void:
	_set_area_active(_cat_trigger, not StoryFlagManager.has_flag(FLAG_CAT_ENCOUNTERED))
	if _cat_shadow != null:
		_cat_shadow.visible = false
		# _set_area_active 会把整个触发器藏起来；影子演出时要单独露出来。
		if _cat_trigger != null:
			_cat_trigger.visible = true


# --- 西墙：调查墙根 → 踩大木板 → 木板裂开 → 家丁 ---------------------------

func _on_wall_examined(_player: Node) -> void:
	if StoryFlagManager.has_flag(FLAG_WALL_ATTEMPT_FINISHED):
		_say(WALL_AFTER_THOUGHT, SPEAKER_LINIANG)
		return
	if StoryFlagManager.has_flag(FLAG_WALL_EXAMINED):
		_say(WALL_AGAIN_THOUGHT, SPEAKER_LINIANG)
		return
	StoryFlagManager.set_flag(FLAG_WALL_EXAMINED)
	MemoryManager.unlock_memory(MEMORY_BIRD_MARK)
	_apply_west_wall()
	await _say_and_wait(WALL_FIRST_TEXT, "")
	_say(WALL_FIRST_THOUGHT, SPEAKER_LINIANG)


func _on_big_fragment_used(_player: Node) -> void:
	if StoryFlagManager.has_flag(FLAG_WALL_ATTEMPT_FINISHED) or _wall_attempt_running:
		return
	_run_wall_attempt()


## 踩上大木板 → 踮脚还差一点 → 木板裂开、摔下来 → 家丁二选一
## （选错 → 被抓 → 送回关卡开头）→ 家丁走远、操作交还，墙下留着最大的那块木板
## 等玩家自己捡（见 `_on_fragment_collected()`）。
func _run_wall_attempt() -> void:
	_wall_attempt_running = true
	if _liniang != null:
		_liniang.lock_input(WALL_LOCK)
	_stand_on_fragment()
	await get_tree().create_timer(STAND_BEAT_SECONDS).timeout
	await _say_and_wait(STAND_THOUGHT, SPEAKER_LINIANG)
	await _say_and_wait(CRACK_TEXT, "")
	_break_fragment()
	if _guard_encounter == null:
		_guard_encounter = GuardEncounter.new(_dialogue, get_tree())
	var passed: bool = await _guard_encounter.call(
		"run", guard_choice_seconds, StoryFlagManager.has_flag(FLAG_GUARD_CAUGHT_ONCE))
	if not passed:
		StoryFlagManager.set_flag(FLAG_GUARD_CAUGHT_ONCE, true, false)
		guard_failed.emit()
		await _caught_and_sent_back()
		return
	StoryFlagManager.set_flag(FLAG_WALL_ATTEMPT_FINISHED)
	if _courtyard != null:
		_courtyard.autosave()
	await _say_and_wait(CLOSING_TEXT, "")
	_wall_attempt_running = false
	_apply_west_wall()  # 墙下亮出那块能捡的木板
	if _liniang != null:
		_liniang.unlock_input(WALL_LOCK)
	wall_attempt_completed.emit()


## 画中画里确认收下木板：梦奁【箱子碎片】阶段 0 + 一次梦奁用法提示 + 收尾念头。
## 之后回头陷阱生效、旋锁门翻得出锁（都在 `_apply_west_wall()` / 门的回调里看木板收没收）。
func _on_fragment_collected(_player: Node) -> void:
	if _is_fragment_taken():
		return
	MemoryManager.unlock_memory(MEMORY_TRUNK_FRAGMENT)
	_apply_west_wall()
	if _courtyard != null:
		_courtyard.autosave()
	var box: Node = _courtyard.get_node_or_null(^"MemoryBoxUI") if _courtyard != null else null
	if box != null:
		box.call(&"open_through_dialogue", _dialogue)  # 字一出来就能直接按 Tab
	await _say_and_wait(MEMORY_BOX_HINT, "")
	if box != null:
		await get_tree().process_frame
		if box.call(&"is_open"):
			await Signal(box, &"closed")  # 翻完梦奁合上，再出收尾念头
	await _say_and_wait(CLOSING_THOUGHT, SPEAKER_LINIANG)
	fragment_collected.emit()


## 木板收没收以梦奁为准（c01 是【箱子碎片】的第一块），不另记一份 Flag。
func _is_fragment_taken() -> bool:
	return MemoryManager.has_memory(MEMORY_TRUNK_FRAGMENT)


## c01 不能跳：木板临时变成实体，把人直接摆到板面上。
func _stand_on_fragment() -> void:
	if _box_body != null:
		_box_body.collision_layer = 1
	if _liniang != null and _box_body != null:
		_liniang.velocity = Vector2.ZERO
		_liniang.global_position = Vector2(_box_body.global_position.x, FRAGMENT_TOP_Y)


## 裂开：换成碎木头外观、撤掉实体，人自己掉回地面。
func _break_fragment() -> void:
	if _box_body != null:
		_box_body.collision_layer = 0
	if _fragment_visual != null:
		_fragment_visual.visible = false
	if _box_collapsed_visual != null:
		_box_collapsed_visual.visible = true


## 选错：家丁冲过来把人抓走（演出停在全黑）→ 趁黑送回关卡开头、木板摆回
## 原样 → 亮起、还输入。走回墙下再踩一次就能重来。
func _caught_and_sent_back() -> void:
	if _caught_cutscene != null:
		_caught_cutscene.play()
		await _caught_cutscene.finished
	elif _fade != null:
		await _fade.fade_out(0.6)
	if _liniang != null:
		_liniang.velocity = Vector2.ZERO
		_liniang.global_position = _spawn_point.global_position if _spawn_point != null \
			else _liniang.global_position
	_wall_attempt_running = false
	_apply_west_wall()  # 裂开是运行时状态：木板回到原样
	await get_tree().create_timer(SENT_BACK_BLACK_SECONDS).timeout
	if _fade != null:
		await _fade.fade_in(0.8)
	if _liniang != null:
		_liniang.unlock_input(WALL_LOCK)
	sent_back.emit()


## 走进尾部区域之后给相机挂一道待落的左闸门：**等画面最左侧自己走到 7700 才
## 落闸**，所以画面不会在某一帧跳一下，之后西边的视野也让不回来了。
## 和西侧杂草共用 FollowCamera2D 的同一层闸门，所以解锁时不能直接
## `release_left_gate()`，要重新跑一遍 `_apply_west_passage()`（见下）。
func _on_trap_activated() -> void:
	if _camera != null:
		_camera.arm_left_gate_latch(int(InnerGateLockConfig.TRAP_CAMERA_GATE_X))


## 锁开了。**这里是唯一写「门已解锁」的地方**：锁界面只发 `solved`，
## 门槛怎么放开、尾部的返回封锁怎么撤、什么时候进里院，都在这一条链上。
##
## 开锁 = 门开了 = 直接进里院。玩家**不会**走到锁右边那片地方去
## （那里始终有实体阻挡，见 `_apply_inner_gate_lock()`），所以这里主动
## 走一次场景切换——「怎么走」仍然是关卡的 `go_to_next_level()`。
## 关于这把锁的三句话在里院开头说（`FLAG_C02_ARRIVAL_PENDING`），这里不停。
func _on_gate_lock_solved() -> void:
	if not StoryFlagManager.has_flag(FLAG_INNER_GATE_UNLOCKED):
		StoryFlagManager.set_flag(FLAG_INNER_GATE_UNLOCKED)
		StoryFlagManager.set_flag(FLAG_C02_ARRIVAL_PENDING)
		_apply_inner_gate_lock()
	_enter_inner_courtyard()


## 去里院。幂等由 `CourtyardLevel.go_to_next_level()` 保证（`_leaving` 闸门），
## 所以现场开锁和「已解锁时按 E」两条路都走这里，不会切两次。
func _enter_inner_courtyard() -> void:
	if _courtyard == null or _exit == null:
		return
	_courtyard.go_to_next_level(_exit.target_scene)


# --- 恢复链路 -------------------------------------------------------------------

## 西墙一带的终态：大木板能不能踩、碎木头在不在、能捡的木板在不在、回头陷阱生不生效。
## 演出途中的「木板裂开」是运行时状态；整段过关后只剩碎木头，最大那块收进梦奁前一直留在墙下。
func _apply_west_wall() -> void:
	var examined := StoryFlagManager.has_flag(FLAG_WALL_EXAMINED)
	var finished := StoryFlagManager.has_flag(FLAG_WALL_ATTEMPT_FINISHED)
	var taken := _is_fragment_taken()
	var usable := examined and not finished
	var pickup_active := finished and not taken and not _wall_attempt_running
	_set_area_active(_fragment_pickup, pickup_active)
	if pickup_active:
		_refresh_targets_after_physics()
	_set_area_active(_big_fragment, usable)
	if _big_fragment != null:
		# 没调查墙根之前木板也躺在那里，只是还不能交互。
		_big_fragment.visible = not finished
	if usable:
		_refresh_targets_after_physics()
	if not _wall_attempt_running:
		if _box_body != null:
			_box_body.collision_layer = 0
		if _fragment_visual != null:
			_fragment_visual.visible = true
		if _box_collapsed_visual != null:
			_box_collapsed_visual.visible = finished
	# 回头陷阱的前置条件：西墙这一段没做完，尾部的陷阱和硬边界都不生效，
	# 免得玩家还没去西墙就被关在门前那一截里。开锁之后由 _apply_inner_gate_lock() 撤掉。
	if _trap != null and not StoryFlagManager.has_flag(FLAG_INNER_GATE_UNLOCKED):
		if finished and taken:
			_trap.arm()
		else:
			_trap.disarm()


## 开关一个交互区 / 触发区。会从 body_entered 回调里调用，Godot 禁止在
## in/out 信号处理中立即改监测状态，所以三项碰撞状态统一 deferred。
func _set_area_active(area: Area2D, active: bool) -> void:
	if area == null:
		return
	area.visible = active
	area.set_deferred(&"monitoring", active)
	area.set_deferred(&"monitorable", active)
	var collision := area.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if collision != null:
		collision.set_deferred(&"disabled", not active)


## 交互区刚启用、玩家已经站在里面时收不到 area_entered，补登记一次。
func _refresh_targets_after_physics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if _liniang == null:
		return
	var detector := _liniang.get_node_or_null(^"InteractionDetector") as InteractionDetector
	if detector != null:
		detector.refresh_overlaps()


func _say(text: String, speaker: String) -> void:
	if _dialogue != null and not text.is_empty():
		_dialogue.call("show_text", text, null, speaker)


func _say_and_wait(text: String, speaker: String) -> void:
	if _dialogue == null or text.is_empty():
		return
	_dialogue.call("show_text", text, null, speaker)
	await Signal(_dialogue, &"closed")

## 西侧通路：杂草没拔掉之前画面最左停在 1350，拔掉后回到真实场景边界。
## 相机闸门放在 Director 而不是 PassageGate 里——"清障之后镜头能看多远"是
## 关卡编排，不是那丛草自己的事。
func _apply_west_passage() -> void:
	if _camera == null:
		return
	if StoryFlagManager.has_flag(FLAG_WEEDS_CLEARED):
		# 恢复链路只摆终态、不放动画——读档回来不该再看一遍镜头滑动。
		_camera.release_left_gate()
	else:
		_camera.set_left_gate(WEST_GATE_X)


## 里院门锁的终态。门槛本身是 `LevelExit.required_flag`（场景里已填同一个
## Flag，这里补一次保证 Flag 名只有一个来源）；这里摆的是**跟着它一起变**
## 的东西：尾部返回封锁还生不生效、锁界面还能不能玩。
## 幂等 —— 现场解锁和读档恢复走同一条路。
func _apply_inner_gate_lock() -> void:
	var unlocked := StoryFlagManager.has_flag(FLAG_INNER_GATE_UNLOCKED)
	if _locked_middle_overlay != null:
		_locked_middle_overlay.visible = not unlocked
	if _exit != null:
		_exit.required_flag = FLAG_INNER_GATE_UNLOCKED
	if _lock != null:
		_lock.set_solved(unlocked)
	_apply_lock_clue_glow()
	if _gate_blocker != null:
		# **开锁之后也不撤**：锁右边那片地方玩家永远走不进去，通往里院的唯一
		# 途径是和锁交互（开锁即跳转，见 `_enter_inner_courtyard()`）。
		# 保留这行而不是把它删掉，是为了让「这面墙一直在」有一个明确的落点，
		# 而不是靠场景里那个节点的默认值。
		_gate_blocker.collision_layer = 1
	if _trap != null and unlocked:
		# 锁一开：硬边界撤掉、x=7800 的黑幕重置失效。旧触发器留在场景里
		# 也不会再传送玩家，西边被封的那一段重新走得通。
		_trap.disarm()
	if unlocked and _camera != null:
		# 待落闸门撤掉，并把画面左边界交还给西侧通路的规则
		# （杂草没拔 → 1350，拔了 → 场景边界）。不能直接 release：
		# 那会顺手把杂草那道闸门也打开。
		_camera.arm_left_gate_latch(-1)
		_apply_west_passage()
