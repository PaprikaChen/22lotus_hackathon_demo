extends Control
## 设置界面：音效（总音量）+ 语言（中文 / English）。
##
## 由主菜单的「设置」布条打开，整屏盖在主菜单上（根节点吃掉鼠标，底下的布条
## 点不到）；Esc、「返回」或点面板外的暗处关闭，关闭时发 `closed`。
##
## 只管显示与输入；读写、应用都交给 GameSettings。英文暂未开放：按钮照常显示，
## 但置灰、不可聚焦，悬停给一句提示。

signal closed

const GameSettings := preload("res://scripts/globals/game_settings.gd")

const LABEL_NORMAL_COLOR := Color(0.78, 0.76, 0.84, 0.85)
const LABEL_ACTIVE_COLOR := Color(1.0, 0.95, 1.0, 1.0)

@onready var _volume_label: Label = %VolumeLabel
@onready var _volume_slider: HSlider = %VolumeSlider
@onready var _volume_value: Label = %VolumeValue
@onready var _chinese_button: Button = %ChineseButton
@onready var _english_button: Button = %EnglishButton
@onready var _back_button: Button = %BackButton

var _slider_hovered: bool = false


func _ready() -> void:
	visible = false
	_volume_slider.value_changed.connect(_on_volume_changed)
	_chinese_button.pressed.connect(_on_locale_pressed.bind(GameSettings.LOCALE_ZH))
	_english_button.pressed.connect(_on_locale_pressed.bind(GameSettings.LOCALE_EN))
	_back_button.pressed.connect(close)

	var english_open := GameSettings.is_locale_available(GameSettings.LOCALE_EN)
	_english_button.disabled = not english_open
	_english_button.focus_mode = Control.FOCUS_ALL if english_open else Control.FOCUS_NONE
	_english_button.tooltip_text = "" if english_open else "英文版尚未开放"

	_wire_focus()
	for control: Control in [_volume_slider, _chinese_button, _back_button]:
		control.mouse_entered.connect(control.grab_focus)
	_volume_slider.focus_entered.connect(_refresh_volume_label)
	_volume_slider.focus_exited.connect(_refresh_volume_label)
	_volume_slider.mouse_entered.connect(_set_slider_hovered.bind(true))
	_volume_slider.mouse_exited.connect(_set_slider_hovered.bind(false))


func open() -> void:
	_volume_slider.set_value_no_signal(GameSettings.master_volume)
	_refresh_volume_value()
	_chinese_button.button_pressed = GameSettings.locale == GameSettings.LOCALE_ZH
	visible = true
	_volume_slider.grab_focus()
	_refresh_volume_label()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## 面板本身会吃掉落在它上面的点击，能走到根节点的只有面板外的暗处。
func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		close()


## 焦点只在界面内循环，不会被方向键带回底下的布条。滑条吃掉左右键调音量，
## 所以上下键在三行之间走：音效 → 语言 → 返回 → 音效。
func _wire_focus() -> void:
	var order: Array[Control] = [_volume_slider, _chinese_button, _back_button]
	for i in order.size():
		var control := order[i]
		var previous := order[(i - 1 + order.size()) % order.size()]
		var next := order[(i + 1) % order.size()]
		control.focus_neighbor_top = control.get_path_to(previous)
		control.focus_neighbor_bottom = control.get_path_to(next)
		control.focus_previous = control.get_path_to(previous)
		control.focus_next = control.get_path_to(next)
		control.focus_neighbor_left = NodePath(".")
		control.focus_neighbor_right = NodePath(".")


func _on_volume_changed(value: float) -> void:
	GameSettings.set_master_volume(value)
	_refresh_volume_value()


func _on_locale_pressed(locale: String) -> void:
	if not GameSettings.set_locale(locale):
		# 未开放的语种：退回当前语种的按钮，保持单选状态正确。
		_chinese_button.button_pressed = true


func _set_slider_hovered(hovered: bool) -> void:
	_slider_hovered = hovered
	_refresh_volume_label()


func _refresh_volume_label() -> void:
	var active := _volume_slider.has_focus() or _slider_hovered
	_volume_label.add_theme_color_override(&"font_color",
		LABEL_ACTIVE_COLOR if active else LABEL_NORMAL_COLOR)


func _refresh_volume_value() -> void:
	_volume_value.text = str(roundi(_volume_slider.value * 100.0))
