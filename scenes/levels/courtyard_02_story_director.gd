extends StoryDirector
## courtyard_02（里院）的剧情编排。目前是占位骨架，结构和 courtyard_01 一致。
##
## 因果链待叙事定稿。现在只做：进关自动存档、调查过的物件记 Flag，
## 以及路中间的第二块箱子碎片（位置是占位，终稿归用户）：按 E → 画中画 →
## 再按一下收进梦奁（`scenes/components/box_fragment_pickup.tscn`）。
## 不会漏：碎片没捡、或药圃笔记没读（2026-12-23 用户定；笔记让玩家认得“云游”，c04 醒来那句才懂），
## 去 c03 的出口都不放行，只给念头提醒回头（`_on_exit_blocked()`）。
##
## 开头：c01 的旋锁一解开就切过来，丽娘站在出生点先说三句（`_play_arrival()`），只说一次。
##
## 药圃这一段的顺序（2026-12-23 用户定）：
##   1. 调查药圃（`Props/FlowerSpot`，这时石像还不能调查）；
##   2. 调查的字和丽娘接的那段都说完，三尊石像换成睁眼的（`Background/StatuesEyesOpen` 盖在中景上）；
##   3. 丽娘走开 `notice_walk_distance` 远，自动说一句 STATUES_THOUGHT；
##   4. 说完中间那尊轻轻亮起（`Background/StatueGlow`），这时才能调查；
##   5. 回去按 E 看石像 → 读到药圃笔记，微光收掉，丽娘接一段自语（HERB_NOTE_THOUGHT_*，只在第一次读完说）。
## 走到哪一步由 `_apply_statues()` 按 Flag 摆，读档也走它。
##
## 药圃笔记（云岫的纸卷）藏在三尊石像中间那尊的暗格里：按 E → 画中画 → 点眉心 →
## 下巴滑开 → 点纸卷 → 对白放笔记、铺纸张图（`scenes/props/courtyard_02/statue_compartment.tscn`）。
## 纸张图两页，跟着对白翻：前两句配第一页（怀瑾……），第三句起换第二页（吾素爱……——云游）。
## 两页一直叠着铺：当前页在上，另一页压暗垫在后面露出边角，提示有两页；换页时响翻纸声。
## 下巴下滑的石头摩擦声在画中画场景里（`statue_compartment_view.tscn` 的 `ChinSlideSound`）。
## 署名“云游”是母亲的笔名（2026-12-21 定）。

