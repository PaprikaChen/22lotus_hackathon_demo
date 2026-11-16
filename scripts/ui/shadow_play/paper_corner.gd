class_name PaperCorner
extends Control
## 屏幕上角"纸折起一角"的可点按钮（interior_02 皮影戏用）。
##
## 画法：角上缺一块（露出纸后面的暗处），折下来的那片纸背盖在旁边。
## 鼠标悬停时折角变大、浮出提示字；平时轻轻"呼吸"，提示这里能点。
## 只发 `pressed`，翻面逻辑由关卡负责。

signal pressed

const FONT_PATH: String = "res://assets/fonts/汇文明朝体.otf"

## true = 折在左上角（翻到背面后用），false = 右上角。
@export var left_side: bool = false:
	set(value):
		left_side = value
		_layout()
@export var rest_size: float = 64.0
@export var hover_size: float = 96.0
@export var hint_text: String = "翻到幕后":
	set(value):
		hint_text = value
		if _hint != null:
			_hint.text = value
@export var hole_color: Color = Color(0.06, 0.045, 0.035, 1.0)
@export var flap_color: Color = Color(0.80, 0.73, 0.60, 1.0)
@export var flap_shade: Color = Color(0.62, 0.55, 0.44, 1.0)

var _fold: float = 64.0
var _hovered: bool = false
var _time: float = 0.0
var _hint: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_fold = rest_size
	_hint = Label.new()
	_hint.text = hint_text
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_override(&"font", load(FONT_PATH) as Font)
	_hint.add_theme_font_size_override(&"font_size", 22)
	_hint.add_theme_color_override(&"font_color", Color(0.93, 0.88, 0.78))
	_hint.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.8))
	_hint.modulate.a = 0.0
	add_child(_hint)
	mouse_entered.connect(func() -> void: _hovered = true)
	mouse_exited.connect(func() -> void: _hovered = false)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	var breathe: float = sin(_time * 2.4) * 4.0
	var target: float = hover_size if _hovered else rest_size + breathe
	_fold = lerpf(_fold, target, minf(1.0, delta * 12.0))
	_hint.modulate.a = lerpf(_hint.modulate.a, 1.0 if _hovered else 0.0, minf(1.0, delta * 10.0))
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		pressed.emit()


## 只有折角那块三角（含缺口）算点中。
func _has_point(point: Vector2) -> bool:
	var corner: Vector2 = Vector2(0.0, 0.0) if left_side else Vector2(size.x, 0.0)
	# 缺口是 |dx|+|dy| <= s，折片尖在 (s, s)，所以 2s 内都算。
	return absf(point.x - corner.x) + absf(point.y - corner.y) <= maxf(_fold, rest_size) * 2.1


func _draw() -> void:
	var s: float = _fold
	var sign_x: float = 1.0 if left_side else -1.0
	var corner: Vector2 = Vector2(0.0, 0.0) if left_side else Vector2(size.x, 0.0)
	var a: Vector2 = corner + Vector2(sign_x * s, 0.0)
	var b: Vector2 = corner + Vector2(0.0, s)
	var tip: Vector2 = corner + Vector2(sign_x * s, s)
	# 缺口：纸后面的暗处。
	draw_colored_polygon(PackedVector2Array([corner, a, b]), hole_color)
	# 折片投在纸面上的影子。
	var shadow_off: Vector2 = Vector2(sign_x * 5.0, 6.0)
	draw_colored_polygon(PackedVector2Array([a + shadow_off * 0.3, tip + shadow_off, b + shadow_off * 0.3]),
		Color(0, 0, 0, 0.35))
	# 折下来的纸背，靠折痕一侧稍暗。
	var mid: Vector2 = (a + b) * 0.5
	draw_polygon(PackedVector2Array([a, tip, b]),
		PackedColorArray([flap_shade, flap_color, flap_shade]))
	draw_line(a, b, flap_shade.darkened(0.25), 1.5, true)
	draw_line(mid, tip, Color(flap_color.lightened(0.15), 0.35), 1.0, true)


func _layout() -> void:
	if not is_inside_tree():
		return
	var view: Vector2 = get_viewport().get_visible_rect().size
	var box: float = hover_size * 1.6
	size = Vector2(box, box)
	position = Vector2(0.0, 0.0) if left_side else Vector2(view.x - box, 0.0)
	if _hint != null:
		_hint.position = Vector2(hover_size + 12.0, 10.0) if left_side \
			else Vector2(box - hover_size - 12.0 - 110.0, 10.0)
		_hint.size = Vector2(110.0, 30.0)
		_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if left_side else HORIZONTAL_ALIGNMENT_RIGHT
