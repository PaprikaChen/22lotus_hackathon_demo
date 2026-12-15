extends Control
## 拼箱子（乐高式）右下角的按键示意图（灰盒）。
##
## 中间一个小方块（视角和桌上的镜头一致，正面涂了记号色），四周是 W / A / S / D 键帽：
##   · 一圈水平的环形箭头连着 A、D：绕竖轴转（A 往左、D 往右）
##   · 一圈竖直的环形箭头连着 W、S：翻面（W 往后翻、S 往前翻）
## 按下键时对应的键帽亮一下，小方块跟着转一档再复位，玩家一眼就能对上“哪个键 = 哪种转法”。
## 没拿木块时整张图变暗；flip_enabled 关时不画 W / S 那一圈。只画，不吃鼠标。

const RING_R := 70.0
const CUBE := 42.0
const KEY := 34.0
const KEY_DIST := 102.0
## 和桌上的镜头大致同一个角度，图里的“往右转”就是桌上的“往右转”。
const VIEW_YAW := 0.62
const VIEW_PITCH := 0.55

var enabled: bool = false:
	set(value):
		enabled = value
		queue_redraw()
var flip_enabled: bool = true:
	set(value):
		flip_enabled = value
		queue_redraw()

## 冷墨配色（配三渲二“暗夜”风格）：灰蓝线条、灰紫方块、按下时亮灯笼蓝，不画底板；字用游戏的明朝体。
var ink_theme: bool = false:
	set(value):
		ink_theme = value
		_font = INK_FONT if value else ThemeDB.fallback_font
		queue_redraw()

const INK_FONT := preload("res://assets/fonts/汇文明朝体.otf")
## 两套配色：[暖色（原来的）, 冷墨]。
const COLORS := {
	"line": [Color(0.95, 0.88, 0.72), Color(0.72, 0.75, 0.83)],
	"panel": [Color(0, 0, 0, 0.28), Color(0, 0, 0, 0.0)],
	"lit": [Color(1.0, 0.85, 0.4), Color(0.56, 0.68, 1.0)],
	"face_front": [Color(0.86, 0.62, 0.32), Color(0.6, 0.58, 0.68)],
	"face_back": [Color(0.45, 0.32, 0.2), Color(0.24, 0.24, 0.31)],
	"face_up": [Color(0.72, 0.56, 0.38), Color(0.48, 0.48, 0.58)],
	"face_down": [Color(0.35, 0.25, 0.16), Color(0.17, 0.17, 0.23)],
	"face_right": [Color(0.55, 0.4, 0.26), Color(0.37, 0.37, 0.46)],
	"face_left": [Color(0.5, 0.36, 0.23), Color(0.32, 0.32, 0.41)],
	"cube_edge": [Color(0.1, 0.07, 0.05), Color(0.04, 0.04, 0.07)],
	"cube_dot": [Color(0.15, 0.08, 0.04), Color(0.08, 0.08, 0.12)],
	"key_fill": [Color(0.25, 0.2, 0.16, 0.95), Color(0.07, 0.08, 0.11, 0.75)],
	"key_text": [Color(0.95, 0.9, 0.8), Color(0.78, 0.8, 0.87)],
	"key_text_lit": [Color(0.15, 0.08, 0.03), Color(0.04, 0.05, 0.1)],
}

var _spin_angle: float = 0.0
var _spin_horizontal: bool = true
var _spin_tween: Tween = null
var _lit: Dictionary = {}   # "A" / "D" / "W" / "S" -> 亮度 0..1
var _font: Font = null


func _ready() -> void:
	custom_minimum_size = Vector2(330, 300)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font == null:
		_font = ThemeDB.fallback_font


## 按键转了一档：键帽亮一下，小方块跟着转。
func pulse(horizontal: bool, turns: int) -> void:
	var key := ("D" if turns > 0 else "A") if horizontal else ("S" if turns > 0 else "W")
	_lit[key] = 1.0
	var lit_tween := create_tween()
	lit_tween.tween_method(func(v: float) -> void:
		_lit[key] = v
		queue_redraw(), 1.0, 0.0, 0.35)
	if _spin_tween != null and _spin_tween.is_valid():
		_spin_tween.kill()
	_spin_horizontal = horizontal
	_spin_tween = create_tween()
	_spin_tween.tween_method(_set_spin, 0.0, PI * 0.5 * turns, 0.2) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_spin_tween.tween_interval(0.12)
	_spin_tween.tween_callback(_set_spin.bind(0.0))


func _set_spin(angle: float) -> void:
	_spin_angle = angle
	queue_redraw()


func _center() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.5 - 6.0)


func _view() -> Basis:
	return Basis(Vector3.RIGHT, VIEW_PITCH) * Basis(Vector3.UP, -VIEW_YAW)


func _project(p: Vector3) -> Vector2:
	var v := _view() * p
	return _center() + Vector2(v.x, -v.y)


func _depth(p: Vector3) -> float:
	return (_view() * p).z


func _c(key: String, alpha: float = 1.0) -> Color:
	var c: Color = COLORS[key][1 if ink_theme else 0]
	return Color(c, c.a * alpha)


