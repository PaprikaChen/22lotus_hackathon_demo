extends Control
## 拼箱子用的“旋转球”（灰盒）：屏幕角上的一个球 + 四个 90° 小箭头。
##
## · 在球上拖：横拖 = 绕竖轴转、竖拖 = 绕横轴转（拖起来以后锁定一轴），
##   球上的经纬线跟着实时转，松手由外壳吸附到最近的 90°。
## · 点四周的箭头：直接转 90°。
## 本控件只发信号，不认识木块；没有选中木块时变暗、不响应。

signal live(horizontal: bool, pixels: float)
signal released(horizontal: bool, pixels: float)
signal stepped(horizontal: bool, turns: int)

const RADIUS := 64.0
const ARROW_GAP := 22.0
const ARROW_SIZE := 13.0
const LOCK_PIXELS := 5.0
## 和外壳的“每像素弧度”保持一致，球上的转动才对得上木块。
var radians_per_pixel: float = 0.012
## 关掉就不画、不响应四周的 90° 箭头（只能拖球）。
var show_arrows: bool = true
## 关掉就只能横拖（只绕竖轴转）。
var vertical_enabled: bool = true
var enabled: bool = false:
	set(value):
		enabled = value
		queue_redraw()

var _dragging: bool = false
var _accum: Vector2 = Vector2.ZERO
var _locked: bool = false
var _horizontal: bool = true
var _hover_arrow: int = -1
var _spin_angle: float = 0.0
var _spin_horizontal: bool = true
var _spin_tween: Tween = null


func _ready() -> void:
	var side := (RADIUS + ARROW_GAP + ARROW_SIZE) * 2.0 + 8.0
	custom_minimum_size = Vector2(side, side)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP


func _center() -> Vector2:
	return size * 0.5


## 四个箭头：0 右、1 左、2 下、3 上 → (横?, 圈数)。
func _arrow_dirs() -> Array:
	return [
		[Vector2.RIGHT, true, 1], [Vector2.LEFT, true, -1],
		[Vector2.DOWN, false, 1], [Vector2.UP, false, -1],
	]


func _arrow_at(p: Vector2) -> int:
	if not show_arrows:
		return -1
	var dirs := _arrow_dirs()
	for i in dirs.size():
		var tip: Vector2 = _center() + dirs[i][0] * (RADIUS + ARROW_GAP)
		if p.distance_to(tip) < ARROW_SIZE + 6.0:
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if not enabled:
			return
		if button.pressed:
			var arrow := _arrow_at(button.position)
			if arrow >= 0:
				var d: Array = _arrow_dirs()[arrow]
				stepped.emit(d[1], d[2])
				return
			if button.position.distance_to(_center()) <= RADIUS:
				_dragging = true
				_accum = Vector2.ZERO
				_locked = false
		elif _dragging:
			_dragging = false
			if _locked:
				released.emit(_horizontal, _amount())
			_accum = Vector2.ZERO
			_locked = false
			queue_redraw()
		return
	var motion := event as InputEventMouseMotion
	if motion == null:
		return
	accept_event()
	var hover := _arrow_at(motion.position) if enabled else -1
	if hover != _hover_arrow:
		_hover_arrow = hover
		queue_redraw()
	if not _dragging:
		return
	_accum += motion.relative
	if not _locked:
		if _accum.length() < LOCK_PIXELS:
			return
		_locked = true
		_horizontal = absf(_accum.x) >= absf(_accum.y) or not vertical_enabled
	live.emit(_horizontal, _amount())
	queue_redraw()


func _amount() -> float:
	return _accum.x if _horizontal else _accum.y


## 按键转动时让球自己转一档（只是画面，转完复位）。
func spin(horizontal: bool, turns: int) -> void:
	if _spin_tween != null and _spin_tween.is_valid():
		_spin_tween.kill()
	_spin_horizontal = horizontal
	_spin_tween = create_tween()
	_spin_tween.tween_method(_set_spin, 0.0, PI * 0.5 * turns, 0.18) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_spin_tween.tween_callback(_set_spin.bind(0.0))


func _set_spin(angle: float) -> void:
	_spin_angle = angle
	queue_redraw()


## 拖拽中途被打断（例如木块被取消选中）时复位。
func cancel() -> void:
	_dragging = false
	_locked = false
	_accum = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var c := _center()
	var alpha := 1.0 if enabled else 0.35
	draw_circle(c, RADIUS + 3.0, Color(0, 0, 0, 0.35 * alpha))
	draw_circle(c, RADIUS, Color(0.33, 0.27, 0.21, 0.92 * alpha))
	draw_circle(c + Vector2(-RADIUS, -RADIUS) * 0.3, RADIUS * 0.45, Color(1, 0.95, 0.85, 0.07 * alpha))
	# 球的经纬线：三条大圆，按当前拖动的角度实时转，前半圈实线、后半圈淡。
	var rot := Basis()
	if _dragging and _locked:
		var angle := _amount() * radians_per_pixel
		rot = Basis(Vector3.UP, angle) if _horizontal else Basis(Vector3.RIGHT, angle)
	elif _spin_angle != 0.0:
		rot = Basis(Vector3.UP, _spin_angle) if _spin_horizontal else Basis(Vector3.RIGHT, _spin_angle)
	var rings: Array = [
		func(t: float) -> Vector3: return Vector3(cos(t), 0, sin(t)),
		func(t: float) -> Vector3: return Vector3(0, cos(t), sin(t)),
		func(t: float) -> Vector3: return Vector3(cos(t), sin(t), 0),
	]
	var line := Color(0.95, 0.88, 0.72, alpha)
	for ring: Callable in rings:
		var prev := Vector3.ZERO
		for i in 49:
			var p: Vector3 = rot * ring.call(TAU * i / 48.0)
			if i > 0:
				var front := (p.z + prev.z) * 0.5 >= 0.0
				var col := line if front else Color(line, 0.25 * alpha)
				draw_line(c + Vector2(prev.x, -prev.y) * RADIUS * 0.92,
					c + Vector2(p.x, -p.y) * RADIUS * 0.92, col, 2.0 if front else 1.0, true)
			prev = p
	draw_arc(c, RADIUS, 0, TAU, 64, Color(0.95, 0.88, 0.72, 0.6 * alpha), 2.0, true)
	# 四个 90° 箭头
	if not show_arrows:
		return
	var dirs := _arrow_dirs()
	for i in dirs.size():
		var d: Vector2 = dirs[i][0]
		var tip: Vector2 = c + d * (RADIUS + ARROW_GAP + ARROW_SIZE * 0.5)
		var base: Vector2 = tip - d * ARROW_SIZE
		var side := Vector2(-d.y, d.x) * ARROW_SIZE * 0.7
		var col := Color(1.0, 0.9, 0.6, alpha) if i == _hover_arrow else Color(0.95, 0.88, 0.72, 0.75 * alpha)
		draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), col)
