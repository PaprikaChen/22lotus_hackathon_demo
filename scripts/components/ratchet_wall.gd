class_name RatchetWall
extends StaticBody2D
## 「只能往前、不能回头」的棘轮墙（横版，只向右推进）。
##
## 武装后，一面真实的碰撞墙贴在玩家身后、只随玩家往右推进、从不后退。
## 和 BacktrackTrap / PassageGate 一样用真实 StaticBody2D 挡路，不每帧改玩家坐标。
##
## 玩家在武装状态下按下 `move_left`（手动上升沿，见 AGENTS §2 输入约定）
## 发 `backtrack_attempted(count)`。提示文字、"幕后的手"之类的后果全部由
## 关卡决定，本节点只负责挡和报。
##
## 碰撞形状：用子节点 CollisionShape2D（RectangleShape2D，建议很高）；
## 墙的右侧面对齐玩家走到过的最右位置的身后。

signal backtrack_attempted(count: int)

@export var player_path: NodePath
@export var armed: bool = false: set = set_armed
## 墙右侧面与玩家碰撞体左缘之间留的缝。
@export var gap: float = 2.0

var _player: Player = null
var _shape: CollisionShape2D = null
var _max_x: float = -INF
var _left_was_pressed: bool = false
var _attempts: int = 0


func _ready() -> void:
	_player = get_node_or_null(player_path) as Player
	for child: Node in get_children():
		if child is CollisionShape2D:
			_shape = child as CollisionShape2D
			break
	if _player == null or _shape == null:
		push_warning("RatchetWall: 缺少 Player 或 CollisionShape2D。")
		set_physics_process(false)
	_apply_armed()


func set_armed(value: bool) -> void:
	armed = value
	reset_progress()
	_apply_armed()


## 玩家被传送（换幕、重生）后调用：墙从玩家当前位置重新开始推进。
func reset_progress() -> void:
	_max_x = _player.global_position.x if _player != null else -INF
	_left_was_pressed = Input.is_action_pressed(&"move_left")
	_follow()


func get_attempt_count() -> int:
	return _attempts


func _physics_process(_delta: float) -> void:
	if _player == null:
		return
	_max_x = maxf(_max_x, _player.global_position.x)
	_follow()
	var pressed: bool = Input.is_action_pressed(&"move_left")
	if armed and pressed and not _left_was_pressed and not _player.is_input_locked():
		_attempts += 1
		backtrack_attempted.emit(_attempts)
	_left_was_pressed = pressed


func _follow() -> void:
	if _player == null or _shape == null or _max_x == -INF:
		return
	var rect: RectangleShape2D = _shape.shape as RectangleShape2D
	var half_wall: float = rect.size.x * 0.5 if rect != null else 0.0
	var half_body: float = _player.get_body_half_extents().x
	global_position.x = _max_x - half_body - gap - half_wall - _shape.position.x
	global_position.y = _player.global_position.y


func _apply_armed() -> void:
	if _shape != null:
		_shape.set_deferred(&"disabled", not armed)
