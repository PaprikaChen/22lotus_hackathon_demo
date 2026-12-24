extends StoryDirector
## courtyard_04 的剧情编排：首次靠近花圃时触发异香与短暂失焦，之后开放花圃调查。
##
## 开场醒来：从游廊追逐（hallway_chase）吓晕过来时，那边写下
## FLAG_WAKE_PENDING。进关时先黑屏，慢慢亮起，丽娘在开头左右张望几步，
## 再想起墙上那个影子（她以为是云游）。演完清掉 Flag 再存档，读档不会重演。

signal wake_finished ## 开场醒来演完、操作已交还（测试钩子）

const FLAG_SWEET_SCENT_ENCOUNTERED := &"courtyard_04.sweet_scent_encountered"
const DIZZY_LOCK := &"courtyard_04_dizzy"
const SPEAKER_LINIANG := "丽娘"
const FIRST_SCENT_TEXT := "那股异香再次飘来。"
const FLOWER_DIALOGUE := "住在这院里的人……每日都闻得到吗？"
const WINDOW_QUESTION := "这扇窗户破旧到摇摇欲坠。要翻窗户进去吗？"
const INTERIOR_01_SCENE := "res://scenes/levels/interior_01.tscn"

# --- 翻窗进主屋：黑幕渐进，黑着屏切到 interior_01（节奏占位，终稿归用户）---
## 交给 interior_01 的交接 Flag：那边进关先黑、再慢慢亮起。
## 与 interior_01_story_director.gd 的 FLAG_ENTER_FADE_PENDING 必须一致。
const FLAG_INTERIOR_ENTER_FADE := &"interior_01.enter_fade_pending"
const WINDOW_LOCK := &"courtyard_04_window"
const WINDOW_FADE_OUT_SECONDS: float = 0.8

# --- 开场醒来（从 hallway_chase 交接；文案与节奏占位，终稿归用户）---
## 与 hallway_chase.gd 的 FLAG_WAKE_PENDING 必须一致。
const FLAG_WAKE_PENDING := &"courtyard_04.wake_after_hallway_chase"
const WAKE_LOCK := &"courtyard_04_wake"
const WAKE_LINE := "方才，是云游的影子吗？"
## 黑屏停留 → 慢慢亮起。
const WAKE_HOLD_SECONDS: float = 1.0
const WAKE_FADE_IN_SECONDS: float = 1.2
## 张望的每一步：[朝向 -1/1, 走速比例（0 = 原地转身）, 持续秒]。
const WAKE_LOOK_STEPS := [
	[1, 0.0, 0.7],   # 醒来愣一下
	[-1, 0.0, 0.5],  # 转向左
	[-1, 0.3, 0.6],  # 往左挪几步
	[1, 0.0, 0.6],   # 转回右
	[1, 0.3, 0.5],   # 往右挪几步
	[-1, 0.0, 0.6],  # 再回头看一眼
]
const LookAround := preload("res://scripts/narrative/look_around_sequence.gd")

@onready var _courtyard: CourtyardLevel = get_node(level_path) as CourtyardLevel
@onready var _player: Player = get_node_or_null(^"../Player") as Player
@onready var _dialogue: Node = get_node_or_null(^"../DialogueBox")
@onready var _scent_trigger: Area2D = get_node_or_null(^"../Props/SweetScentTrigger") as Area2D
@onready var _flower_investigation: Interactable = \
	get_node_or_null(^"../Props/FlowerInvestigation") as Interactable
@onready var _broken_window: Interactable = \
	get_node_or_null(^"../Props/BrokenWindowInvestigation") as Interactable
@onready var _focus_blur: FocusBlur = get_node_or_null(^"../FocusBlur") as FocusBlur
@onready var _fade = get_node_or_null(^"../ScreenFade")

var _investigation_followup_pending: bool = false
var _window_choice_pending: bool = false


func _connect_actors() -> void:
	if _scent_trigger != null:
		_scent_trigger.body_entered.connect(_on_scent_trigger_entered)
	if _flower_investigation != null:
		_flower_investigation.interacted.connect(_on_flower_investigated)
	if _broken_window != null:
		_broken_window.interacted.connect(_on_broken_window_investigated)


func _restore_story_state() -> void:
	_apply_scent_encounter()
	# 第一帧就要是黑的，不然切过来会先闪一下庭院。
	if StoryFlagManager.has_flag(FLAG_WAKE_PENDING) and _fade != null:
		_fade.set_opaque(true)


func _on_story_ready() -> void:
	if StoryFlagManager.has_flag(FLAG_WAKE_PENDING):
		_play_wake()
		return
	if _courtyard != null:
		_courtyard.autosave()


