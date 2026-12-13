extends StoryDirector
## courtyard_02（里院）的剧情编排。目前是占位骨架，结构和 courtyard_01 一致。
##
## 因果链待叙事定稿。现在只做：进关自动存档、调查过的物件记 Flag，
## 以及路中间的第二块箱子碎片（走过即捡到，不会漏；位置是占位，终稿归用户）。

const FLAG_SCREEN_EXAMINED := &"courtyard_02.screen_examined"
## 第二块箱子碎片已捡到。梦奁【箱子碎片】推进一阶。
const FLAG_BOX_FRAGMENT_TAKEN := &"courtyard_02.box_fragment_taken"
const MEMORY_TRUNK_FRAGMENT := &"travel_trunk_fragment"
const SPEAKER_LINIANG := "丽娘"
const FRAGMENT_TEXT := "脚下踢到一块木板。
铜包角，和前院墙下那块是同一只箱子上的。"
const FRAGMENT_THOUGHT := "又是一块……收起来吧。"

@export var dialogue_box_path: NodePath

@onready var _courtyard: CourtyardLevel = get_node(level_path) as CourtyardLevel
@onready var _screen: Interactable = get_node_or_null(^"../Props/ScreenSpot")
@onready var _flower_side: Interactable = get_node_or_null(^"../Props/notebook")
@onready var _dialogue: Node = get_node_or_null(dialogue_box_path)
@onready var _paper_overlay: Control = get_node_or_null(^"../PaperOverlay/Root") as Control
@onready var _fragment: Area2D = get_node_or_null(^"../Props/BoxFragment") as Area2D


func _connect_actors() -> void:
	if _screen != null:
		_screen.interacted.connect(_on_screen_examined)
	if _flower_side != null:
		_flower_side.interacted.connect(_on_flower_side_examined)
	if _fragment != null:
		_fragment.body_entered.connect(_on_fragment_reached)


func _restore_story_state() -> void:
	_hide_paper_overlay()
	_apply_fragment()


func _on_story_ready() -> void:
	if _courtyard != null:
		_courtyard.autosave()


func _on_screen_examined(_player: Node) -> void:
	if StoryFlagManager.has_flag(FLAG_SCREEN_EXAMINED):
		return
	StoryFlagManager.set_flag(FLAG_SCREEN_EXAMINED)
	# 占位接线，同 courtyard_01。剧情定稿后换成真正的 CG id。
	GalleryManager.unlock_cg(&"cg_placeholder_02")


## 花旁纸片沿用香炉的图示流程：字幕关闭时一并收起黑幕与图片。
func _on_flower_side_examined(_player: Node) -> void:
	if _paper_overlay == null:
		return
	_paper_overlay.visible = true
	if _dialogue != null and _dialogue.has_signal(&"closed"):
		_dialogue.connect(&"closed", _hide_paper_overlay, CONNECT_ONE_SHOT)


func _hide_paper_overlay() -> void:
	if _paper_overlay != null:
		_paper_overlay.visible = false


func _on_fragment_reached(body: Node2D) -> void:
	if body is not Player or StoryFlagManager.has_flag(FLAG_BOX_FRAGMENT_TAKEN):
		return
	StoryFlagManager.set_flag(FLAG_BOX_FRAGMENT_TAKEN)
	MemoryManager.advance_memory(MEMORY_TRUNK_FRAGMENT)
	_apply_fragment()
	if _dialogue == null:
		return
	_dialogue.call("show_text", FRAGMENT_TEXT)
	await Signal(_dialogue, &"closed")
	_dialogue.call("show_text", FRAGMENT_THOUGHT, null, SPEAKER_LINIANG)
	if _courtyard != null:
		_courtyard.autosave()


func _apply_fragment() -> void:
	if _fragment == null:
		return
	var taken := StoryFlagManager.has_flag(FLAG_BOX_FRAGMENT_TAKEN)
	_fragment.visible = not taken
	# 会从 body_entered 回调里调用：监测状态只能 deferred 改。
	_fragment.set_deferred(&"monitoring", not taken)
