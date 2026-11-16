class_name ShadowBackstage
extends Control
## 戏台背面（interior_02 皮影戏用），妈妈的第一人称视角：
## 低头看见自己的两只手四指握着竿子（伸向前面被灯照透的幕布），轻轻摇。
##
## 全部是代码画的占位（Polygon2D），等美术出图后替换。
## 构图按第一人称惯例：手大、在画面下三分之一、小臂被下边框裁掉。
## 提供：
##   - `open_flip()` / `close_flip()`：像翻纸一样从右边翻进 / 翻出；
##   - `set_open()`：瞬间打开 / 关上（黑幕下切换用）；
##   - 妈妈双手固定的轻摇循环（`start_sway()` / `stop_sway()`）；
##   - `play_dad_frames()`：三帧硬切定格——爸爸（站在她身后）更大的两只手
##     突然从左右两侧压进来、逼近、盖住她的拳头，画面四周一帧比一帧暗；
##     第三帧落下时妈妈的手停住。
## 不碰玩家、不知道第几幕；流程由关卡驱动。

signal dad_frame_shown(frame: int)

const MOM_SKIN: Color = Color(0.93, 0.80, 0.70)
const MOM_SLEEVE: Color = Color(0.36, 0.34, 0.33)
const DAD_SKIN: Color = Color(0.60, 0.48, 0.38)
const DAD_SLEEVE: Color = Color(0.08, 0.08, 0.10)
const ROD_COLOR: Color = Color(0.30, 0.20, 0.12)
const FONT_PATH: String = "res://assets/fonts/汇文明朝体.otf"
const MOM_SCALE: float = 2.0
## 爸爸的手比妈妈的大一圈。
const DAD_SCALE: float = 2.4
## 三帧：离终点还差多远（沿手臂方向，基准像素）、四周暗角的浓度。
const DAD_FRAMES: Array[Dictionary] = [
	{"back": 430.0, "vignette": 0.45},
	{"back": 170.0, "vignette": 0.7},
	{"back": 0.0, "vignette": 0.9},
]

var _unit: float = 1.0
var _mom_hands: Array[Node2D] = []
var _mom_rest: Array[Transform2D] = []
var _dad_hands: Array[Node2D] = []
var _vignette: TextureRect = null
var _sway_tweens: Array[Tween] = []
var _flip_tween: Tween = null
var _dad_frame: int = -1
var _line: Label = null
var _line_tween: Tween = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP # 背面打开时挡住点到台前的东西
	_build()
	set_open(false)


# --- 查询 ----------------------------------------------------------------------

func is_open() -> bool:
	return visible and scale.x > 0.999


func is_swaying() -> bool:
	for tween: Tween in _sway_tweens:
		if tween != null and tween.is_valid() and tween.is_running():
			return true
	return false


func get_dad_frame() -> int:
	return _dad_frame


func get_mom_hands() -> Array[Node2D]:
	return _mom_hands


func get_dad_hands() -> Array[Node2D]:
	return _dad_hands


## 任一只爸爸的手（两只同进同出）。
func get_dad_hand() -> Node2D:
	return _dad_hands[0] if not _dad_hands.is_empty() else null


func get_vignette_alpha() -> float:
	return _vignette.modulate.a if _vignette != null else 0.0


# --- 开合 ----------------------------------------------------------------------

func set_open(open: bool) -> void:
	_kill_flip()
	pivot_offset = Vector2(size.x, 0.0)
	scale = Vector2.ONE if open else Vector2(0.0, 1.0)
	visible = open