## c01 解开旋锁时写下、开头三句说完后清掉。读档、单开本关都没有它，不会说。
## 与 courtyard_01_story_director.gd 的 FLAG_C02_ARRIVAL_PENDING 必须一致。
const FLAG_ARRIVAL_PENDING := &"courtyard_02.arrival_pending"
const FLAG_SCREEN_EXAMINED := &"courtyard_02.screen_examined"
## 调查过药圃，三尊石像已经睁眼。
const FLAG_STATUES_AWAKE := &"courtyard_02.statues_awake"
## 丽娘已经发现石像睁着眼（那句自语说完了）。从这里起中间那尊能调查。
const FLAG_STATUES_NOTICED := &"courtyard_02.statues_noticed"
## 已经从石像暗格里取出药圃笔记读过。读档时暗格保持打开。
const FLAG_HERB_NOTE_FOUND := &"courtyard_02.herb_note_found"
## 第二块箱子碎片已捡到。梦奁【箱子碎片】推进一阶。
const FLAG_BOX_FRAGMENT_TAKEN := &"courtyard_02.box_fragment_taken"
const MEMORY_TRUNK_FRAGMENT := &"travel_trunk_fragment"
const SPEAKER_LINIANG := "丽娘"
const ARRIVAL_LOCK := &"courtyard_02_arrival"
## 切过来先让玩家看一眼院子，再开口。
const ARRIVAL_BEAT_SECONDS := 0.8
## 刚进里院说的三句，说的是身后那把旋锁（用户 2026-12-24 定稿）。在 c01 点“跳过谜题”的玩家也会听到，别写成解法。
const ARRIVAL_THOUGHT := "寻常院子的门都是从里头锁的。怎么偏偏刚才那一扇的锁在外头？\n难道……这里从前关过人？\n罢了，先往前走走看。"
## 调查完药圃、走出几步之后的自语（2026-12-24 文本整理）。
const STATUES_THOUGHT := "嗯？刚刚这些石像就是睁着眼睛的吗？"
## 第一次读完药圃笔记之后的自语（2026-12-24 文本整理）。“又是”接 c01 香炉纸条的落款；
## 纸条可以不看，没看过的就换成不带“又是”的第一句。
const HERB_NOTE_THOUGHT_AGAIN := "云游……又是云游，难道这是云游的院子？"
const HERB_NOTE_THOUGHT_FIRST := "云游……难道这是云游的院子？"
const HERB_NOTE_THOUGHT_END := "怀瑾是阿爹的字，此人与阿爹是什么关系，竟如此亲昵地称呼。\n我从未听闻府中曾有过这样一位……云游，会是阿爹的旧友吗？"
## c01 香炉灰里的纸条拿出来看过（只看了香炉、没拿纸条不算）。
const FLAG_C01_INCENSE_NOTE_READ := &"courtyard_01.incense_note_read"
## 离石像这么近才说那句自语：保证说的时候石像还在画面里（视口半宽 736）。
const STATUES_IN_VIEW_DISTANCE := 620.0
const FRAGMENT_TEXT := "脚被绊了一下，翻开杂草看到一块木板。
铜包角，和前院墙下那块是同一只箱子上的。"
const FRAGMENT_THOUGHT := "竟真的还有其余碎片，一同收起来吧。"
## 药圃笔记每一页从对白第几句（从 0 数）开始显示，和 `_paper_pages` 一一对应。
## 笔记原文在 `Props/StatueCompartment` 的 display_text 上，改句数时同步这里。
const HERB_NOTE_PAGE_START_LINES: Array[int] = [0, 2]
## 叠在后面那页纸的颜色（压暗一点，看得出是“下面还有一页”）。两页素材本来就一正一斜、
## 位置错开，后面那页会从前一页边上露出来，不另外挪位置。
const PAPER_BACK_PAGE_TINT := Color(0.6, 0.58, 0.56, 1.0)
## 没捡碎片就想去下一处庭院时的念头（占位）。
const FRAGMENT_REMINDER := "草丛中那块木板……还是带上吧。"
## 没读药圃笔记就想去下一处庭院时的念头（占位）：药圃还没看过 / 石像已经亮了。
const HERB_GARDEN_REMINDER := "方才那丛花……怎么还开着？回去看看吧。"
const STATUE_REMINDER := "中间那尊石像……还是回去看看吧。"

signal arrival_finished ## 开头三句说完、操作已交还（测试钩子）
signal fragment_collected ## 第二块碎片收进梦奁、说明放完（测试钩子）

@export var dialogue_box_path: NodePath

@export_group("Statues")
## 调查完药圃后走开多远（世界像素，左右都算）丽娘才发觉石像睁着眼。
@export_range(0.0, 600.0, 10.0, "suffix:px") var notice_walk_distance: float = 260.0
## 中间那尊的微光亮起 / 收掉用时。
@export_range(0.0, 5.0, 0.1, "suffix:s") var statue_glow_fade_seconds: float = 1.4
@export_group("")

## 药圃笔记这段对白放到第几句了（-1 = 没在放）。只给纸张图翻页用。
var _herb_note_line: int = -1
## 现在叠在最上面的是哪一页。
var _paper_page: int = 0
## 从哪个 x 开始数“走了几步”：药圃调查完时丽娘站的位置。
var _walk_from_x: float = 0.0
var _glow_tween: Tween = null

@onready var _courtyard: CourtyardLevel = get_node(level_path) as CourtyardLevel
@onready var _liniang: Player = get_node_or_null(^"../Player") as Player
@onready var _screen: Interactable = get_node_or_null(^"../Props/ScreenSpot")
@onready var _herb_garden: Interactable = get_node_or_null(^"../Props/FlowerSpot") as Interactable
@onready var _statue: Interactable = get_node_or_null(^"../Props/StatueCompartment") as Interactable
@onready var _statue_eyes_open: CanvasItem = get_node_or_null(^"../Background/StatuesEyesOpen") as CanvasItem
@onready var _statue_glow: CanvasItem = get_node_or_null(^"../Background/StatueGlow") as CanvasItem
@onready var _dialogue: Node = get_node_or_null(dialogue_box_path)
@onready var _paper_overlay: Control = get_node_or_null(^"../PaperOverlay/Root") as Control
@onready var _paper_pages: Array[CanvasItem] = [
	get_node_or_null(^"../PaperOverlay/Root/PaperNote") as CanvasItem,
	get_node_or_null(^"../PaperOverlay/Root/PaperNotePage2") as CanvasItem,
]
## 翻页声（录音，见 `assets/audio/sfx/paper/SOURCES.md`）。
@onready var _page_turn_sound: AudioStreamPlayer = get_node_or_null(^"../PaperOverlay/PageTurnSound") as AudioStreamPlayer
@onready var _fragment: Interactable = get_node_or_null(^"../Props/BoxFragment") as Interactable
@onready var _exit: LevelExit = get_node_or_null(^"../Props/ToCourtyard03") as LevelExit


