extends StoryDirector
## courtyard_02（里院）的剧情编排。目前是占位骨架，结构和 courtyard_01 一致。
##
## 因果链待叙事定稿。现在只做：进关自动存档、调查过的物件记 Flag，
## 以及路中间的第二块箱子碎片（位置是占位，终稿归用户）：按 E → 画中画 →
## 再按一下收进梦奁（`scenes/components/box_fragment_pickup.tscn`）。
## 不会漏：没捡到之前，去 c03 的出口不放行，只给一句念头。
##
## 药圃笔记（云岫的纸卷）藏在三尊石像中间那尊的暗格里：按 E → 画中画 → 点眉心 →
## 下巴滑走 → 点纸卷 → 对白放笔记、铺纸张图（`scenes/props/courtyard_02/statue_compartment.tscn`）。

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
## 没捡碎片就想去下一处庭院时的念头（占位）。
const FRAGMENT_REMINDER := "路边那块木板……还是带上吧。"

signal fragment_collected ## 第二块碎片收进梦奁、说明放完（测试钩子）

@export var dialogue_box_path: NodePath

@onready var _courtyard: CourtyardLevel = get_node(level_path) as CourtyardLevel
@onready var _screen: Interactable = get_node_or_null(^"../Props/ScreenSpot")
@onready var _statue: Interactable = get_node_or_null(^"../Props/StatueCompartment") as Interactable
@onready var _dialogue: Node = get_node_or_null(dialogue_box_path)
@onready var _paper_overlay: Control = get_node_or_null(^"../PaperOverlay/Root") as Control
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


## 石像暗格里的纸卷 = 药圃笔记。笔记文字由石像自己的 `text_requested` 送进对白框；
## 这里记 Flag，并沿用香炉的图示流程：字幕关闭时一并收起黑幕与纸张图。
func _on_herb_note_found(_player: Node) -> void:
	StoryFlagManager.set_flag(FLAG_HERB_NOTE_FOUND)
	_apply_statue_compartment()
	if _paper_overlay == null:
		return
	_paper_overlay.visible = true
	if _dialogue != null and _dialogue.has_signal(&"closed") \
			and not _dialogue.is_connected(&"closed", _hide_paper_overlay):
		_dialogue.connect(&"closed", _hide_paper_overlay, CONNECT_ONE_SHOT)


## 读过笔记 = 暗格是开着的。没读过不去合上：这一局按过眉心就让它保持打开。
func _apply_statue_compartment() -> void:
	if _statue != null and StoryFlagManager.has_flag(FLAG_HERB_NOTE_FOUND):
		_statue.call("set_revealed", true)


func _hide_paper_overlay() -> void:
	if _paper_overlay != null:
		_paper_overlay.visible = false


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