## 从右边缘翻进来（像把纸翻到背面）。
func open_flip(duration: float) -> void:
	_kill_flip()
	pivot_offset = Vector2(size.x, 0.0)
	visible = true
	if duration <= 0.0:
		scale = Vector2.ONE
		return
	scale = Vector2(0.0, 1.0)
	_flip_tween = create_tween()
	_flip_tween.tween_property(self, "scale:x", 1.0, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await _flip_tween.finished


func close_flip(duration: float) -> void:
	_kill_flip()
	pivot_offset = Vector2(size.x, 0.0)
	if duration > 0.0:
		_flip_tween = create_tween()
		_flip_tween.tween_property(self, "scale:x", 0.0, duration) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		await _flip_tween.finished
	scale = Vector2(0.0, 1.0)
	visible = false


# --- 妈妈的手 --------------------------------------------------------------------

# --- 妈妈的手 --------------------------------------------------------------------

## 回到初始：妈妈双手原位、爸爸的手藏起来、没有暗角。
func reset() -> void:
	stop_sway()
	for i: int in _mom_hands.size():
		_mom_hands[i].transform = _mom_rest[i]
	for dad: Node2D in _dad_hands:
		dad.visible = false
	_vignette.modulate.a = 0.0
	_dad_frame = -1
	hide_line()


## 幕布上浮出一句话（停在那里，直到 `hide_line()` / `reset()`）。
func show_line(text: String, fade: float) -> void:
	if _line_tween != null and _line_tween.is_valid():
		_line_tween.kill()
	_line.text = text
	_line.visible = true
	if fade <= 0.0:
		_line.modulate.a = 1.0
		return
	_line.modulate.a = 0.0
	_line_tween = create_tween()
	_line_tween.tween_property(_line, "modulate:a", 1.0, fade)
	await _line_tween.finished


func hide_line() -> void:
	if _line_tween != null and _line_tween.is_valid():
		_line_tween.kill()
	if _line != null:
		_line.visible = false


func get_line_text() -> String:
	return _line.text if _line != null and _line.visible else ""


## 固定的轻摇：两只手错开相位，绕手腕小幅摆动、上下浮一点（竿子跟着动）。
func start_sway() -> void:
	stop_sway()
	for i: int in _mom_hands.size():
		var hand: Node2D = _mom_hands[i]
		var rest: Transform2D = _mom_rest[i]
		var dir: float = -1.0 if i == 0 else 1.0
		var period: float = 1.15 + 0.2 * float(i)
		var tween: Tween = create_tween().set_loops()
		tween.tween_property(hand, "rotation", rest.get_rotation() + deg_to_rad(2.5 * dir), period) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.parallel().tween_property(hand, "position:y", rest.origin.y - 8.0 * _unit, period) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(hand, "rotation", rest.get_rotation() - deg_to_rad(2.5 * dir), period) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.parallel().tween_property(hand, "position:y", rest.origin.y + 6.0 * _unit, period) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_sway_tweens.append(tween)


## 停在当前姿势（不归位）——"妈妈的手就不动了"。
func stop_sway() -> void:
	for tween: Tween in _sway_tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_sway_tweens.clear()


# --- 爸爸的手：三帧定格 ------------------------------------------------------------

## 每帧硬切、停 `hold` 秒；第三帧落下的同时妈妈的手停住。
func play_dad_frames(hold: float) -> void:
	for i: int in DAD_FRAMES.size():
		_show_dad_frame(i)
		if i == DAD_FRAMES.size() - 1:
			stop_sway()
		if hold > 0.0:
			await get_tree().create_timer(hold).timeout
		else:
			await get_tree().process_frame


func _show_dad_frame(i: int) -> void:
	var frame: Dictionary = DAD_FRAMES[i]
	var back: float = float(frame["back"]) * _unit
	for dad: Node2D in _dad_hands:
		var dir: Vector2 = dad.get_meta(&"dir")
		dad.visible = true
		dad.position = (dad.get_meta(&"final") as Vector2) - dir * back
	_vignette.modulate.a = float(frame["vignette"])
	_dad_frame = i
	dad_frame_shown.emit(i)


# --- 搭建 ----------------------------------------------------------------------

func _build() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	size = view
	position = Vector2.ZERO
	_unit = view.y / 828.0 # 按项目视口 1472×828 设计

	# 幕后：暗处；前上方是被灯照透的幕布背面，一点暖光。
	var dark: ColorRect = ColorRect.new()
	dark.color = Color(0.05, 0.035, 0.03)
	dark.size = view
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	add_child(_gradient_rect(Color(0.66, 0.48, 0.30), Vector2(view.x, view.y * 0.6)))

	var hands: Node2D = Node2D.new()
	hands.name = "Hands"
	add_child(hands)
	var cx: float = view.x * 0.5
	var mom_s: float = MOM_SCALE * _unit
	var dad_s: float = DAD_SCALE * _unit
	var targets: Array[Vector2] = []
	for side: int in [-1, 1]:
		# 一整只手臂（袖子 + 竿子 + 拳）挂在手腕上，摇的时候一起动。
		var wrist: Vector2 = Vector2(cx + side * 235.0 * _unit, view.y * 0.86)
		var rot: float = deg_to_rad(-side * 14.0)
		var arm: Node2D = Node2D.new()
		arm.name = "MomLeft" if side < 0 else "MomRight"
		arm.position = wrist
		arm.rotation = rot
		hands.add_child(arm)
		var to_local: Transform2D = Transform2D(rot, wrist).affine_inverse()
		var elbow: Vector2 = to_local * Vector2(cx + side * 470.0 * _unit, view.y + 260.0 * _unit)
		_sleeve(arm, elbow, Vector2.ZERO, 360.0 * _unit, 120.0 * _unit, MOM_SLEEVE)
		var grip_top: Vector2 = Vector2(side * -14.0, -150.0) * mom_s
		var rod_end: Vector2 = to_local * Vector2(cx + side * 70.0 * _unit, view.y * 0.04)
		_line_seg(arm, grip_top, rod_end, 7.0 * _unit, ROD_COLOR)
		arm.add_child(_fist(MOM_SKIN, mom_s, side < 0))
		_mom_hands.append(arm)
		_mom_rest.append(arm.transform)
		targets.append(wrist + Vector2(0, -45.0).rotated(rot) * mom_s)

	for i: int in 2:
		var side: int = -1 if i == 0 else 1
		var dad: Node2D = Node2D.new()
		dad.name = "DadLeft" if side < 0 else "DadRight"
		hands.add_child(dad)
		# 他站在她身后：手臂从左右两侧（偏下）贴着她伸进来，手和她同向朝前，扣住拳头。
		var dir: Vector2 = Vector2(-side * 0.62, -0.78).normalized()
		_sleeve(dad, -dir * 1400.0 * _unit, Vector2.ZERO, 420.0 * _unit, 150.0 * _unit, DAD_SLEEVE)
		var claw: Node2D = _claw(DAD_SKIN, dad_s, side < 0)
		claw.rotation = Vector2.UP.angle_to(dir)
		dad.add_child(claw)
		dad.set_meta(&"dir", dir)
		# 手背中心落在她拳头上（往外让一点，两只手不在中间挤成一团）。
		dad.set_meta(&"final", targets[i] - dir * 52.0 * dad_s + Vector2(side * 75.0, 20.0) * _unit)
		dad.visible = false
		_dad_hands.append(dad)

	# 四周暗角：爸爸的手每近一帧就更暗一点。
	_vignette = TextureRect.new()
	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0))
	grad.set_color(1, Color(0, 0, 0, 1))
	grad.add_point(0.55, Color(0, 0, 0, 0))
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.62)
	tex.fill_to = Vector2(1.05, 0.62)
	tex.width = 256
	tex.height = 256
	_vignette.texture = tex
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.size = view
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	_vignette.z_index = 5
	add_child(_vignette)

	# 幕布上的一句话（爸爸说的），平时隐藏；盖在手和暗角上面。
	_line = Label.new()
	_line.name = "Line"
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.add_theme_font_override(&"font", load(FONT_PATH) as Font)
	_line.add_theme_font_size_override(&"font_size", int(43.0 * _unit))
	_line.add_theme_color_override(&"font_color", Color(0.96, 0.91, 0.82))
	_line.add_theme_color_override(&"font_shadow_color", Color(0.15, 0.08, 0.04, 0.7))
	_line.add_theme_constant_override(&"shadow_offset_x", 2)
	_line.add_theme_constant_override(&"shadow_offset_y", 3)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line.position = Vector2(0.0, view.y * 0.14)
	_line.size = Vector2(view.x, view.y * 0.14)
	_line.visible = false
	_line.z_index = 10
	add_child(_line)