func _connect_actors() -> void:
	set_process(false)
	if _screen != null:
		_screen.interacted.connect(_on_screen_examined)
	if _herb_garden != null:
		_herb_garden.interacted.connect(_on_herb_garden_examined)
	if _statue != null and _statue.has_signal(&"note_found"):
		_statue.connect(&"note_found", _on_herb_note_found)
	if _fragment != null and _fragment.has_signal(&"collected"):
		_fragment.connect(&"collected", _on_fragment_collected)
	if _exit != null:
		_exit.interaction_blocked.connect(_on_exit_blocked)


func _restore_story_state() -> void:
	_hide_paper_overlay()
	_apply_fragment()
	_apply_statues(true)
	_apply_exit()
	# 石像睁了眼、话还没说就存的档：从药圃那里接着数步子。
	if _herb_garden != null:
		_walk_from_x = _herb_garden.global_position.x


func _on_story_ready() -> void:
	if StoryFlagManager.has_flag(FLAG_ARRIVAL_PENDING):
		_play_arrival()
		return
	if _courtyard != null:
		_courtyard.autosave()


## 刚从 c01 过来：停一拍，丽娘说三句。先开对话框（它自己持锁）再还这里的锁，中间不留可操作的空隙。
## 说完才清 Flag、存档：话没听完就退出，读档会重说（离开 c01 时已经存过一次）。
func _play_arrival() -> void:
	if _liniang != null:
		_liniang.lock_input(ARRIVAL_LOCK)
	await get_tree().create_timer(ARRIVAL_BEAT_SECONDS, false).timeout
	if _dialogue != null:
		_dialogue.call("show_text", ARRIVAL_THOUGHT, null, SPEAKER_LINIANG)
	if _liniang != null:
		_liniang.unlock_input(ARRIVAL_LOCK)
	if _dialogue != null:
		await Signal(_dialogue, &"closed")
	StoryFlagManager.clear_flag(FLAG_ARRIVAL_PENDING)
	if _courtyard != null:
		_courtyard.autosave()
	arrival_finished.emit()


func _on_screen_examined(_player: Node) -> void:
	if StoryFlagManager.has_flag(FLAG_SCREEN_EXAMINED):
		return
	StoryFlagManager.set_flag(FLAG_SCREEN_EXAMINED)
	# 占位接线，同 courtyard_01。剧情定稿后换成真正的 CG id。
	GalleryManager.unlock_cg(&"cg_placeholder_02")


## 药圃的字由它自己的 `text_requested` 送进对白框（先于本信号），关卡再接丽娘那段；都说完石像才睁眼。
func _on_herb_garden_examined(_player: Node) -> void:
	if StoryFlagManager.has_flag(FLAG_STATUES_AWAKE) or StoryFlagManager.has_flag(FLAG_HERB_NOTE_FOUND):
		return
	while _dialogue != null and bool(_dialogue.call("is_showing")):
		await Signal(_dialogue, &"closed")
	_wake_statues()


func _wake_statues() -> void:
	StoryFlagManager.set_flag(FLAG_STATUES_AWAKE)
	if _liniang != null:
		_walk_from_x = _liniang.global_position.x
	_apply_statues()


## 只在“石像睁了眼、丽娘还没发觉”期间跑（由 `_apply_statues()` 开关）：数她走开了多远。
func _process(_delta: float) -> void:
	if _liniang == null or _statue == null or _liniang.is_input_locked():
		return
	var x := _liniang.global_position.x
	if absf(x - _walk_from_x) < notice_walk_distance \
			or absf(x - _statue.global_position.x) > STATUES_IN_VIEW_DISTANCE:
		return
	_notice_statues()


