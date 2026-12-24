extends ColorRect
## 能从一角撕下来的纸签：按住往里拖，纸跟着鼠标掀起来；没撕过头就松手会贴回去，
## 撕过头就整张揭下来飘走。画面在 paper_peel.gdshader，底下露出什么由场景摆。
##
## 只管这张纸和鼠标，能不能撕由外面开关 `active`（sealed_packet_view.gd）。
## 长度单位除特别说明都是纸签图的像素，和着色器一致。
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

signal torn ## 撕过头、整张离开的那一下
signal peeled ## 飘走了，底下全露出来

## 图上四个角，第一个是能掀的那个角、第三个是它的对角。
@export var corners: PackedVector2Array = [Vector2(462, 30), Vector2(47, 7), Vector2(7, 176), Vector2(437, 210)]
## 折线走过整张纸的多少就算撕下来了。
@export_range(0.1, 0.9, 0.01) var tear_at: float = 0.42
## 掀的方向可以偏离对角线多少度。
@export_range(0.0, 80.0, 1.0, "degrees") var max_swing: float = 45.0
@export_group("Idle")
## 没碰它的时候，隔一阵翘角自己动一下；鼠标移上来就一直翘着。
@export var idle_period: float = 2.6
@export var idle_pull: float = 34.0
@export var hover_pull: float = 48.0
@export_group("Fly Off")
@export var fly_seconds: float = 0.7
## 揭下来之后飘多远（屏幕像素）、转多少。
@export var fly_offset: Vector2 = Vector2(-70, 60)
@export_range(-90.0, 90.0, 1.0, "radians_as_degrees") var fly_turn: float = deg_to_rad(-9.0)

var active: bool = false: set = _set_active

var _pull: float = 0.0
var _inward: Vector2 = Vector2.LEFT
var _grabbed: bool = false
var _hovered: bool = false
var _gone: bool = false
var _grab_from: Vector2 = Vector2.ZERO
var _drag: Vector2 = Vector2.ZERO
var _idle_time: float = 0.0
var _rest_position: Vector2 = Vector2.ZERO
var _fly: Tween = null

@onready var _paper := material as ShaderMaterial
@onready var _px_per_unit: float = size.x / (_paper.get_shader_parameter(&"quad_size") as Vector2).x


func _ready() -> void:
	_rest_position = position
	mouse_entered.connect(func() -> void: _hovered = true)
	mouse_exited.connect(func() -> void: _hovered = false)
	_paper.set_shader_parameter(&"corner", corners[0])
	reset(false)


## 贴好（false）或者已经撕掉（true）的样子。
func reset(gone: bool) -> void:
	if _fly != null and _fly.is_valid():
		_fly.kill()
	_gone = gone
	_grabbed = false
	visible = not gone
	position = _rest_position
	rotation = 0.0
	modulate.a = 1.0
	_idle_time = 0.0
	_inward = _diagonal()
	_apply(0.0)


func is_gone() -> bool:
	return _gone


func is_grabbed() -> bool:
	return _grabbed


## 折线走过了整张纸的多少（0 = 平贴）。
func get_progress() -> float:
	return _pull * 0.5 / _extent()


## 只有纸签本身接鼠标，画布多出来的一圈不挡后面。
func _has_point(point: Vector2) -> bool:
	if not active or _gone:
		return false
	var at := point / _px_per_unit - (_paper.get_shader_parameter(&"art_origin") as Vector2)
	return _grabbed or Rect2(Vector2.ZERO, _paper.get_shader_parameter(&"art_size")).has_point(at)


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_grabbed = button.pressed and active and not _gone
		_grab_from = button.position
		_drag = Vector2.ZERO
	elif event is InputEventMouseMotion and _grabbed:
		accept_event()
		_drag = ((event as InputEventMouseMotion).position - _grab_from) / _px_per_unit


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_grabbed = false


func _process(delta: float) -> void:
	if _gone:
		return
	var goal := 0.0
	var speed := 9.0
	if _grabbed:
		# 往哪边拖都会掀起来，只是逆着纸的方向更费劲。
		_inward = _inward.slerp(_swing(_drag), 1.0 - exp(-14.0 * delta)).normalized()
		goal = maxf(_drag.dot(_inward), _drag.length() * 0.6)
		goal = maxf(goal, hover_pull)
		speed = 20.0
	elif active and _hovered:
		goal = hover_pull
	elif active:
		_idle_time += delta
		goal = idle_pull * pow(maxf(sin(_idle_time / idle_period * TAU), 0.0), 2.0)
	_apply(lerpf(_pull, goal, 1.0 - exp(-speed * delta)))
	if _grabbed and get_progress() >= tear_at:
		_tear()


func _tear() -> void:
	_gone = true
	_grabbed = false
	torn.emit()
	_fly = create_tween().set_parallel()
	_fly.tween_method(_apply, _pull, 2.0 * _extent(), fly_seconds) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fly.tween_property(self, ^"position", _rest_position + fly_offset, fly_seconds) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_fly.tween_property(self, ^"rotation", fly_turn, fly_seconds) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_fly.tween_property(self, ^"modulate:a", 0.0, fly_seconds * 0.55).set_delay(fly_seconds * 0.45)
	await _fly.finished
	hide()
	peeled.emit()


func _set_active(value: bool) -> void:
	active = value
	if not value:
		_grabbed = false
		_hovered = false


func _apply(pull: float) -> void:
	_pull = pull
	_paper.set_shader_parameter(&"pull", pull)
	_paper.set_shader_parameter(&"inward", _inward)


func _diagonal() -> Vector2:
	return (corners[2] - corners[0]).normalized()


## 拖的方向，限制在对角线两侧 max_swing 以内；刚拖一点点时不跟着手抖乱转。
func _swing(drag: Vector2) -> Vector2:
	var limit := deg_to_rad(max_swing)
	var angle := _diagonal().angle_to(_diagonal() * 24.0 + drag)
	return _diagonal().rotated(clampf(angle, -limit, limit))


## 沿现在的掀纸方向，从翘角到最远那个角有多长。
func _extent() -> float:
	var longest := 1.0
	for at: Vector2 in corners:
		longest = maxf(longest, (at - corners[0]).dot(_inward))
	return longest