func _gradient_rect(color: Color, rect_size: Vector2) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, color)
	gradient.set_color(1, Color(color, 0.0))
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	tex.width = 8
	tex.height = 256
	rect.texture = tex
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.size = rect_size
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## 握竿的拳，从手背这一侧看（第一人称）。原点在手腕，指向 -y；
## 设计成右手（拇指在 -x 侧），`left` 时镜像。
func _fist(skin: Color, s: float, left: bool) -> Node2D:
	var root: Node2D = Node2D.new()
	var b: Node2D = Node2D.new()
	b.scale = Vector2(-s if left else s, s)
	root.add_child(b)
	var shade: Color = skin.darkened(0.14)
	var deep: Color = skin.darkened(0.28)
	var shadow: Color = Color(0, 0, 0, 0.32)
	# 手背：腕部窄，指根一排宽。
	var back: PackedVector2Array = PackedVector2Array([Vector2(-30, 6), Vector2(30, 6), Vector2(44, -40),
		Vector2(52, -92), Vector2(40, -112), Vector2(-38, -116), Vector2(-50, -96), Vector2(-44, -42)])
	_add_poly(b, _offset(back, Vector2(5, 7)), shadow)
	_add_poly(b, back, skin)
	# 四指握拢：越过指节后向前弯下去，只看到一排变短的指背，远端更暗。
	var xs: Array[float] = [-30.0, -10.0, 10.0, 30.0]
	for k: int in 4:
		_add_poly(b, _capsule(Vector2(xs[k], -104), 26.0, 11.5, deg_to_rad(-3.0 + 2.0 * k)), shade)
		_add_poly(b, _capsule(Vector2(xs[k], -126), 3.0, 10.0, 0.0), deep) # 弯下去的第二节
	for k: int in 4:
		_add_poly(b, _circle(Vector2(xs[k], -104), 11.0), skin.lightened(0.06)) # 指节
	# 拇指在拳头内侧上角，压在食指弯下去的那节上。
	var thumb: PackedVector2Array = _capsule(Vector2(-52, -76), 46.0, 13.5, deg_to_rad(62.0))
	_add_poly(b, _offset(thumb, Vector2(4, 5)), shadow)
	_add_poly(b, thumb, skin.darkened(0.03))
	for k: int in 4: # 手背上的筋
		_line_seg(b, Vector2(xs[k] * 0.35, -12), Vector2(xs[k], -94), 2.2, Color(shade, 0.55))
	return root


