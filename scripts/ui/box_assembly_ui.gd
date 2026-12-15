extends CanvasLayer
## courtyard_03 回程墙下拼箱子：3D 榫卯灰盒（2026-12-15 定）。
##
## 本脚本是外壳：开关界面、锁玩家输入、把鼠标 / 键盘翻译成 box_puzzle_3d.gd 的操作、
## 显示操作说明和丽娘的心声提示。判定、画面、反馈都在 box_puzzle_3d.gd。
##
## 操作（灰盒，终稿可改）：
##   · 镜头固定；点任意木块选中（选中的发亮、脚下有落点影子）
##   · 拖木块：在桌面平面上挪（一格一格走，撞上就停）；滚轮：抬高 / 放低
##   · 右下角旋转球：在球上拖只转选中的那块（横拖绕竖轴、竖拖绕横轴，松手吸附 90°）；
##     点球四周的箭头直接转 90°；Q/E、R/F 同
##   · 点空白 / 右键：放下（木块往下落，落进榫眼正好对上也算装上）
## 输入直接读鼠标和按键事件，不新增 InputMap 动作。
##
## 职责边界（同 RotaryLockUI）：拼好只发 `assembled`，不写 Flag、不碰箱子；
## 后果由 StoryDirector 决定。3D 世界在每次 `open()` 时现建。所有文字是占位，终稿归用户。

signal assembled

const Puzzle := preload("res://scripts/ui/box_puzzle_3d.gd")
const RotateBall := preload("res://scripts/ui/box_rotate_ball.gd")

const LOCK_SOURCE := &"box_assembly"
## 旋转球每拖一像素转多少弧度（松手吸附到最近的 90°）。
const ROTATE_RADIANS_PER_PIXEL := 0.012
## 撞几次给哪一级提示。
const HINT_THOUGHT_AT := 3
const HINT_MARKS_AT := 6

@export var player_path: NodePath
@export_multiline var hint_text: String = "点木块选中 · 拖木块在桌面上挪 · 滚轮抬高 / 放低 · 拖右下角的球转动选中的木块（点箭头转 90°）· 点空白或右键放下"
## 心声提示（占位，终稿归用户）。
@export var thought_clash: String = "卡住了……换个方向，或者换一面试试？"
@export var thought_marks: String = "木头上……好像有墨写的记号？"
@export var thought_unsupported: String = "两边还没立起来，它没处搭。"
@export var thought_complete: String = "……又是这只山鸟。"
## 装齐后停多久再收界面（锁死演出在这段时间里放）。
@export_range(0.0, 5.0, 0.1) var finish_hold: float = 2.2

var _root: Control = null
var _container: SubViewportContainer = null
var _viewport: SubViewport = null
var _puzzle: Node3D = null
var _thought: Label = null
var _open: bool = false
var _drag_mode: String = ""   # "move" / "rotate"
var _drag_accum: Vector2 = Vector2.ZERO
var _drag_plane_y: float = 0.0
var _drag_start_offset: Vector3i = Vector3i.ZERO
var _drag_start_point: Vector3 = Vector3.ZERO
var _ball: Control = null


func _ready() -> void:
	layer = 70
	visible = false


func is_open() -> bool:
	return _open


## 测试用：直接调 3D 谜题的公开方法。
func get_puzzle() -> Node3D:
	return _puzzle


## 测试用：旋转球控件。
func get_rotate_ball() -> Control:
	return _ball


func get_thought_text() -> String:
	return _thought.text if _thought != null else ""


func open() -> void:
	if _open:
		return
	_open = true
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
	_ball = null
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
	_viewport.add_child(_puzzle)
	_container.gui_input.connect(_on_gui_input)
	_puzzle.clashed.connect(_on_clashed)
	_puzzle.unsupported.connect(func(_id: StringName) -> void: _say(thought_unsupported))
	_puzzle.completed.connect(_on_completed)
	_ball = RotateBall.new()
	_ball.radians_per_pixel = ROTATE_RADIANS_PER_PIXEL
	_root.add_child(_ball)
	_ball.position = size - _ball.size - Vector2(36, 36)
	_ball.live.connect(_on_ball_live)
	_ball.released.connect(_on_ball_released)
	_ball.stepped.connect(_on_ball_stepped)
	_root.add_child(_label(hint_text, 28.0))
	_thought = _label("", size.y - 120.0)
	_root.add_child(_thought)


func _on_clashed(_id: StringName, _cells: Array) -> void:
	var count: int = _puzzle.clash_count
	if count == HINT_THOUGHT_AT:
		_say(thought_clash)
	elif count == HINT_MARKS_AT:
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
	var button := event as InputEventMouseButton
	if button != null:
		_on_button(button)
		return
	var motion := event as InputEventMouseMotion
	if motion != null and _drag_mode != "":
		_on_drag(motion)


