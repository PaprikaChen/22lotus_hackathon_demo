extends Control
## 主菜单：新游戏 / 读取存档 / 退出 / 设置。
##
## 新游戏和读取存档都先去槽位菜单（`SaveManager.slot_menu_mode` 决定它开在
## 哪个模式）。设置不切场景，在本场景上打开 SettingsPanel（音效、语言）。
##
## 三个槽位全空时"读取存档"置灰：没档可读却能点进去是个死路。
##
## 主场景就是主菜单，所以玩家设置（音量、语言）在这里读盘并应用。

const SLOT_MENU_PATH: String = "res://scenes/ui/SaveSlotMenu.tscn"
const GameSettings := preload("res://scripts/globals/game_settings.gd")

const NORMAL_TINT := Color(0.82, 0.82, 0.86, 1.0)
const SELECTED_TINT := Color(1.35, 1.18, 1.42, 1.0)
const DISABLED_TINT := Color(0.34, 0.34, 0.38, 0.7)

## 选中时微微放大，再像呼吸一样缓缓起伏：在 1 + HOVER_EXTRA_SCALE 和
## 1 + HOVER_EXTRA_SCALE + BREATH_SCALE_AMPLITUDE 之间按余弦来回，
## 一个来回 BREATH_PERIOD 秒（约一次平静呼吸）。幅度要小、周期要长——
## 快了或大了看起来就是在颤，不是在呼吸。HOVER_EASE_SPEED 控制滑入/回落的快慢。
const HOVER_EXTRA_SCALE: float = 0.025
const BREATH_SCALE_AMPLITUDE: float = 0.015
const BREATH_PERIOD: float = 4.0
const HOVER_EASE_SPEED: float = 4.0

@onready var _start_button: Button = $MenuButtons/StartNewGameButton
@onready var _load_button: Button = $MenuButtons/LoadGameButton
@onready var _exit_button: Button = $MenuButtons/ExitButton
@onready var _settings_button: Button = $MenuButtons/SettingsButton
@onready var _start_art: CanvasItem = $OptionArt/NewGame
@onready var _load_art: CanvasItem = $OptionArt/LoadGame
@onready var _exit_art: CanvasItem = $OptionArt/Exit
@onready var _settings_art: CanvasItem = $OptionArt/Settings
@onready var _settings_panel: Control = $SettingsPanel

var _buttons: Array[Button] = []
var _art_by_button: Dictionary = {}
var _selected_button: Button = null
## 每个按钮的悬停权重 0..1，平滑过渡，避免放大/回落时跳变。
var _hover_weight_by_button: Dictionary = {}
## 从选中那一刻开始计的呼吸时间，让每次呼吸都从"吸气起点"开始。
var _breath_time: float = 0.0
## 进场前 viewport 的像素对齐设置，离场时原样还回去。
var _previous_snap_controls: bool = true


## 布条立绘是全屏 TextureRect、绕布条中心缩放，缩放时它的原点一直在挪。
## Godot 默认把 Control 原点对齐到整像素（gui/common/snap_controls_to_pixels），
## 于是呼吸时布条每帧左右跳 1 像素——看起来就是在颤。主菜单在场期间关掉对齐，
## 离场还原；不改项目设置，别的界面不受影响。
func _enter_tree() -> void:
	var viewport := get_viewport()
	_previous_snap_controls = viewport.gui_snap_controls_to_pixels
	viewport.gui_snap_controls_to_pixels = false


func _exit_tree() -> void:
	get_viewport().gui_snap_controls_to_pixels = _previous_snap_controls


func _ready() -> void:
	GameSettings.load_and_apply()
	_setup_selection_feedback()
	_start_button.pressed.connect(_on_start_pressed)
	_load_button.pressed.connect(_on_load_pressed)
	_exit_button.pressed.connect(_on_exit_pressed)
	_settings_button.pressed.connect(_settings_panel.open)
	_settings_panel.closed.connect(_settings_button.grab_focus)
	_refresh_load_button()
	_start_button.grab_focus()
	_select_button(_start_button)