## 开场醒来：黑屏 → 亮起 → 张望 → 丽娘的念头。全程锁输入，
## 先开对话框（它自己持锁）再还这里的锁，中间不留可操作的空隙。
func _play_wake() -> void:
	if _player != null:
		_player.lock_input(WAKE_LOCK)
	await get_tree().create_timer(WAKE_HOLD_SECONDS, true, false, true).timeout
	if _fade != null:
		await _fade.fade_in(WAKE_FADE_IN_SECONDS)
	await LookAround.play(_player, WAKE_LOOK_STEPS, get_tree())
	StoryFlagManager.clear_flag(FLAG_WAKE_PENDING)
	if _courtyard != null:
		_courtyard.autosave()
	if _dialogue != null:
		_dialogue.call("show_text", WAKE_LINE, null, SPEAKER_LINIANG)
	if _player != null:
		_player.unlock_input(WAKE_LOCK)
	wake_finished.emit()


func _on_scent_trigger_entered(body: Node2D) -> void:
	if body is not Player or StoryFlagManager.has_flag(FLAG_SWEET_SCENT_ENCOUNTERED):
		return
	StoryFlagManager.set_flag(FLAG_SWEET_SCENT_ENCOUNTERED)
	_apply_scent_encounter()
	_run_scent_encounter(body as Player)


func _run_scent_encounter(player: Player) -> void:
	await _show_text_and_wait(FIRST_SCENT_TEXT)
	if player != null:
		player.begin_interaction(DIZZY_LOCK)
	if _focus_blur != null:
		await _focus_blur.pulse()
	if player != null:
		player.end_interaction(DIZZY_LOCK)
	if _courtyard != null:
		_courtyard.autosave()


func _on_flower_investigated(_player_node: Node) -> void:
	# TextInteractable 已经先让关卡打开了解释字幕；这里只编排字幕关闭后的对白。
	if _investigation_followup_pending or _dialogue == null:
		return
	_investigation_followup_pending = true
	await Signal(_dialogue, &"closed")
	_investigation_followup_pending = false
	_dialogue.call("show_text", FLOWER_DIALOGUE, null, SPEAKER_LINIANG)


func _on_broken_window_investigated(_player_node: Node) -> void:
	if _window_choice_pending or _dialogue == null or not _dialogue.has_method("ask"):
		return
	_window_choice_pending = true
	var choice: int = int(await _dialogue.call(
		"ask",
		WINDOW_QUESTION,
		PackedStringArray(["是", "否"])))
	if choice != 0 or _courtyard == null:
		_window_choice_pending = false
		return
	# 选了“是”：闸门不再打开，黑幕期间窗户也不会再问第二次。
	_climb_in_through_window()


## 翻窗：锁输入 → 慢慢黑下去 → 写交接 Flag → 黑着屏切到主屋。
## Flag 写在 go_to_next_level 之前，离关存档会带上它，读档进主屋同样先黑再亮。
## 不还输入锁：场景马上就换了（与 hallway_chase 的昏倒离关同一做法）。
func _climb_in_through_window() -> void:
	if _player != null:
		_player.lock_input(WINDOW_LOCK)
		_player.velocity = Vector2.ZERO
	if _fade != null:
		await _fade.fade_out(WINDOW_FADE_OUT_SECONDS)
	StoryFlagManager.set_flag(FLAG_INTERIOR_ENTER_FADE)
	_courtyard.go_to_next_level(INTERIOR_01_SCENE)


func _apply_scent_encounter() -> void:
	var encountered := StoryFlagManager.has_flag(FLAG_SWEET_SCENT_ENCOUNTERED)
	_set_area_active(_scent_trigger, not encountered)
	_set_area_active(_flower_investigation, encountered)
	if encountered:
		_refresh_flower_target_after_physics()
	if not encountered and _focus_blur != null:
		_focus_blur.reset()


func _refresh_flower_target_after_physics() -> void:
	# 碰撞启用是 deferred 的，等下一物理帧后再补登记；否则玩家已经站在范围内时
	# InteractionDetector 收不到 area_entered，EyeAnchor 对应的眼睛 UI 不会出现。
	await get_tree().physics_frame
	await get_tree().physics_frame
	if _player == null:
		return
	var detector := _player.get_node_or_null(^"InteractionDetector") as InteractionDetector
	if detector != null:
		detector.refresh_overlaps()


func _set_area_active(area: Area2D, active: bool) -> void:
	if area == null:
		return
	area.visible = active
	# 这个函数会从 body_entered 回调里调用；Godot 禁止在 in/out 信号处理中
	# 立即改监测状态，因此三项碰撞状态统一 deferred。
	area.set_deferred(&"monitoring", active)
	area.set_deferred(&"monitorable", active)
	var collision := area.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if collision != null:
		collision.set_deferred(&"disabled", not active)


func _show_text_and_wait(text: String) -> void:
	if _dialogue == null or not _dialogue.has_method("show_text"):
		return
	_dialogue.call("show_text", text)
	await Signal(_dialogue, &"closed")
