extends CanvasLayer
## 拼箱子 · 乐高式试玩原型的外壳（2026-12-15，参考 LEGO Builder's Journey）。
##
## 和 box_assembly_ui.gd 对外接口一致（open / is_open / get_puzzle / `assembled`），
## 以后要换进 courtyard_03 只需把场景里的脚本换掉。判定和画面在 box_lego_puzzle_3d.gd。
##
## 操作（灰盒，终稿可改）：
##   · 左键点木块：拿起，木块跟着鼠标走；再点左键：放下（能吸附就自己卡进去）
##   · 转动用 WASD（方向键同）：A/D 绕竖轴转 90°，W/S 翻面（allow_flip 开时）。
##     右下角的按键示意图（box_key_legend.gd）画出每个键对应的转法，按下时跟着动。
##     （allow_flip 关 = 只有 A/D、开局都立着的简单版）
##   · 右键 / Esc：手里的放回原处
## 输入直接读鼠标和按键事件，不新增 InputMap 动作。
## 职责边界：拼好只发 `assembled`，不写 Flag；后果由 StoryDirector 决定。文字全是占位。

signal assembled

const Puzzle := preload("res://scripts/ui/box_lego_puzzle_3d.gd")
const KeyLegend := preload("res://scripts/ui/box_key_legend.gd")
const ToonStyle := preload("res://scripts/ui/box_toon_style.gd")
const INK_FONT := preload("res://assets/fonts/汇文明朝体.otf")
## 冷墨界面的字色（灰蓝白，和关卡里的旁白一个调子）。
const INK_TEXT := Color(0.76, 0.79, 0.86)

const LOCK_SOURCE := &"box_assembly"
## 放在装配位附近却没吸上几次后冒心声 / 亮墨记。
const HINT_THOUGHT_AT := 2
const HINT_MARKS_AT := 4

@export var player_path: NodePath
## 开 = 有翻面、开局木块躺着 / 倒着（难）；关 = 只转竖轴、开局都立着（易）。
@export var allow_flip: bool = true
@export_multiline var hint_text: String = "左键拿起 / 放下 · 右键放回原处"
@export_multiline var hint_text_flip: String = "左键拿起 / 放下 · 右键放回原处"
@export var thought_orientation: String = "位置差不多了……是不是方向不对？"
@export var thought_marks: String = "木头上……好像有墨写的记号？"
@export var thought_unsupported: String = "两边还没立起来，它没处搭。"
## 装齐后的心声。山鸟图案已从真模型版去掉，原来那句“……又是这只山鸟。”先删（2026-12-16）；留空 = 不说话。
@export var thought_complete: String = ""
@export_range(0.0, 5.0, 0.1) var finish_hold: float = 2.2
## 三渲二风格（2026-12-16 原型，见 box_toon_style.gd）：off = 原来的写实光照。
@export_enum("off", "night", "pastel", "blend", "dusk", "dusk_grey", "card_a", "card_b", "dread", "dread_toon") var toon_style: String = "off"

var _root: Control = null
var _container: SubViewportContainer = null
var _viewport: SubViewport = null
var _puzzle: Node3D = null
var _thought: Label = null
var _open: bool = false
var _misses: int = 0
var _legend: Control = null


func _ready() -> void:
	layer = 70
	visible = false


func is_open() -> bool:
	return _open


func get_puzzle() -> Node3D:
	return _puzzle


func get_key_legend() -> Control:
	return _legend


func get_thought_text() -> String:
	return _thought.text if _thought != null else ""


func open() -> void:
	if _open:
		return
	_open = true
	_misses = 0
	_build()
	visible = true
	var player := get_node_or_null(player_path)
	if player != null and player.has_method("lock_input"):
		player.lock_input(LOCK_SOURCE)


func _close() -> void:
	_open = false
	visible = false
	var player := get_node_or_null(player_path)
	if player != null and player.has_method("unlock_input"):
		player.unlock_input(LOCK_SOURCE)
	_root.queue_free()
	_root = null
	_puzzle = null
	_legend = null
	assembled.emit()


