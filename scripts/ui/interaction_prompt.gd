class_name InteractionPrompt
extends Control
## Screen-space presentation for the player's currently selected Interactable.
## It only listens to InteractionDetector; target selection and the E-key
## interaction flow remain owned by the existing detector/component pair.
##
## 目标的当前内容已经看过（Interactable.InspectState.SEEN）时眼睛变淡、停止呼吸；
## 没看过 / 有新内容（UPDATED）照常呼吸。只改 Eye 自己的 modulate，
## 根节点 modulate 留给 Director 藏提示用。

@export var player_path: NodePath
@export var eye_pulse_speed: float = 2.4
## 看过之后眼睛的透明度（不呼吸，恒定）。呼吸时在 0.44–1.0 之间。
@export_range(0.0, 1.0, 0.01) var seen_alpha: float = 0.35
## 看过 ⇄ 有新内容 之间过渡的快慢：每秒走完的比例（4 = 0.25 秒）。
## 切换目标时直接到位，不过渡。
@export var seen_fade_speed: float = 4.0

@onready var _eye: TextureRect = $Eye

var _detector: InteractionDetector = null
var _target: Interactable = null
var _pulse_time: float = 0.0
## 0 = 照常呼吸，1 = 完全变淡。
var _seen_weight: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var player := get_node_or_null(player_path)
	if player != null:
		_detector = player.get_node_or_null("InteractionDetector") as InteractionDetector
	if _detector != null:
		_detector.target_changed.connect(_on_target_changed)
		_on_target_changed(_detector.get_current_target())


func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		visible = false
		return
	visible = true
	# EyeAnchor is a visible Marker2D child artists can directly move in the
	# editor. Older/future props without one safely fall back to their origin.
	var anchor := _target.get_node_or_null("EyeAnchor") as Marker2D
	var canvas_position := anchor.get_global_transform_with_canvas().origin if anchor != null else _target.get_global_transform_with_canvas().origin
	_eye.position = canvas_position - Vector2(22.0, 22.0)
	_pulse_time += delta * eye_pulse_speed
	var seen_goal := 1.0 if _is_target_seen() else 0.0
	_seen_weight = move_toward(_seen_weight, seen_goal, delta * seen_fade_speed)
	var pulse_alpha := 0.72 + sin(_pulse_time) * 0.28
	_eye.modulate = Color(1.0, 0.92, 1.0, lerpf(pulse_alpha, seen_alpha, _seen_weight))


func _on_target_changed(target: Interactable) -> void:
	_target = target
	visible = _target != null
	_seen_weight = 1.0 if _is_target_seen() else 0.0


func _is_target_seen() -> bool:
	return is_instance_valid(_target) and _target.get_inspect_state() == Interactable.InspectState.SEEN
