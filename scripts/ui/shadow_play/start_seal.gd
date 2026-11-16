class_name StartSeal
extends Button
## "开演"按钮：一方朱红印章，盖在素材栏那本书的中缝上（interior_02 皮影戏用）。
## 多于一块皮影的幕，全部摆上台后才出现；点了由关卡确认开演。

const FONT_PATH: String = "res://assets/fonts/汇文明朝体.otf"
const CINNABAR: Color = Color(0.66, 0.20, 0.14)
const PAPER: Color = Color(0.95, 0.90, 0.80)
const SIZE: Vector2 = Vector2(176.0, 88.0)

var _tween: Tween = null


func _init() -> void:
	text = "开演"
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size = SIZE
	pivot_offset = SIZE * 0.5
	add_theme_font_override(&"font", load(FONT_PATH) as Font)
	add_theme_font_size_override(&"font_size", 44)
	for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		add_theme_color_override(state, PAPER)
	add_theme_stylebox_override(&"normal", _seal(CINNABAR))
	add_theme_stylebox_override(&"hover", _seal(CINNABAR.lightened(0.12)))
	add_theme_stylebox_override(&"pressed", _seal(CINNABAR.darkened(0.15)))
	add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	visible = false


## 盖章似的出现：从大一点、透明落到原大。
func appear() -> void:
	_kill()
	visible = true
	scale = Vector2.ONE * 1.25
	modulate.a = 0.0
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "modulate:a", 1.0, 0.15)


func disappear() -> void:
	_kill()
	visible = false


func _kill() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()


## 印章：实心朱红 + 一圈内缩的浅色细框（阳文印的边）。
func _seal(color: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(6)
	box.border_color = Color(PAPER, 0.85)
	box.set_border_width_all(3)
	box.expand_margin_left = 0.0
	box.shadow_color = Color(0, 0, 0, 0.30)
	box.shadow_size = 6
	box.shadow_offset = Vector2(3, 4)
	box.content_margin_bottom = 6.0
	return box
