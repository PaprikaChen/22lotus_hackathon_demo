extends Control
## 灯谜的一个选项：细绳吊着的纸签，字竖写。选对时纸背后亮起烛火，选错染血、断线掉下去。
## 纸用的是灯谜字条的下半截（带撕口）。只管表现和点击，对错归 lantern_puzzle.gd。

signal picked

const PAPER_REGION := Rect2(0, 500, 186, 437)
const INK := Color("2c1f24")
const INK_ON_BLOOD := Color("f0d9c6")
const CINNABAR := Color("b3261e")
## 答对时纸背后的烛光。
const CANDLE := Color("e2a868")
const THREAD := Color("6d5a5c")

var text := ""
var enabled := false
var clean_paper: Texture2D
var blood_paper: Texture2D
## 各签错开摆动。
var phase := 0.0
var _home: Vector2
var _hovered := false
var _heat := 0.0
var _blood := 0.0
var _lit := 0.0
var _halo := GradientTexture2D.new()
var _cut := false
var _clock := 0.0
var _motion: Tween


func setup(paper: int, at: Vector2) -> void:
	clean_paper = load("res://assets/art/ui/lantern_riddle/strip_clean_%d.png" % paper)
	blood_paper = load("res://assets/art/ui/lantern_riddle/strip_full_%d.png" % paper)
	size = Vector2(132, 310)
	_home = at
	position = at
	pivot_offset = Vector2(size.x * 0.5, -at.y - 40.0)
	phase = paper * 1.9
	mouse_filter = MOUSE_FILTER_STOP
	_halo.gradient = Gradient.new()
	_halo.gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	_halo.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	_halo.fill = GradientTexture2D.FILL_RADIAL
	_halo.fill_from = Vector2(0.5, 0.5)
	_halo.fill_to = Vector2(1.0, 0.5)
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: _hovered = true)
	mouse_exited.connect(func() -> void: _hovered = false)
	hide()


## 从画面上方垂下来。
func drop_in(words: String, delay: float) -> void:
	text = words
	enabled = false
	_blood = 0.0
	_lit = 0.0
	_cut = false
	_heat = 0.0
	modulate = Color.WHITE
	position = _home - Vector2(0, 520)
	show()
	_restart()
	_motion.tween_property(self, "position", _home, 0.6).set_delay(delay) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_motion.tween_callback(func() -> void: enabled = true)


func pull_up() -> void:
	enabled = false
	if not visible or _cut:
		return
	_restart()
	_motion.tween_property(self, "position", _home - Vector2(0, 520), 0.4) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_motion.tween_callback(hide)


## 答错：血浸透 → 线断 → 掉出画面。
func fall() -> void:
	enabled = false
	_restart()
	_motion.tween_property(self, "_blood", 1.0, 0.55)
	_motion.tween_callback(func() -> void: _cut = true)
	_motion.tween_property(self, "position", _home + Vector2(26, 560), 0.75) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_motion.tween_callback(hide)


## 答对：像有人在纸背后点了一支蜡烛，闪两下，稳稳透出来。
func light_up() -> void:
	enabled = false
	_restart()
	_motion.tween_property(self, "_lit", 0.55, 0.12)
	_motion.tween_property(self, "_lit", 0.2, 0.1)
	_motion.tween_property(self, "_lit", 1.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_motion.tween_interval(0.45)
	await _motion.finished


## 别的签答对了：自己退到暗处。
func dim() -> void:
	enabled = false
	if not visible or _cut:
		return
	_restart()
	_motion.tween_property(self, "modulate", Color(0.42, 0.42, 0.5), 0.45)


func _restart() -> void:
	if _motion != null:
		_motion.kill()
	_motion = create_tween()


func _gui_input(event: InputEvent) -> void:
	if enabled and event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		picked.emit()


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	_heat = lerpf(_heat, 1.0 if _hovered and enabled else 0.0, minf(delta * 10.0, 1.0))
	if _cut:
		rotation += delta * 0.5
	else:
		rotation = sin(_clock * 0.8 + phase) * 0.012
	queue_redraw()


func _draw() -> void:
	var middle := size.x * 0.5
	if not _cut:
		draw_line(Vector2(middle, -900), Vector2(middle, 12), THREAD, 1.6, true)
	var flame := _lit * (0.94 + 0.06 * sin(_clock * 9.0 + sin(_clock * 5.3) * 2.0))
	if flame > 0.0:
		_draw_halo(Vector2(middle, 170), Vector2(210, 290), 0.34 * flame)
	var rect := Rect2(Vector2.ZERO, size).grow(_heat * 5.0)
	draw_texture_rect_region(clean_paper, Rect2(rect.position + Vector2(7, 9), rect.size), PAPER_REGION,
			Color(0, 0, 0, 0.42 * (1.0 - flame * 0.7)))
	var shade := 0.80 + _heat * 0.34
	draw_texture_rect_region(clean_paper, rect, PAPER_REGION,
			Color(shade, shade, shade * 0.98).lerp(Color(1.06, 0.93, 0.72), flame))
	if flame > 0.0:
		_draw_halo(Vector2(middle, 176), Vector2(62, 150), 0.34 * flame)
	if _blood > 0.0:
		draw_texture_rect_region(blood_paper, rect, PAPER_REGION, Color(1, 1, 1, _blood))
	draw_circle(Vector2(middle, 14), 3.4, Color("1d161a"), true, -1, true)

	var font := get_theme_default_font()
	var pitch := minf(60.0, 236.0 / text.length())
	var pixels := int(pitch * 0.84)
	var top := 38.0 + (236.0 - pitch * text.length()) * 0.5
	var ink := INK.lerp(CINNABAR, _heat * 0.85).lerp(INK_ON_BLOOD, _blood)
	for k in text.length():
		var width := font.get_string_size(text[k], HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
		draw_string(font, Vector2(middle - width * 0.5, top + pitch * (k + 0.5) + pixels * 0.36),
				text[k], HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, ink)


func _draw_halo(center: Vector2, radius: Vector2, alpha: float) -> void:
	draw_texture_rect(_halo, Rect2(center - radius, radius * 2.0), false, Color(CANDLE, alpha))
