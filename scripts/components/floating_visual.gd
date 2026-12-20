class_name FloatingVisual
extends Node2D
## 纯表现层的漂浮组件：上下漂浮，可选再叠一层左右漂移（`drift_amplitude`），
## 还可以整体匀速平移并循环（`scroll_speed` + `scroll_wrap`，比如一朵云一直往左飘，
## 飘出画面后从另一头再进来）。
## 只偏移自身位置，不参与交互、碰撞或剧情状态。

@export_range(0.0, 32.0, 0.1, "suffix:px") var amplitude: float = 4.0
@export_range(0.1, 20.0, 0.1, "suffix:s") var cycle_seconds: float = 2.8
## 以弧度设置初始相位；PI 从原位先向上，0 从原位先向下。
@export var phase: float = 0.0

@export_group("Horizontal Drift")
## 左右漂移幅度（父空间 px）。0 = 只上下漂浮（默认，旧行为不变）。
@export_range(0.0, 400.0, 0.5, "suffix:px") var drift_amplitude: float = 0.0
## 左右漂移一个来回的秒数，和上下漂浮各自独立，错开才不像在画圆。
@export_range(0.1, 120.0, 0.1, "suffix:s") var drift_cycle_seconds: float = 24.0
## 左右漂移的初始相位（弧度）。
@export var drift_phase: float = 0.0

@export_group("Loop Scroll")
## 匀速平移速度（父空间 px/s，负数向左）。0 = 不平移（默认，旧行为不变）。
@export var scroll_speed: float = 0.0
## 循环范围（父空间 x：min, max）。中心位置越过 min 就从 max 接着进来（向右平移反之）。
## 把两端放在画面外、隔开一整个节点宽，跳回去时就看不见。max <= min 时只平移不循环。
@export var scroll_wrap: Vector2 = Vector2.ZERO

var _base_position: Vector2
var _elapsed: float = 0.0


func _ready() -> void:
	_base_position = position


func _process(delta: float) -> void:
	_elapsed += delta
	if scroll_speed != 0.0:
		_base_position.x += scroll_speed * delta
		var span := scroll_wrap.y - scroll_wrap.x
		if span > 0.0:
			if _base_position.x < scroll_wrap.x:
				_base_position.x += span * ceilf((scroll_wrap.x - _base_position.x) / span)
			elif _base_position.x > scroll_wrap.y:
				_base_position.x -= span * ceilf((_base_position.x - scroll_wrap.y) / span)
	var angular_speed: float = TAU / maxf(cycle_seconds, 0.1)
	var drift_x := 0.0
	if drift_amplitude > 0.0:
		drift_x = sin(_elapsed * TAU / maxf(drift_cycle_seconds, 0.1) + drift_phase) * drift_amplitude
	position = _base_position + Vector2(drift_x, sin(_elapsed * angular_speed + phase) * amplitude)


## 漂浮的中心位置（场景里摆的位置；开了平移时是它此刻平移到的位置）。
func get_base_position() -> Vector2:
	return _base_position


## 把漂浮中心挪到别处（比如测试 / 截图时直接跳到循环的一端）；漂浮相位不变。
func set_base_position(value: Vector2) -> void:
	_base_position = value