## 爸爸的手：更大、骨节更重，手指长而张开，向下扣住。
func _claw(skin: Color, s: float, left: bool) -> Node2D:
	var root: Node2D = Node2D.new()
	var b: Node2D = Node2D.new()
	b.scale = Vector2(-s if left else s, s)
	root.add_child(b)
	var shade: Color = skin.darkened(0.18)
	var deep: Color = skin.darkened(0.35)
	var shadow: Color = Color(0, 0, 0, 0.45)
	var back: PackedVector2Array = PackedVector2Array([Vector2(-36, 6), Vector2(36, 6), Vector2(52, -46),
		Vector2(58, -98), Vector2(-56, -104), Vector2(-54, -48)])
	_add_poly(b, _offset(back, Vector2(8, 10)), shadow)
	_add_poly(b, back, skin)
	var xs: Array[float] = [-40.0, -14.0, 12.0, 38.0]
	var fan: Array[float] = [-16.0, -5.0, 5.0, 16.0]
	var l1: Array[float] = [40.0, 46.0, 45.0, 35.0]
	var l2: Array[float] = [32.0, 38.0, 37.0, 27.0]
	for k: int in 4:
		var a1: float = deg_to_rad(fan[k])
		var base: Vector2 = Vector2(xs[k], -98)
		var mid: Vector2 = base + Vector2(sin(a1), -cos(a1)) * l1[k]
		var a2: float = a1 * 1.5
		_add_poly(b, _offset(_capsule(base, l1[k], 12.0, a1), Vector2(6, 8)), shadow)
		_add_poly(b, _offset(_capsule(mid, l2[k], 11.0, a2), Vector2(6, 8)), shadow)
		_add_poly(b, _capsule(base, l1[k], 12.0, a1), skin)
		_add_poly(b, _capsule(mid, l2[k], 11.0, a2), shade) # 往下扣的末节更暗
		_add_poly(b, _circle(base, 12.5), skin.lightened(0.05))
		_add_poly(b, _circle(mid, 10.5), deep) # 中间关节的褶
		_add_poly(b, _capsule(mid + Vector2(sin(a2), -cos(a2)) * l2[k], 1.0, 8.0, a2), deep) # 指尖扣下去
	var thumb: PackedVector2Array = _capsule(Vector2(-54, -44), 42.0, 14.0, deg_to_rad(-28.0))
	_add_poly(b, _offset(thumb, Vector2(6, 8)), shadow)
	_add_poly(b, thumb, skin.darkened(0.06))
	for k: int in 4:
		_line_seg(b, Vector2(xs[k] * 0.3, -10), Vector2(xs[k], -94), 3.0, Color(deep, 0.6))
	return root


