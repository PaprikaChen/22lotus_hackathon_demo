extends "res://scripts/ui/hallway_lesson_hint.gd"
## 皮影戏第一幕的操作教学，画法沿用游廊追逐的提示（莲花标题 + 键帽 + 金点引导线，
## 学会后只留底边短句）。只看关卡状态、只负责画，不改摆放和移动规则。
##   先空着：亮起后等 `appear_delay` 秒，让人先看一眼戏台，再出提示和船影。
##   摆放：讲「按住左键拖动」，金点从书里的船引到她脚下，落点浮着淡淡的船影；
##         拿起过一次后收成短句，依次提醒船 → 鱼 → 点开演。
##   开演：讲左右键，走动后收成短句，往右走出一段就不再提示。

enum Step { NONE, DRAG, BOAT, FISH, START, WALK, EXIT }

const BOAT_ID: StringName = &"a1_boat"
const TITLE_DRAG: String = "摆 放 皮 影"
const TITLE_WALK: String = "左 右 行 走"
const REMINDERS: Dictionary = {
	Step.BOAT: "把船拖到她脚下",
	Step.FISH: "把鱼拖到水里，放在哪里都可以",
	Step.START: "都摆好了，点“开演”",
	Step.EXIT: "按 D 或 → 一直向右走，进入下一幕",
}
## 船图中心到帆中央（画布像素）。
const SAIL_OFFSET: Vector2 = Vector2(150.0, -60.0)
## 走出这么远（世界像素）就当学会了。
const WALK_DONE_DISTANCE: float = 320.0
const WALK_START_DISTANCE: float = 24.0

## 戏台亮起、可以动手之后，过多久才出提示（秒）。
var appear_delay: float = 2.0

var _level: ShadowPlayCollageLevel = null
var _step: Step = Step.NONE
var _waited: float = 0.0
var _picked_once: bool = false
var _walked: bool = false
var _start_x: float = NAN
var _ghost: Sprite2D = null
var _top_wash := GradientTexture2D.new()
var _bottom_wash := GradientTexture2D.new()


func setup(level: ShadowPlayCollageLevel) -> void:
	_level = level
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_fill_wash(_top_wash, [0.0, 0.26, 0.46], [0.86, 0.62, 0.0])
	_fill_wash(_bottom_wash, [0.60, 0.78, 1.0], [0.0, 0.78, 0.96])
	set_process(true)


func get_step() -> Step:
	return _step


func _process(delta: float) -> void:
	_elapsed += delta
	var next: Step = _current_step()
	if next != _step:
		_step = next
		_elapsed = 0.0
		visible = next != Step.NONE
	modulate.a = minf(1.0, _elapsed / 0.3)
	_update_ghost()
	queue_redraw()


func _current_step() -> Step:
	var board: CollageBoard = _level.get_board()
	if _level.get_current_stage_number() != 1 or board == null:
		queue_free()
		return Step.NONE
	if _level.is_playing():
		return _walk_step()
	if not board.is_active() or _level.is_transitioning():
		return Step.NONE
	_picked_once = _picked_once or board.get_dragging() != null  # 等的时候自己拿起过，就不再从头讲
	_waited += get_process_delta_time()
	if _waited < appear_delay:
		return Step.NONE
	if not _picked_once:
		return Step.DRAG
	if not board.get_piece(BOAT_ID).is_placed():
		return Step.BOAT
	return Step.START if board.is_ready_to_finish() else Step.FISH


func _walk_step() -> Step:
	var x: float = (_level.get_node(^"Player") as Node2D).global_position.x
	if is_nan(_start_x):
		_start_x = x
	_walked = _walked or absf(x - _start_x) > WALK_START_DISTANCE
	if not _walked:
		return Step.WALK
	if x - _start_x > WALK_DONE_DISTANCE:
		queue_free()
		return Step.NONE
	return Step.EXIT


## 落点上的船影：告诉玩家"合适的位置"在哪，船摆好就收走。
func _update_ghost() -> void:
	var wanted: bool = _step == Step.DRAG or _step == Step.BOAT
	if not wanted:
		if _ghost != null:
			_ghost.queue_free()
			_ghost = null
		return
	var board: CollageBoard = _level.get_board()
	if _ghost == null:
		var boat: CollagePiece = board.get_piece(BOAT_ID)
		_ghost = Sprite2D.new()
		_ghost.name = "BoatGhost"
		_ghost.texture = (boat.get_node(^"Sprite") as Sprite2D).texture
		_ghost.position = _boat_slot().position
		_ghost.z_index = boat.stage_z
		board.add_child(_ghost)
	_ghost.modulate = Color(1.0, 0.92, 0.75, 0.5 + 0.14 * sin(_elapsed * 3.0))


func _boat_slot() -> CollageSlot:
	return _level.get_board().get_slot(StringName("slot_%s" % BOAT_ID))