func _draw() -> void:
	var a := 1.0 if enabled else 0.35
	var line := _c("line", a)
	draw_rect(Rect2(Vector2.ZERO, size), _c("panel", a), true)
	# 两圈环形箭头：后半圈先画（在方块后面），前半圈后画。
	var rings: Array = [[true, Vector3.UP]]
	if flip_enabled:
		rings.append([false, Vector3.RIGHT])
	for ring: Array in rings:
		_draw_ring(ring[1], false, line)
	_draw_cube(a)
	for ring: Array in rings:
		_draw_ring(ring[1], true, line)
		_draw_ring_arrows(ring[1], ring[0], line)
	# 键帽 + 说明
	_draw_key("A", _center() + Vector2(-KEY_DIST, 8), "左转", a)
	_draw_key("D", _center() + Vector2(KEY_DIST, 8), "右转", a)
	if flip_enabled:
		_draw_key("W", _center() + Vector2(0, -KEY_DIST), "往后翻", a)
		_draw_key("S", _center() + Vector2(0, KEY_DIST - 6), "往前翻", a)


## 绕 axis 的一圈（axis = UP 是水平圈，RIGHT 是竖直圈）。front = 只画朝镜头的半圈 / 只画背面半圈。
func _draw_ring(axis: Vector3, front: bool, color: Color) -> void:
	var start := Vector3(0, 0, RING_R)
	var prev := start
	for i in range(1, 65):
		var p := Basis(axis, TAU * i / 64.0) * start
		var mid := (p + prev) * 0.5
		var is_front := _depth(mid) >= 0.0
		if is_front == front:
			var c := color if front else Color(color, color.a * 0.3)
			draw_line(_project(prev), _project(p), c, 2.5 if front else 1.5, true)
		prev = p


## 箭头：在正前方两侧各一个，指向“正转 / 反转”的切线方向。
func _draw_ring_arrows(axis: Vector3, horizontal: bool, color: Color) -> void:
	var start := Vector3(0, 0, RING_R)
	for sign_turn: int in [1, -1]:
		var theta := 1.05 * sign_turn
		var p := Basis(axis, theta) * start
		var tangent := axis.cross(p).normalized() * sign_turn
		var tip := _project(p + tangent * 10.0)
		var back := _project(p - tangent * 4.0)
		var dir := (tip - back).normalized()
		var side := Vector2(-dir.y, dir.x) * 7.0
		var key := ("D" if sign_turn > 0 else "A") if horizontal else ("S" if sign_turn > 0 else "W")
		var lit: float = _lit.get(key, 0.0)
		var c := color.lerp(_c("lit", color.a), lit)
		draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), c)


func _draw_cube(a: float) -> void:
	var spin := Basis()
	if _spin_angle != 0.0:
		spin = Basis(Vector3.UP if _spin_horizontal else Vector3.RIGHT, _spin_angle)
	var h := CUBE * 0.5
	# 六个面：法线、四个角、颜色（正面 +Z 涂记号色，顶面亮一点）。
	var faces: Array = [
		[Vector3.BACK, _c("face_front")],
		[Vector3.FORWARD, _c("face_back")],
		[Vector3.UP, _c("face_up")],
		[Vector3.DOWN, _c("face_down")],
		[Vector3.RIGHT, _c("face_right")],
		[Vector3.LEFT, _c("face_left")],
	]
	var visible: Array = []
	for f: Array in faces:
		var n: Vector3 = spin * f[0]
		if _depth(n) <= 0.0:
			continue
		var u := Vector3.UP if absf(f[0].y) < 0.5 else Vector3.BACK
		var r: Vector3 = f[0].cross(u)
		var corners := PackedVector2Array()
		for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners.append(_project(spin * ((f[0] + r * k.x + u * k.y) * h)))
		visible.append([_depth(n), corners, f[1], f[0] == Vector3.BACK])
	visible.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for v: Array in visible:
		var col: Color = v[2]
		draw_colored_polygon(v[1], Color(col, a))
		var outline: PackedVector2Array = v[1].duplicate()
		outline.append(v[1][0])
		draw_polyline(outline, _c("cube_edge", a), 1.5, true)
		if v[3]:
			# 正面中间一个小点，看得出“正面”转到哪去了。
			var quad: PackedVector2Array = v[1]
			var mid: Vector2 = (quad[0] + quad[2]) * 0.5
			draw_circle(mid, 4.0, _c("cube_dot", a))


func _draw_key(letter: String, at: Vector2, caption: String, a: float) -> void:
	var lit: float = _lit.get(letter, 0.0)
	var rect := Rect2(at - Vector2(KEY, KEY) * 0.5, Vector2(KEY, KEY))
	var fill := _c("key_fill", a).lerp(_c("lit", a), lit)
	draw_rect(Rect2(rect.position + Vector2(0, 3), rect.size), Color(0, 0, 0, 0.5 * a), true)
	draw_rect(rect, fill, true)
	draw_rect(rect, _c("line", 0.8 * a), false, 1.5 if ink_theme else 2.0)
	var text_col := _c("key_text", a).lerp(_c("key_text_lit", a), lit)
	draw_string(_font, Vector2(rect.position.x, at.y + 8), letter, HORIZONTAL_ALIGNMENT_CENTER, KEY, 22, text_col)
	var cap_y := at.y + KEY * 0.5 + 18.0
	draw_string(_font, Vector2(at.x - 40, cap_y), caption, HORIZONTAL_ALIGNMENT_CENTER, 80, 15, _c("line", 0.85 * a))
