extends StoryDirector
## courtyard_02（里院）的剧情编排。目前是占位骨架，结构和 courtyard_01 一致。
##
## 因果链待叙事定稿。现在只做：进关自动存档、调查过的物件记 Flag，
## 以及路中间的第二块箱子碎片（位置是占位，终稿归用户）：按 E → 画中画 →
## 再按一下收进梦奁（`scenes/components/box_fragment_pickup.tscn`）。
## 不会漏：没捡到之前，去 c03 的出口不放行，只给一句念头。
##
## 药圃笔记（云岫的纸卷）藏在三尊石像中间那尊的暗格里：按 E → 画中画 → 点眉心 →
## 下巴滑开 → 点纸卷 → 对白放笔记、铺纸张图（`scenes/props/courtyard_02/statue_compartment.tscn`）。
## 纸张图两页，跟着对白翻：前两句配第一页（怀瑾……），第三句起换第二页（吾素爱……——云游）。
## 两页一直叠着铺：当前页在上，另一页压暗垫在后面露出边角，提示有两页；换页时响翻纸声。
## 下巴下滑的石头摩擦声在画中画场景里（`statue_compartment_view.tscn` 的 `ChinSlideSound`）。
## 署名“云游”是母亲的笔名（2026-12-21 定）。
## 读完笔记、字幕和纸张图收起的那一刻，三尊石像换成睁眼的（`Background/StatuesEyesOpen`
## 盖在中景上），玩家回到场景里才发现；读档按同一个 Flag 保持睁眼。

const FLAG_SCREEN_EXAMINED := &"courtyard_02.screen_examined"
## 已经从石像暗格里取出药圃笔记读过。读档时暗格保持打开。
const FLAG_HERB_NOTE_FOUND := &"courtyard_02.herb_note_found"
## 第二块箱子碎片已捡到。梦奁【箱子碎片】推进一阶。
const FLAG_BOX_FRAGMENT_TAKEN := &"courtyard_02.box_fragment_taken"
const MEMORY_TRUNK_FRAGMENT := &"travel_trunk_fragment"
const SPEAKER_LINIANG := "丽娘"
const FRAGMENT_TEXT := "脚下踢到一块木板。
铜包角，和前院墙下那块是同一只箱子上的。"
const FRAGMENT_THOUGHT := "又是一块……收起来吧。"
## 药圃笔记每一页从对白第几句（从 0 数）开始显示，和 `_paper_pages` 一一对应。
## 笔记原文在 `Props/StatueCompartment` 的 display_text 上，改句数时同步这里。
const HERB_NOTE_PAGE_START_LINES: Array[int] = [0, 2]
## 叠在后面那页纸的颜色（压暗一点，看得出是“下面还有一页”）。两页素材本来就一正一斜、
## 位置错开，后面那页会从前一页边上露出来，不另外挪位置。
const PAPER_BACK_PAGE_TINT := Color(0.6, 0.58, 0.56, 1.0)
## 没捡碎片就想去下一处庭院时的念头（占位）。
const FRAGMENT_REMINDER := "路边那块木板……还是带上吧。"

signal fragment_collected ## 第二块碎片收进梦奁、说明放完（测试钩子）

@export var dialogue_box_path: NodePath

## 药圃笔记这段对白放到第几句了（-1 = 没在放）。只给纸张图翻页用。
var _herb_note_line: int = -1
## 现在叠在最上面的是哪一页。
var _paper_page: int = 0

@onready var _courtyard: CourtyardLevel = get_node(level_path) as CourtyardLevel
@onready var _screen: Interactable = get_node_or_null(^"../Props/ScreenSpot")
@onready var _statue: Interactable = get_node_or_null(^"../Props/StatueCompartment") as Interactable
@onready var _statue_eyes_open: CanvasItem = get_node_or_null(^"../Background/StatuesEyesOpen") as CanvasItem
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
	if _screen != null:
		_screen.interacted.connect(_on_screen_examined)
	if _statue != null and _statue.has_signal(&"note_found"):
		_statue.connect(&"note_found", _on_herb_note_found)
	if _fragment != null and _fragment.has_signal(&"collected"):
		_fragment.connect(&"collected", _on_fragment_collected)
	if _exit != null:
		_exit.interaction_blocked.connect(_on_exit_blocked)


func _restore_story_state() -> void:
	_hide_paper_overlay()
	_apply_fragment()
	_apply_statue_compartment()


func _on_story_ready() -> void:
	if _courtyard != null:
		_courtyard.autosave()


func _on_screen_examined(_player: Node) -> void:
	if StoryFlagManager.has_flag(FLAG_SCREEN_EXAMINED):
		return
	StoryFlagManager.set_flag(FLAG_SCREEN_EXAMINED)
	# 占位接线，同 courtyard_01。剧情定稿后换成真正的 CG id。
	GalleryManager.unlock_cg(&"cg_placeholder_02")


## 石像暗格里的纸卷 = 药圃笔记。笔记文字由石像自己的 `text_requested` 送进对白框
## （紧接在本信号之后）；这里记 Flag，铺纸张图，并跟着对白一句句翻页；字幕关闭时
## 一并收起黑幕与纸张图，同时石像睁眼（见 `_on_herb_note_closed()`）。
## 石像睁眼**不在这里**做：纸张图底下的场景是半透明能看见的，要等它收起才换。
func _on_herb_note_found(_player: Node) -> void:
	StoryFlagManager.set_flag(FLAG_HERB_NOTE_FOUND)
	if _paper_overlay == null or _dialogue == null:
		_apply_statue_compartment()
		return
	_herb_note_line = -1
	_show_paper_page(0)
	_paper_overlay.visible = true
	if _dialogue.has_signal(&"line_shown") and not _dialogue.is_connected(&"line_shown", _on_herb_note_line):
		_dialogue.connect(&"line_shown", _on_herb_note_line)
	if _dialogue.has_signal(&"closed") and not _dialogue.is_connected(&"closed", _on_herb_note_closed):
		_dialogue.connect(&"closed", _on_herb_note_closed, CONNECT_ONE_SHOT)


## 笔记读完：收起纸张图，同一帧把石像换成睁眼的。
func _on_herb_note_closed() -> void:
	_hide_paper_overlay()
	_apply_statue_compartment()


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


## 读过笔记 = 暗格是开着的、三尊石像睁着眼。没读过不去合上暗格：这一局按过眉心
## 就让它保持打开。
func _apply_statue_compartment() -> void:
	var found := StoryFlagManager.has_flag(FLAG_HERB_NOTE_FOUND)
	if _statue != null and found:
		_statue.call("set_revealed", true)
	if _statue_eyes_open != null:
		_statue_eyes_open.visible = found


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


## 没捡碎片就走到出口：给一句念头，不切关。对白正开着就不叠一句。
func _on_exit_blocked(_player: Node) -> void:
	if _dialogue == null or bool(_dialogue.call("is_showing")):
		return
	_dialogue.call("show_text", FRAGMENT_REMINDER, null, SPEAKER_LINIANG)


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