func _draw() -> void:
	match _step:
		Step.DRAG:
			_draw_drag_lesson()
		Step.WALK:
			_draw_walk_lesson()
		Step.NONE:
			return
		_:
			# 写在画面下方的黑边里，不挡戏台和书。
			var at := Vector2(size.x * 0.5, size.y - 20.0)
			var message: String = REMINDERS[_step]
			_caption(message, at, 22, PAPER)
			_wings(at, FACE.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x * 0.5 + 26.0)
	if _step == Step.DRAG or _step == Step.BOAT:
		_draw_boat_trace()


func _draw_drag_lesson() -> void:
	draw_texture_rect(_top_wash, Rect2(Vector2.ZERO, size), false)
	var x: float = size.x * 0.5
	var y: float = 108.0 + 8.0 * exp(-_elapsed * 14.0)
	_wings(Vector2(x, y), 125.0)
	_caption(TITLE_DRAG, Vector2(x, y), 38, PAPER)
	y += 74.0
	_caption("按住", Vector2(x - 206.0, y), 25, PAPER)
	_mouse(Vector2(x - 148.0, y))
	_caption("鼠标左键，把皮影拖到戏台上", Vector2(x + 50.0, y), 25, PAPER)


func _draw_walk_lesson() -> void:
	draw_texture_rect(_bottom_wash, Rect2(Vector2.ZERO, size), false)
	var x: float = size.x * 0.5
	var y: float = size.y - 150.0 + 8.0 * exp(-_elapsed * 14.0)
	_wings(Vector2(x, y), 125.0)
	_caption(TITLE_WALK, Vector2(x, y), 38, PAPER)
	y += 72.0
	_key(Vector2(x - 268.0, y), 54, "A")
	_caption("或", Vector2(x - 215.0, y), 22, GOLD)
	_key(Vector2(x - 162.0, y), 54, "←")
	_caption("向左", Vector2(x - 90.0, y), 25, PAPER)
	_key(Vector2(x + 62.0, y), 54, "D")
	_caption("或", Vector2(x + 115.0, y), 22, GOLD)
	_key(Vector2(x + 168.0, y), 54, "→")
	_caption("向右", Vector2(x + 240.0, y), 25, PAPER)
	var hip: Vector2 = (_level.get_node(^"Player") as Node2D).get_global_transform_with_canvas().origin
	hip.y -= 120.0
	_dots(hip + Vector2(80.0, 0.0), hip + Vector2(370.0, 0.0), 0.0)
	_dots(hip + Vector2(-80.0, 0.0), hip + Vector2(-230.0, 0.0), 0.0)


## 从船帆（在书里或正拖着）引到船影的帆上：她的脚被书挡着，帆才看得见。
func _draw_boat_trace() -> void:
	var boat: CollagePiece = _level.get_board().get_piece(BOAT_ID)
	var from: Vector2 = boat.get_global_transform_with_canvas() * SAIL_OFFSET
	var to: Vector2 = _boat_slot().get_global_transform_with_canvas() * SAIL_OFFSET
	if from.distance_to(to) > 60.0:
		_dots(from, to, 90.0)


func _dots(from: Vector2, to: Vector2, arc: float) -> void:
	var phase: float = fmod(_elapsed * 0.78, 1.0)
	for i: int in 25:
		var t: float = i / 24.0
		var p: Vector2 = from.lerp(to, t) + Vector2(0.0, -4.0 * arc * t * (1.0 - t))
		var shine: float = maxf(0.0, 1.0 - absf(phase - t) * 6.0)
		draw_circle(p, 4.5 + shine * 4.0, Color(INK, 0.6), true, -1.0, true)
		draw_circle(p, 2.0 + shine * 2.0, GOLD.lerp(PAPER, shine), true, -1.0, true)
	draw_arc(to, 8.0 + phase * 13.0, 0.0, TAU, 40, Color(PAPER, 1.0 - phase), 1.8, true)


## 小鼠标：左键涂红。
func _mouse(center: Vector2) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = PAPER
	box.border_color = INK
	box.set_border_width_all(2)
	box.set_corner_radius_all(16)
	var rect := Rect2(center - Vector2(16.0, 23.0), Vector2(32.0, 46.0))
	draw_style_box(box, rect)
	var left := StyleBoxFlat.new()
	left.bg_color = Color("a8423c")
	left.corner_radius_top_left = 14
	draw_style_box(left, Rect2(rect.position + Vector2(2.0, 2.0), Vector2(13.0, 17.0)))
	draw_line(rect.position + Vector2(2.0, 20.0), rect.position + Vector2(30.0, 20.0), INK, 1.5)
	draw_line(rect.position + Vector2(16.0, 2.0), rect.position + Vector2(16.0, 20.0), INK, 1.5)


func _fill_wash(wash: GradientTexture2D, offsets: Array, alphas: Array) -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	var colors := PackedColorArray()
	for alpha: float in alphas:
		colors.append(Color(Color("120c18"), alpha))
	gradient.colors = colors
	wash.gradient = gradient
	wash.fill_from = Vector2(0.5, 0.0)
	wash.fill_to = Vector2(0.5, 1.0)
	wash.height = 512