func _setup_selection_feedback() -> void:
	_buttons = [_start_button, _load_button, _exit_button, _settings_button]
	_art_by_button = {
		_start_button: _start_art,
		_load_button: _load_art,
		_exit_button: _exit_art,
		_settings_button: _settings_art,
	}
	for button in _buttons:
		button.focus_entered.connect(_select_button.bind(button))
		button.mouse_entered.connect(_focus_from_mouse.bind(button))
		_hover_weight_by_button[button] = 0.0
		# 选项立绘是铺满全屏的 TextureRect，和 MenuButtons 同为全屏兄弟节点，
		# 所以按钮中心就是该字在立绘本地坐标里的位置——以此为缩放中心。
		var art := _art_by_button.get(button) as Control
		if art != null:
			art.pivot_offset = button.position + button.size * 0.5


func _process(delta: float) -> void:
	_breath_time += delta
	# 0 → 1 → 0 的余弦呼吸，从最低点起步，叠在基础放大量之上。
	var breath := 0.5 - 0.5 * cos(TAU * _breath_time / BREATH_PERIOD)
	var selected_scale := HOVER_EXTRA_SCALE + BREATH_SCALE_AMPLITUDE * breath
	var ease_t := 1.0 - exp(-HOVER_EASE_SPEED * delta)
	for button in _buttons:
		var target := 1.0 if (button == _selected_button and not button.disabled) else 0.0
		var weight := lerpf(float(_hover_weight_by_button[button]), target, ease_t)
		_hover_weight_by_button[button] = weight
		var art := _art_by_button.get(button) as Control
		if art != null:
			art.scale = Vector2.ONE * (1.0 + weight * selected_scale)


func _focus_from_mouse(button: Button) -> void:
	if not button.disabled:
		button.grab_focus()


func _select_button(button: Button) -> void:
	if button.disabled:
		return
	if button != _selected_button:
		_breath_time = 0.0
	_selected_button = button
	_refresh_selection_visuals()


func _refresh_selection_visuals() -> void:
	for button in _buttons:
		var art := _art_by_button.get(button) as CanvasItem
		var selected := button == _selected_button and not button.disabled
		if art != null:
			art.modulate = DISABLED_TINT if button.disabled else (SELECTED_TINT if selected else NORMAL_TINT)


## 有任何一个槽位存在就可以读档。用 save_exists() 而不是 get_save_summary()：
## 这里只关心"有没有档"，损坏的档留给槽位菜单去报错。
func _refresh_load_button() -> void:
	var any := false
	for slot_id in range(1, SaveManager.SLOT_COUNT + 1):
		if SaveManager.save_exists(slot_id):
			any = true
			break
	_load_button.disabled = not any
	_load_button.tooltip_text = "" if any else "还没有任何存档"
	# 读取存档置灰时，键盘焦点要直接跨到退出，不能卡在不可聚焦的按钮上。
	var next_after_start := NodePath("../LoadGameButton") if any else NodePath("../ExitButton")
	var previous_before_exit := NodePath("../LoadGameButton") if any else NodePath("../StartNewGameButton")
	_start_button.focus_neighbor_right = next_after_start
	_start_button.focus_neighbor_bottom = next_after_start
	_exit_button.focus_neighbor_left = previous_before_exit
	_exit_button.focus_neighbor_top = previous_before_exit
	_refresh_selection_visuals()


func _on_start_pressed() -> void:
	SaveManager.slot_menu_mode = "new"
	get_tree().change_scene_to_file(SLOT_MENU_PATH)


func _on_load_pressed() -> void:
	SaveManager.slot_menu_mode = "load"
	get_tree().change_scene_to_file(SLOT_MENU_PATH)


func _on_exit_pressed() -> void:
	get_tree().quit()
