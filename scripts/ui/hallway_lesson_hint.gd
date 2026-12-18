extends Control
## 游廊操作提示。只画按键、落点和重试短句，暂停期间用真实时间绘制引导光。

const FACE := preload("res://assets/fonts/汇文明朝体.otf")
const GOLD := Color("e9bd78")
const PAPER := Color("fff1cc")
const INK := Color("321e24")
const ROSE := Color("bd6259")
var text: String = ""
var _action: StringName = &""
var _point := Vector2.ZERO
var _meter: Control
var _elapsed: float = 0.0
var _wash := GradientTexture2D.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.49, 0.71, 0.81, 1.0])
	gradient.colors = PackedColorArray([Color("130f2099"), Color("20132012"),
		Color("180f1e45"), Color("110c19ef"), Color.BLACK])
	_wash.gradient = gradient
	_wash.fill_from = Vector2(0.5, 0.0)
	_wash.fill_to = Vector2(0.5, 1.0)
	_wash.height = 512
	hide()
	set_process(false)


func focus(action: StringName, point: Vector2) -> void:
	_action = action
	_point = point
	_meter = null
	_elapsed = 0.0
	text = "空格" if action == &"jump" else "Shift"
	show()
	set_process(true)
	queue_redraw()


func guide_energy(meter: Control, using_power: bool) -> void:
	if _action != &"energy":
		_elapsed = 0.0
		_action = &"energy"
		_meter = meter
		show()
		set_process(true)
	text = "松开 Shift，恢复蓄力" if using_power else "不必蓄满就能再用，蓄力越多，持续越久"


func remind(message: String) -> void:
	if _action == &"" and text == message:
		return
	_action = &""
	_meter = null
	text = message
	set_process(false)
	visible = not message.is_empty()
	queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	queue_redraw()


func _draw() -> void:
	var x := size.x * 0.5
	if _action == &"":
		_caption(text, Vector2(x, size.y - 44.0), 24, PAPER)
		var span := FACE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x * 0.5 + 26.0
		_wings(Vector2(x, size.y - 44.0), span)
		return
	if _action == &"energy":
		_draw_energy_guide()
		return
	draw_texture_rect(_wash, Rect2(Vector2.ZERO, size), false)
	var jump := _action == &"jump"
	var y := size.y - 164.0 + 8.0 * exp(-_elapsed * 14.0)
	_wings(Vector2(x, y), 111.0)
	_caption("跃 过 裂 隙" if jump else "神 之 力", Vector2(x, y), 38, PAPER)
	y += 72.0
	if jump:
		_caption("按住", Vector2(x - 202, y), 25, PAPER)
		_key(Vector2(x - 132, y), 54, "D")
		_caption("或", Vector2(x - 79, y), 22, GOLD)
		_key(Vector2(x - 26, y), 54, "→")
		_caption("再按", Vector2(x + 56, y), 25, PAPER)
		_key(Vector2(x + 162, y), 116, "空格")
	else:
		_caption("按住", Vector2(x - 150, y), 25, PAPER)
		_key(Vector2(x - 50, y), 108, "Shift")
		_caption("定住匾额", Vector2(x + 93, y), 25, PAPER)
	_trace(jump)


## 指向实际蓄力条，读提示时保留原有的莲花和剩余能量。
func _draw_energy_guide() -> void:
	var bar := _meter.get_global_rect()
	var tip := Vector2(bar.get_center().x, bar.position.y - 4.0)
	var title := Vector2(tip.x, bar.position.y * 0.43)
	_caption("蓄 力 条", title, 27, GOLD)
	draw_line(title + Vector2(0, 21), tip, GOLD, 1.4, true)
	draw_circle(tip, 6.0 + 2.0 * sin(_elapsed * 4.0), Color(GOLD, 0.28))
	draw_circle(tip, 3.0, PAPER)
	var center := Vector2(size.x * 0.5, title.y)
	_caption(text, center, 24, PAPER)
	_wings(center, FACE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x * 0.5 + 28.0)


func _caption(value: String, center: Vector2, pixels: int, color: Color) -> void:
	var baseline := (FACE.get_ascent(pixels) - FACE.get_descent(pixels)) * 0.5
	var width := FACE.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var at := (center + Vector2(-width * 0.5, baseline)).round()
	draw_string(FACE, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func _key(center: Vector2, width: float, value: String) -> void:
	var rect := Rect2(center - Vector2(width * 0.5, 24), Vector2(width, 48))
	var paper := StyleBoxFlat.new()
	paper.set_corner_radius_all(6)
	paper.bg_color = Color("813f41")
	draw_style_box(paper, Rect2(rect.position + Vector2(0, 4), rect.size))
	paper.bg_color = PAPER
	draw_style_box(paper, rect)
	paper.draw_center = false
	paper.border_color = Color("b59463")
	paper.set_border_width_all(1)
	paper.set_corner_radius_all(4)
	draw_style_box(paper, rect.grow(-4))
	_caption(value, center, 26, INK)


## 用细金线和三瓣莲收住标题两端。
func _wings(center: Vector2, gap: float) -> void:
	for side: float in [-1.0, 1.0]:
		var bud := center + Vector2(side * gap, 0)
		for index in 80:
			var a := bud + Vector2(side * (index + 22), 0)
			draw_line(a, a + Vector2(side, 0), Color(GOLD, 0.9 - index * 0.011), 1.5)
		for angle: float in [-0.74, 0.0, 0.74]:
			var stem := Vector2.UP.rotated(angle)
			var base := bud + Vector2(0, 7)
			var tip := base + stem * (19.0 if angle == 0.0 else 15.0)
			var mid := (base + tip) * 0.5
			var edge := stem.orthogonal() * 3.5
			var leaf := PackedVector2Array([base, mid + edge, tip, mid - edge, base])
			draw_colored_polygon(leaf.slice(0, 4), ROSE if angle == 0.0 else INK)
			draw_polyline(leaf, GOLD, 1.2, true)
		draw_circle(bud + Vector2(side * 17, 0), 2.0, GOLD)


## 跳跃时引向花冠另一侧，神之力时沿匾下的通道向右流动。
func _trace(jump: bool) -> void:
	var start := _point + (Vector2(22, -20) if jump else Vector2(-145, -48))
	var travel := 146.0 if jump else 290.0
	var phase := fmod(_elapsed * 0.78, 1.0)
	for i in 25:
		var t := float(i) / 24.0
		var p := start + Vector2(travel * t, -340.0 * t * (1.0 - t) if jump else 0.0)
		var shine := maxf(0.0, 1.0 - absf(phase - t) * 6.0)
		draw_circle(p, 4.0 + shine * 4.0, Color(INK, 0.35), true, -1.0, true)
		draw_circle(p, 1.65 + shine * 1.8, GOLD.lerp(PAPER, shine), true, -1.0, true)
	var end := start + Vector2(travel, 0)
	draw_arc(end, 8.0 + phase * 13.0, 0.0, TAU, 40, Color(PAPER, 1.0 - phase), 1.6, true)