## 袖子：从 a（粗端，宽 wa）到 b（手腕，宽 wb）的梯形。
func _sleeve(parent: Node2D, a: Vector2, b: Vector2, wa: float, wb: float, color: Color) -> void:
	var n: Vector2 = (b - a).normalized().orthogonal()
	_add_poly(parent, PackedVector2Array([a + n * wa * 0.5, b + n * wb * 0.5, b - n * wb * 0.5, a - n * wa * 0.5]), color)


func _line_seg(parent: Node2D, a: Vector2, b: Vector2, width: float, color: Color) -> void:
	var line: Line2D = Line2D.new()
	line.points = PackedVector2Array([a, b])
	line.width = width
	line.default_color = color
	parent.add_child(line)


func _add_poly(parent: Node2D, points: PackedVector2Array, color: Color) -> void:
	var poly: Polygon2D = Polygon2D.new()
	poly.polygon = points
	poly.color = color
	poly.antialiased = true
	parent.add_child(poly)


func _offset(points: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in points:
		out.append(p + by)
	return out


func _circle(c: Vector2, r: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in 16:
		var t: float = TAU * float(i) / 16.0
		out.append(c + Vector2(cos(t), sin(t)) * r)
	return out


## 胶囊形手指：从 `base` 沿 -y（再转 `angle`）伸出 `length`。
func _capsule(base: Vector2, length: float, r: float, angle: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var steps: int = 8
	for i: int in steps + 1: # 指尖半圆
		var t: float = PI + PI * float(i) / float(steps)
		out.append(Vector2(cos(t) * r, -length + sin(t) * r))
	for i: int in steps + 1: # 指根半圆
		var t: float = PI * float(i) / float(steps)
		out.append(Vector2(cos(t) * r, sin(t) * r))
	var rot: Transform2D = Transform2D(angle, base)
	for i: int in out.size():
		out[i] = rot * out[i]
	return out


func _kill_flip() -> void:
	if _flip_tween != null and _flip_tween.is_valid():
		_flip_tween.kill()
	_flip_tween = null