## 丽娘发觉石像睁着眼：说完那句，中间那尊亮起、可以调查。
func _notice_statues() -> void:
	set_process(false)
	if _dialogue != null:
		_dialogue.call("show_text", STATUES_THOUGHT, null, SPEAKER_LINIANG)
		await Signal(_dialogue, &"closed")
	StoryFlagManager.set_flag(FLAG_STATUES_NOTICED)
	_apply_statues()


## 石像暗格里的纸卷 = 药圃笔记。笔记文字由石像自己的 `text_requested` 送进对白框
## （紧接在本信号之后）；这里记 Flag，铺纸张图，并跟着对白一句句翻页；字幕关闭时
## 一并收起黑幕与纸张图，同时收掉石像的微光（见 `_on_herb_note_closed()`）。
func _on_herb_note_found(_player: Node) -> void:
	var first_read := not StoryFlagManager.has_flag(FLAG_HERB_NOTE_FOUND)
	StoryFlagManager.set_flag(FLAG_HERB_NOTE_FOUND)
	_apply_exit()
	if _paper_overlay == null or _dialogue == null:
		_apply_statues()
		return
	_herb_note_line = -1
	_show_paper_page(0)
	_paper_overlay.visible = true
	if _dialogue.has_signal(&"line_shown") and not _dialogue.is_connected(&"line_shown", _on_herb_note_line):
		_dialogue.connect(&"line_shown", _on_herb_note_line)
	if _dialogue.has_signal(&"closed") and not _dialogue.is_connected(&"closed", _on_herb_note_closed):
		_dialogue.connect(&"closed", _on_herb_note_closed.bind(first_read), CONNECT_ONE_SHOT)


## 笔记读完：收起纸张图，收掉石像的微光；第一次读完丽娘接一段自语。
func _on_herb_note_closed(first_read: bool) -> void:
	_hide_paper_overlay()
	_apply_statues()
	if first_read:
		var seen_name_before := StoryFlagManager.has_flag(FLAG_C01_INCENSE_NOTE_READ)
		var opening := HERB_NOTE_THOUGHT_AGAIN if seen_name_before else HERB_NOTE_THOUGHT_FIRST
		_dialogue.call("show_text", opening + "\n" + HERB_NOTE_THOUGHT_END, null, SPEAKER_LINIANG)


## 对白每翻一句：按 HERB_NOTE_PAGE_START_LINES 换到对应那页纸；真换了页才响翻页声。
func _on_herb_note_line(_line: String) -> void:
	_herb_note_line += 1
	var page := 0
	for i in HERB_NOTE_PAGE_START_LINES.size():
		if _herb_note_line >= HERB_NOTE_PAGE_START_LINES[i]:
			page = i
	if page != _paper_page and _page_turn_sound != null and _page_turn_sound.stream != null:
		_page_turn_sound.play()
	_show_paper_page(page)


## 两页一直都铺着：当前页在上、原样颜色；其余页压暗垫在下面，提示还有别的页。
func _show_paper_page(index: int) -> void:
	_paper_page = index
	for i in _paper_pages.size():
		var page := _paper_pages[i]
		if page == null:
			continue
		page.visible = true
		page.z_index = 1 if i == index else 0
		page.modulate = Color.WHITE if i == index else PAPER_BACK_PAGE_TINT


## 按 Flag 摆好石像：睁没睁眼、能不能调查、亮不亮、暗格开没开。
## 后一步的 Flag 包含前一步（旧存档只有“读过笔记”也算全走完）。
## 没读过笔记不去合上暗格：这一局按过眉心就让它保持打开。
func _apply_statues(instant: bool = false) -> void:
	var note_read := StoryFlagManager.has_flag(FLAG_HERB_NOTE_FOUND)
	var noticed := note_read or StoryFlagManager.has_flag(FLAG_STATUES_NOTICED)
	var awake := noticed or StoryFlagManager.has_flag(FLAG_STATUES_AWAKE)
	var waiting := noticed and not note_read
	if _statue_eyes_open != null:
		_statue_eyes_open.visible = awake
	if _statue != null:
		if note_read:
			_statue.call("set_revealed", true)
		# 药圃和石像的范围叠着，亮着的时候让石像优先。
		_statue.interact_priority = 1 if waiting else 0
		_set_statue_active(noticed)
	_set_statue_glow(waiting, instant)
	set_process(awake and not noticed)