func _on_button(button: InputEventMouseButton) -> void:
	if not button.pressed:
		if button.button_index == MOUSE_BUTTON_LEFT:
			_end_drag()
		return
	match button.button_index:
		MOUSE_BUTTON_RIGHT:
			_puzzle.set_live_rotation(Vector3.UP, 0.0)
			_drag_mode = ""
			_puzzle.release()
		MOUSE_BUTTON_WHEEL_UP:
			_puzzle.move_selected(Vector3i.UP)
		MOUSE_BUTTON_WHEEL_DOWN:
			_puzzle.move_selected(Vector3i.DOWN)
		MOUSE_BUTTON_LEFT:
			_begin_drag(button.position)


## 按下左键：点到木块 = 选中并开始拖动；点空白 = 放下选中的那块。
func _begin_drag(at: Vector2) -> void:
	var cam: Camera3D = _puzzle.get_camera()
	var hit: StringName = _puzzle.piece_at_ray(cam.project_ray_origin(at), cam.project_ray_normal(at))
	_drag_mode = ""
	if hit != &"":
		_puzzle.select(hit)
		_drag_mode = "move"
		_drag_plane_y = _puzzle.piece_grid_position(hit).y
		_drag_start_offset = _puzzle.get_offset(hit)
		_drag_start_point = _plane_point(at, _drag_plane_y)
	else:
		_puzzle.release()


func _on_drag(motion: InputEventMouseMotion) -> void:
	if _drag_mode != "move":
		return
	var p := _plane_point(motion.position, _drag_plane_y)
	if not p.is_finite() or not _drag_start_point.is_finite():
		return
	var d := (p - _drag_start_point) / Puzzle.CELL
	var desired: Vector3i = _drag_start_offset + Vector3i(roundi(d.x), 0, roundi(d.z))
	_puzzle.slide_toward(desired)


func _end_drag() -> void:
	_drag_mode = ""


# 旋转球：横 = 绕竖轴，竖 = 绕镜头的“右”（吸附到世界轴）。
func _ball_axis(horizontal: bool) -> Vector3i:
	return Vector3i.UP if horizontal else _puzzle.camera_axis("right")


func _on_ball_live(horizontal: bool, pixels: float) -> void:
	if _puzzle == null:
		return
	_puzzle.set_live_rotation(Vector3(_ball_axis(horizontal)), pixels * ROTATE_RADIANS_PER_PIXEL)


func _on_ball_released(horizontal: bool, pixels: float) -> void:
	if _puzzle == null:
		return
	_puzzle.set_live_rotation(Vector3.UP, 0.0)
	var turns := roundi(pixels * ROTATE_RADIANS_PER_PIXEL / (PI * 0.5))
	_puzzle.rotate_selected(_ball_axis(horizontal), turns)


func _on_ball_stepped(horizontal: bool, turns: int) -> void:
	if _puzzle != null:
		_puzzle.rotate_selected(_ball_axis(horizontal), turns)


func _process(_delta: float) -> void:
	if _ball == null or _puzzle == null:
		return
	var on: bool = _puzzle.get_selected() != &"" and not _puzzle.is_complete()
	if _ball.enabled != on:
		_ball.enabled = on
		if not on:
			_ball.cancel()
			_puzzle.set_live_rotation(Vector3.UP, 0.0)


## 屏幕点投到高度 y 的水平面上（世界坐标）；平行时返回 INF 向量。
func _plane_point(at: Vector2, y: float) -> Vector3:
	var cam: Camera3D = _puzzle.get_camera()
	var hit = Plane(Vector3.UP, y).intersects_ray(cam.project_ray_origin(at), cam.project_ray_normal(at))
	return hit if hit != null else Vector3.INF


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not _open or _puzzle == null or key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_Q:
			_puzzle.rotate_selected(Vector3i.UP, 1)
		KEY_E:
			_puzzle.rotate_selected(Vector3i.UP, -1)
		KEY_R:
			_puzzle.rotate_selected(_puzzle.camera_axis("right"), -1)
		KEY_F:
			_puzzle.rotate_selected(_puzzle.camera_axis("right"), 1)
		_:
			return
	get_viewport().set_input_as_handled()


# --- 文字 ---------------------------------------------------------------

func _say(text: String) -> void:
	if _thought == null:
		return
	_thought.text = text
	_thought.modulate.a = 0.0
	create_tween().tween_property(_thought, "modulate:a", 1.0, 0.2)


func _label(text: String, y: float) -> Label:
	var label := Label.new()
	label.text = text
	label.position = Vector2(0, y)
	label.size = Vector2(get_viewport().get_visible_rect().size.x, 40)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
