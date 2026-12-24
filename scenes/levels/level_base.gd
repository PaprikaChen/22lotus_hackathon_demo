class_name LevelBase
extends Node2D
## Lightweight common level lifecycle. New levels and test rooms extend this;
## existing scenes (TestLevel, dream_platforming_test) are NOT forced to
## migrate — they keep working as-is and can adopt LevelBase later.
##
## On _ready it: hard-resets DreamGap (no ACTIVE state may leak across a
## scene change or load), clears session story flags, places the player
## (saved position if the active save points at this scene, otherwise the
## spawn marker) and clears any stale input locks.

signal level_started
signal level_completed

const PAUSE_MENU_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")
const CONTROL_HINT_SCENE: PackedScene = preload("res://scenes/ui/control_hint.tscn")
const MEMORY_BOX_SCENE: PackedScene = preload("res://scenes/ui/memory_box_ui.tscn")
const MEMORY_TOAST_SCENE: PackedScene = preload("res://scenes/ui/memory_toast.tscn")

## Stable id for save/progress purposes. Persisted ids must never be renamed.
@export var level_id: StringName = &""

## How the player moves in this level. Movement style is level configuration:
## the level declares it here and the player is told on load. Default keeps
## every existing level side-scrolling.
@export var movement_mode: MovementMode.Mode = MovementMode.Mode.SIDE_SCROLL

## 本关是否允许跳跃。和 movement_mode 一样属于关卡配置，由关卡声明、进关时
## 下发给玩家。默认 true，所有既有关卡行为不变。
@export var player_can_jump: bool = true

## 本关是否播放丽娘的脚步声。和 player_can_jump 一样属于关卡配置。
## 默认 true；丽娘不是"走"在地上的关卡（例如 interior_02 站在船上）设 false。
@export var player_footsteps: bool = true

## 左上角那行操作提示。留空 = 用 control_hint.tscn 里的默认文字；
## 本关多了能用的键（例如 hallway_chase 的跳跃、神之力）就在这里写整行。
@export var control_hint_text: String = ""

## The player node in this level (optional — UI-only scenes leave it unset).
@export var player_path: NodePath

## Marker2D giving the default spawn. Unset = keep the player where the
## scene placed it.
@export var spawn_point_path: NodePath

var _player: Node2D = null
var _pause_menu: PauseMenu = null
var _control_hint: CanvasLayer = null


func _ready() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.clear_session()
	_player = get_node_or_null(player_path) as Node2D
	_apply_movement_mode()
	_apply_player_abilities()
	_place_player()
	_install_pause_menu()
	_install_control_hint()
	_install_memory_ui()
	on_level_started()
	level_started.emit()


# --- Hooks for subclasses -----------------------------------------------------

func on_level_started() -> void:
	pass


func on_level_completed() -> void:
	pass


func get_default_spawn_position() -> Vector2:
	var marker := get_node_or_null(spawn_point_path) as Node2D
	if marker != null:
		return marker.global_position
	if _player != null:
		return _player.global_position
	return Vector2.ZERO


# --- Public API ----------------------------------------------------------------

func complete_level() -> void:
	on_level_completed()
	level_completed.emit()


# --- Internal -------------------------------------------------------------------

## Told once per level load, before placement, so the body is already in the
## right mode when the spawn position is applied.
func _apply_movement_mode() -> void:
	if _player != null and _player.has_method("set_movement_mode"):
		_player.set_movement_mode(movement_mode)


## 关卡能力开关。与 _apply_movement_mode() 并列，不改它的签名。
func _apply_player_abilities() -> void:
	if _player != null and &"jump_enabled" in _player:
		_player.jump_enabled = player_can_jump
	if _player != null and _player.has_method("set_footsteps_enabled"):
		_player.set_footsteps_enabled(player_footsteps)


func _place_player() -> void:
	if _player == null:
		return
	var pos := get_default_spawn_position()
	# Restore the saved position only when the active save was made in THIS
	# scene; otherwise the level's own spawn wins. A brand-new save names this
	# scene too but carries no real coordinates yet (use_level_spawn), so it
	# must fall through to the spawn marker as well.
	var save := SaveManager.current_save
	if not save.is_empty() \
			and String(save.get("current_scene", "")) == scene_file_path \
			and not bool(save.get("use_level_spawn", false)):
		pos = Vector2(
			float(save.get("player_position_x", pos.x)),
			float(save.get("player_position_y", pos.y)),
		)
	_player.global_position = pos
	if _player.has_method("set_spawn_point"):
		_player.set_spawn_point(pos)
	# Input must never arrive dead from an interrupted lock in a previous scene.
	if _player.has_method("clear_input_locks"):
		_player.clear_input_locks()


## 只给作为当前场景运行的正式关卡挂暂停菜单。测试常把关卡当作子场景
## 实例化，那里不应额外生成全屏 UI 或接管 Esc。
func _install_pause_menu() -> void:
	if get_tree().current_scene != self:
		return
	_pause_menu = PAUSE_MENU_SCENE.instantiate() as PauseMenu
	if _pause_menu == null:
		push_error("LevelBase: 无法实例化暂停菜单。")
		return
	_pause_menu.set_player(_player)
	add_child(_pause_menu)


## 与暂停菜单遵循同一安装边界：只显示在作为 current_scene 运行的关卡中，
## 测试把关卡实例化为子节点时不重复添加操作提示。
func _install_control_hint() -> void:
	if get_tree().current_scene != self:
		return
	_control_hint = CONTROL_HINT_SCENE.instantiate() as CanvasLayer
	if _control_hint == null:
		push_error("LevelBase: 无法实例化操作提示。")
		return
	if not control_hint_text.is_empty():
		(_control_hint.get_node(^"Root/Label") as Label).text = control_hint_text
	add_child(_control_hint)


## 与暂停菜单共用关卡生命周期。已有界面的测试房保留自己的实例。
func _install_memory_ui() -> void:
	if get_tree().current_scene != self or _player == null:
		return
	if not has_node("MemoryBoxUI"):
		var memory_box := MEMORY_BOX_SCENE.instantiate()
		memory_box.set_player(_player)
		add_child(memory_box)
	if not has_node("MemoryToast"):
		add_child(MEMORY_TOAST_SCENE.instantiate())