## 开关石像的调查范围。连碰撞形状一起开关：丽娘已经站在范围里时，
## 只改监测状态不会重新配对，提示出不来。
func _set_statue_active(active: bool) -> void:
	_statue.set_deferred(&"monitoring", active)
	_statue.set_deferred(&"monitorable", active)
	var collision := _statue.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if collision != null:
		collision.set_deferred(&"disabled", not active)


## 中间那尊的微光渐亮 / 渐收；明暗呼吸由场景里的 BrightnessPulse 管，这里只管透明度。
func _set_statue_glow(lit: bool, instant: bool) -> void:
	if _statue_glow == null:
		return
	if _glow_tween != null:
		_glow_tween.kill()
		_glow_tween = null
	var goal := 1.0 if lit else 0.0
	if instant or not _statue_glow.visible and not lit:
		_statue_glow.modulate.a = goal
		_statue_glow.visible = lit
		return
	_statue_glow.visible = true
	_glow_tween = create_tween()
	_glow_tween.tween_property(_statue_glow, ^"modulate:a", goal, statue_glow_fade_seconds) \
		.set_trans(Tween.TRANS_SINE)
	if not lit:
		_glow_tween.tween_callback(_statue_glow.hide)


func _hide_paper_overlay() -> void:
	_herb_note_line = -1
	if _dialogue != null and _dialogue.is_connected(&"line_shown", _on_herb_note_line):
		_dialogue.disconnect(&"line_shown", _on_herb_note_line)
	if _paper_overlay != null:
		_paper_overlay.visible = false
	_show_paper_page(0)


## 画中画里确认收下之后：记 Flag、梦奁推进一阶、存档，再放说明。
func _on_fragment_collected(_player: Node) -> void:
	if StoryFlagManager.has_flag(FLAG_BOX_FRAGMENT_TAKEN):
		return
	StoryFlagManager.set_flag(FLAG_BOX_FRAGMENT_TAKEN)
	MemoryManager.advance_memory(MEMORY_TRUNK_FRAGMENT)
	_apply_fragment()
	if _courtyard != null:
		_courtyard.autosave()
	if _dialogue != null:
		_dialogue.call("show_text", FRAGMENT_TEXT)
		await Signal(_dialogue, &"closed")
		_dialogue.call("show_text", FRAGMENT_THOUGHT, null, SPEAKER_LINIANG)
		await Signal(_dialogue, &"closed")
	fragment_collected.emit()


## 出口要两样：读过药圃笔记、捡了碎片。LevelExit 只认一个 Flag，先认笔记，读过再认碎片。
func _apply_exit() -> void:
	if _exit != null:
		_exit.required_flag = FLAG_BOX_FRAGMENT_TAKEN \
			if StoryFlagManager.has_flag(FLAG_HERB_NOTE_FOUND) else FLAG_HERB_NOTE_FOUND


## 缺东西就走到出口：给念头，不切关。两样都缺就一次说全，免得来回跑两趟。
## 对白正开着就不叠一句。
func _on_exit_blocked(_player: Node) -> void:
	if _dialogue == null or bool(_dialogue.call("is_showing")):
		return
	var reminders := PackedStringArray()
	if not StoryFlagManager.has_flag(FLAG_HERB_NOTE_FOUND):
		reminders.append(STATUE_REMINDER if StoryFlagManager.has_flag(FLAG_STATUES_AWAKE)
			else HERB_GARDEN_REMINDER)
	if not StoryFlagManager.has_flag(FLAG_BOX_FRAGMENT_TAKEN):
		reminders.append(FRAGMENT_REMINDER)
	_dialogue.call("show_text", "\n".join(reminders), null, SPEAKER_LINIANG)


func _apply_fragment() -> void:
	if _fragment == null:
		return
	var active := not StoryFlagManager.has_flag(FLAG_BOX_FRAGMENT_TAKEN)
	_fragment.visible = active
	# 可能从物理回调链里调用：监测状态只能 deferred 改。
	_fragment.set_deferred(&"monitoring", active)
	_fragment.set_deferred(&"monitorable", active)
	var collision := _fragment.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if collision != null:
		collision.set_deferred(&"disabled", not active)