func _build() -> void:
	if _root != null:
		_root.queue_free()
	var size := get_viewport().get_visible_rect().size
	_root = Control.new()
	_root.size = size
	add_child(_root)
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.size = size
	_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_container.add_child(_viewport)
	_puzzle = Puzzle.new()
	_puzzle.flip_enabled = allow_flip
	_puzzle.toon_style = StringName(toon_style)
	_viewport.add_child(_puzzle)
	_container.gui_input.connect(_on_gui_input)
	_puzzle.near_but_wrong.connect(_on_near_but_wrong)
	_puzzle.completed.connect(_on_completed)
	var ink := ToonStyle.ui_theme(StringName(toon_style)) == &"ink"
	_legend = KeyLegend.new()
	_legend.flip_enabled = allow_flip
	_root.add_child(_legend)
	_legend.ink_theme = ink
	if ink:
		# 暗夜：提示放进上边的电影黑边里，心声放进下边的黑边里；示意图贴在画面右下角、黑边上方。
		var bar := size.y * 0.109
		_legend.position = Vector2(size.x - _legend.size.x - 40, size.y - bar - _legend.size.y - 12)
		_root.add_child(_ink_label(_label(hint_text_flip if allow_flip else hint_text, bar * 0.5 - 20), 22, 0.7))
		_thought = _ink_label(_label("", size.y - bar * 0.5 - 22), 28, 1.0)
	else:
		_legend.position = size - _legend.size - Vector2(28, 28)
		_root.add_child(_label(hint_text_flip if allow_flip else hint_text, 28.0))
		_thought = _label("", size.y - 120.0)
	_root.add_child(_thought)


func _on_near_but_wrong(_id: StringName, reason: StringName) -> void:
	if reason == &"unsupported":
		_say(thought_unsupported)
		return
	_misses += 1
	if _misses == HINT_THOUGHT_AT:
		_say(thought_orientation)
	elif _misses == HINT_MARKS_AT:
		_say(thought_marks)
		_puzzle.emphasize_marks()


func _on_completed() -> void:
	_say(thought_complete)
	await get_tree().create_timer(finish_hold).timeout
	if _open:
		_close()


# --- 输入 ---------------------------------------------------------------

func _on_gui_input(event: InputEvent) -> void:
	if _puzzle == null or _puzzle.is_complete():
		return
	var cam: Camera3D = _puzzle.get_camera()
	var motion := event as InputEventMouseMotion
	if motion != null:
		_puzzle.hover_ray(cam.project_ray_origin(motion.position), cam.project_ray_normal(motion.position))
		return
	var button := event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	match button.button_index:
		MOUSE_BUTTON_LEFT:
			if _puzzle.get_held() != &"":
				_puzzle.place()
			else:
				var origin := cam.project_ray_origin(button.position)
				var dir := cam.project_ray_normal(button.position)
				var hit: StringName = _puzzle.piece_at_ray(origin, dir)
				if hit != &"" and _puzzle.pick(hit):
					_puzzle.hover_ray(origin, dir)
		MOUSE_BUTTON_RIGHT:
			_puzzle.cancel()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not _open or _puzzle == null or key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_ESCAPE:
			_puzzle.cancel()
		KEY_A, KEY_LEFT:
			_key_rotate(true, -1)
		KEY_D, KEY_RIGHT:
			_key_rotate(true, 1)
		KEY_W, KEY_UP:
			_key_rotate(false, -1)
		KEY_S, KEY_DOWN:
			_key_rotate(false, 1)
		_:
			return
	get_viewport().set_input_as_handled()


## 按键转一档：横 = 绕竖轴，竖 = 翻面；转成了示意图也跟着动一下。
func _key_rotate(horizontal: bool, turns: int) -> void:
	var ok: bool = _puzzle.rotate_held(turns) if horizontal else _puzzle.flip_held(turns)
	if ok and _legend != null:
		_legend.pulse(horizontal, turns)


func _process(_delta: float) -> void:
	if _legend == null or _puzzle == null:
		return
	var on: bool = _puzzle.get_held() != &"" and not _puzzle.is_complete()
	if _legend.enabled != on:
		_legend.enabled = on


# --- 文字 ---------------------------------------------------------------

func _say(text: String) -> void:
	if _thought == null:
		return
	_thought.text = text
	_thought.modulate.a = 0.0
	create_tween().tween_property(_thought, "modulate:a", 1.0, 0.2)


func _ink_label(label: Label, font_size: int, alpha: float) -> Label:
	label.add_theme_font_override(&"font", INK_FONT)
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", Color(INK_TEXT, alpha))
	label.size.y = font_size + 16
	return label


func _label(text: String, y: float) -> Label:
	var label := Label.new()
	label.text = text
	label.position = Vector2(0, y)
	label.size = Vector2(get_viewport().get_visible_rect().size.x, 40)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
