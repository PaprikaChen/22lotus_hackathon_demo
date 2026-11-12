class_name CollageWhitebox
extends LevelBase
## 皮影拼贴白盒验证房（调参台，不是正式关卡；色块代替美术）。
##
## 按已定方案演一条压缩版十幕曲线：
##   一 全由你摆 → 二 一半已摆好 → 四 爸爸已在台上（锁定） →
##   五 灰衣（拖到人物身上换装 + 怀孕；从此不能往左） →
##   六/七 每幕一扇窗（放下后戏幕多一层框） → 十 素材栏为空，直接开演。
## 每幕流程：素材栏升起 → 摆放（玩家锁住）→ 摆好收栏 → 开演（可走）→ 出口换幕。
## 摆在不同落点会改变演出：零件在玩家走过它时才"活"一下，落点不同，时机就不同。
##
## 手动：鼠标左键拖零件；A/D 走；N 跳到下一幕；R 重演本幕。
## headless 由 `tests/test_collage.gd` 驱动断言。
## 文案（除已定的回头提示外）都是灰盒占位，不是正式台词。

const PLACEMENT_LOCK: StringName = &"collage_placement"
const TRANSITION_LOCK: StringName = &"collage_transition"
const BACKTRACK_HINT: String = "戏文里，没有回头这一折。"
const STAGE_RECT: Rect2 = Rect2(60.0, 40.0, 1352.0, 620.0)
const TRAY_HEIGHT: float = 170.0
const DRESS_ID: StringName = &"grey_dress"
const WINDOW_ID: StringName = &"window"

## 每幕：title / allow_left / has_exit / pieces。
## piece：id, label, color, size, slots=[[slot_id, Vector2]], preset=slot_id（预放即锁定）。
## 特殊 slot 位置字符串："mom" = 人物身上；"center" = 戏台中心（窗）。
const ACTS: Array[Dictionary] = [
	{
		"title": "一 · 全由你摆", "allow_left": true, "has_exit": true,
		"pieces": [
			{"id": &"boat", "label": "船", "color": Color(0.45, 0.3, 0.25), "size": Vector2(200, 60),
				"slots": [[&"boat_near", Vector2(420, 610)], [&"boat_far", Vector2(980, 610)]]},
			{"id": &"fish", "label": "鱼", "color": Color(0.2, 0.25, 0.3), "size": Vector2(110, 70),
				"slots": [[&"fish_left", Vector2(560, 470)], [&"fish_mid", Vector2(820, 430)],
					[&"fish_right", Vector2(1150, 480)]]},
			{"id": &"mountain", "label": "山", "color": Color(0.4, 0.5, 0.45), "size": Vector2(240, 180),
				"slots": [[&"mountain_left", Vector2(380, 220)], [&"mountain_right", Vector2(1080, 200)]]},
		],
	},
	{
		"title": "二 · 一半已摆好", "allow_left": true, "has_exit": true,
		"pieces": [
			{"id": &"mountain", "label": "山", "color": Color(0.4, 0.5, 0.45), "size": Vector2(240, 180),
				"slots": [[&"mountain_fixed", Vector2(1000, 200)]], "preset": &"mountain_fixed"},
			{"id": &"rock", "label": "石", "color": Color(0.3, 0.3, 0.33), "size": Vector2(140, 160),
				"slots": [[&"rock_fixed", Vector2(300, 560)]], "preset": &"rock_fixed"},
			{"id": &"cloud", "label": "云", "color": Color(0.6, 0.35, 0.4), "size": Vector2(220, 90),
				"slots": [[&"cloud_left", Vector2(420, 130)], [&"cloud_right", Vector2(760, 110)]]},
			{"id": &"bridge", "label": "桥", "color": Color(0.35, 0.4, 0.5), "size": Vector2(240, 80),
				"slots": [[&"bridge_near", Vector2(640, 610)], [&"bridge_far", Vector2(1020, 610)]]},
		],
	},
	{
		"title": "四 · 爸爸已在台上（锁定）", "allow_left": true, "has_exit": true,
		"pieces": [
			{"id": &"dad", "label": "爸爸", "color": Color(0.15, 0.15, 0.15), "size": Vector2(70, 190),
				"slots": [[&"dad_fixed", Vector2(260, 555)]], "preset": &"dad_fixed"},
			{"id": &"tree", "label": "树", "color": Color(0.3, 0.42, 0.35), "size": Vector2(170, 240),
				"slots": [[&"tree_fixed", Vector2(520, 300)]], "preset": &"tree_fixed"},
			{"id": &"lantern", "label": "灯", "color": Color(0.5, 0.5, 0.55), "size": Vector2(70, 120),
				"slots": [[&"lantern_near", Vector2(700, 590)], [&"lantern_far", Vector2(1100, 590)]]},
		],
	},
	{
		"title": "五 · 灰衣", "allow_left": false, "has_exit": true,
		"pieces": [
			{"id": &"dad", "label": "爸爸", "color": Color(0.15, 0.15, 0.15), "size": Vector2(70, 190),
				"slots": [[&"dad_fixed", Vector2(260, 555)]], "preset": &"dad_fixed"},
			{"id": &"pavilion", "label": "亭", "color": Color(0.3, 0.3, 0.3), "size": Vector2(300, 220),
				"slots": [[&"pavilion_fixed", Vector2(980, 420)]], "preset": &"pavilion_fixed"},
			{"id": DRESS_ID, "label": "灰衣", "color": Color(0.62, 0.62, 0.64), "size": Vector2(70, 120),
				"slots": [[&"on_mom", "mom"]]},
		],
	},
	{
		"title": "六 · 一扇窗", "allow_left": false, "has_exit": true,
		"pieces": [{"id": WINDOW_ID, "label": "窗", "slots": [[&"window_slot", "center"]]}],
	},
	{
		"title": "七 · 又一扇窗", "allow_left": false, "has_exit": true,
		"pieces": [{"id": WINDOW_ID, "label": "窗", "slots": [[&"window_slot", "center"]]}],
	},
	{
		"title": "十 · 素材栏为空", "allow_left": false, "has_exit": false,
		"pieces": [],
	},
]

@export var fade_duration: float = 0.35
@export var exit_x: float = 1340.0
@export var frame_step: float = 70.0
## 素材栏升降 / 吸附 / 收栏停顿的时长倍率；测试设 0 = 全部瞬时。
@export var board_timing_scale: float = 1.0

@onready var _player_node: Player = $Player as Player
@onready var _ratchet: RatchetWall = $RatchetWall as RatchetWall
@onready var _stage: Node2D = $Stage
@onready var _frames: Node2D = $Frames
@onready var _mom: Node2D = $Player/MomVisual
@onready var _mom_body: ColorRect = $Player/MomVisual/Body
@onready var _mom_belly: ColorRect = $Player/MomVisual/Belly
@onready var _title: Label = $Hud/Title
@onready var _info: Label = $Hud/Info
@onready var _hint: Label = $Hud/Hint
@onready var _debug: Label = $Hud/Debug
@onready var _fade: ScreenFade = $ScreenFade as ScreenFade

var _board: CollageBoard = null
var _act: int = -1
var _playing: bool = false
var _transitioning: bool = false
var _frame_depth: int = 0
var _mom_grey: bool = false
var _hint_shown: bool = false
var _hint_tween: Tween = null
var _reacted: Dictionary = {}
var _last_debug_state: String = ""


func on_level_started() -> void:
	for node_name: String in ["PlayerVisual", "Visual"]:
		var original: CanvasItem = _player_node.get_node_or_null(node_name) as CanvasItem
		if original != null:
			original.visible = false
	_hint.modulate.a = 0.0
	_ratchet.backtrack_attempted.connect(_on_backtrack_attempted)
	start_act.call_deferred(0)


# --- Public API（测试用） -------------------------------------------------------

func start_act(index: int) -> void:
	if index < 0 or index >= ACTS.size():
		return
	_act = index
	_playing = false
	_reacted.clear()
	# 开幕状态只由幕序决定（跳幕 / 重演都一致）：灰衣幕之后人物已是灰衣，
	# 第六幕起每多一幕，台上就多一层前面幕留下的窗。
	_set_mom_grey(index > 3)
	_frame_depth = maxi(0, index - 4)
	_rebuild_frames()
	_player_node.lock_input(PLACEMENT_LOCK)
	_player_node.set_spawn_point(_spawn_position(ACTS[index]))
	_player_node.respawn()
	_ratchet.armed = not bool(ACTS[index]["allow_left"])
	_ratchet.reset_progress()
	_build_board(ACTS[index])
	_title.text = "%s  [%d/%d]" % [ACTS[index]["title"], index + 1, ACTS.size()]
	_info.text = "拖动下方素材到台上（靠近合法位置会吸附）。" if not _board_is_empty(ACTS[index]) \
		else "无可摆放，直接开演。"
	_board.begin_placement()


func get_board() -> CollageBoard:
	return _board


func get_act_index() -> int:
	return _act


func is_playing() -> bool:
	return _playing


func get_frame_depth() -> int:
	return _frame_depth


func is_mom_grey() -> bool:
	return _mom_grey


func is_hint_shown() -> bool:
	return _hint_shown


func get_reacted_pieces() -> Array:
	return _reacted.keys()


# --- Flow ----------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	_update_debug()
	if not _playing or _transitioning:
		return
	_react_pieces()
	if bool(ACTS[_act]["has_exit"]) and _player_node.global_position.x >= exit_x:
		_advance()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or _transitioning:
		return
	if key.keycode == KEY_N:
		_advance()
	elif key.keycode == KEY_R:
		_transition_to(_act)


func _advance() -> void:
	if _act + 1 < ACTS.size():
		_transition_to(_act + 1)


func _transition_to(index: int) -> void:
	_transitioning = true
	_playing = false
	_player_node.lock_input(TRANSITION_LOCK)
	await _fade.fade_out(fade_duration)
	start_act(index)
	await _fade.fade_in(fade_duration)
	_player_node.unlock_input(TRANSITION_LOCK)
	_transitioning = false


func _on_placement_finished(placements: Dictionary) -> void:
	_player_node.unlock_input(PLACEMENT_LOCK)
	_playing = true
	var parts: PackedStringArray = []
	for piece_id: Variant in placements.keys():
		parts.append("%s→%s" % [piece_id, placements[piece_id]])
	var exit_note: String = "走到右端换幕。" if bool(ACTS[_act]["has_exit"]) else "（终幕，无出口）"
	_info.text = "开演。本幕摆法：%s\n%s" % [", ".join(parts) if not parts.is_empty() else "—", exit_note]


func _on_piece_placed(piece: CollagePiece, _slot: CollageSlot) -> void:
	if piece.piece_id == DRESS_ID:
		piece.visible = false
		_set_mom_grey(true)
	elif piece.piece_id == WINDOW_ID:
		piece.visible = false
		_frame_depth += 1
		_rebuild_frames()


func _on_locked_piece_touched(piece: CollagePiece) -> void:
	_info.text = "[锁定] %s 已经摆好，拖不动。" % piece.piece_id


func _on_backtrack_attempted(count: int) -> void:
	if not _hint_shown:
		_hint_shown = true
		_flash_hint(BACKTRACK_HINT)
	else:
		_info.text = "[灰盒] 第 %d 次想回头 → 这里将来接「转到幕后、爸爸的手」。" % count


## 零件在玩家走过它时"活"一下：落点不同 → 时机不同，就是这一幕的细微差别。
func _react_pieces() -> void:
	if _board == null:
		return
	for piece: CollagePiece in _board.get_pieces():
		if not piece.visible or not piece.is_placed() or _reacted.has(piece.piece_id):
			continue
		if _player_node.global_position.x < piece.global_position.x - 40.0:
			continue
		_reacted[piece.piece_id] = true
		# 绑在零件上：换幕释放零件时补间一起消失。
		var tween: Tween = piece.create_tween()
		tween.tween_property(piece, "position:y", piece.position.y - 28.0, 0.18)
		tween.tween_property(piece, "position:y", piece.position.y, 0.3) \
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


# --- Building ------------------------------------------------------------------

func _board_is_empty(act: Dictionary) -> bool:
	for data: Dictionary in act["pieces"]:
		if not data.has("preset"):
			return false
	return true


func _build_board(act: Dictionary) -> void:
	if _board != null:
		_board.queue_free()
		_stage.remove_child(_board)
	var viewport_size: Vector2 = get_viewport_rect().size
	_board = CollageBoard.new()
	_board.name = "Board"
	_board.tray_shown_position = Vector2(0.0, viewport_size.y - TRAY_HEIGHT)
	_board.tray_hidden_position = Vector2(0.0, viewport_size.y + 10.0)
	_board.tray_slide_duration *= board_timing_scale
	_board.snap_duration *= board_timing_scale
	_board.finish_delay *= board_timing_scale
	_stage.add_child(_board)
	var tray: Node2D = Node2D.new()
	tray.name = "Tray"
	tray.z_index = 60
	_board.add_child(tray)
	tray.add_child(_rect(Vector2.ZERO, Vector2(viewport_size.x, TRAY_HEIGHT), Color(0.12, 0.1, 0.09, 0.92)))
	var tray_x: float = 200.0
	for data: Dictionary in act["pieces"]:
		var piece: CollagePiece = _make_piece(data)
		var slots: Array[CollageSlot] = []
		for slot_data: Array in data["slots"]:
			var slot: CollageSlot = _make_slot(StringName(slot_data[0]), piece, slot_data[1])
			_board.add_child(slot)
			slots.append(slot)
		if data.has("preset"):
			piece.locked = true
			_board.add_child(piece)
			var preset_slot: CollageSlot = _board.get_node(NodePath(String(data["preset"]))) as CollageSlot
			piece.start_slot_path = piece.get_path_to(preset_slot)
		else:
			tray.add_child(piece)
			piece.position = Vector2(tray_x, TRAY_HEIGHT * 0.5)
			tray_x += 240.0
	_board.placement_finished.connect(_on_placement_finished)
	_board.piece_placed.connect(_on_piece_placed)
	_board.locked_piece_touched.connect(_on_locked_piece_touched)


func _make_piece(data: Dictionary) -> CollagePiece:
	var piece: CollagePiece = CollagePiece.new()
	piece.piece_id = data["id"]
	piece.name = String(data["id"])
	if data["id"] == WINDOW_ID:
		var rect: Rect2 = _frame_rect(_frame_depth + 1)
		piece.add_child(_frame_outline(Rect2(-rect.size * 0.5, rect.size), 26.0, Color(0.1, 0.1, 0.1)))
		piece.hit_size = rect.size
		piece.tray_scale = 0.14
		piece.z_index = 40
		return piece
	var size: Vector2 = data["size"]
	piece.hit_size = size
	piece.tray_scale = minf(0.8, 120.0 / maxf(size.x, size.y))
	var body: ColorRect = _rect(-size * 0.5, size, data["color"])
	piece.add_child(body)
	var label: Label = Label.new()
	label.text = data["label"]
	label.position = -size * 0.5 + Vector2(6, 4)
	label.add_theme_font_size_override("font_size", 22)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	piece.add_child(label)
	return piece


func _make_slot(slot_id: StringName, piece: CollagePiece, where: Variant) -> CollageSlot:
	var slot: CollageSlot = CollageSlot.new()
	slot.slot_id = slot_id
	slot.name = String(slot_id)
	slot.accepts = [piece.piece_id]
	if where is Vector2:
		slot.position = where
	elif String(where) == "mom":
		slot.position = _player_node.global_position + Vector2(0, -70)
	else:
		slot.position = _frame_rect(_frame_depth + 1).get_center()
		slot.snap_radius = 220.0
	# 灰盒落点提示：虚影框。
	if piece.piece_id != WINDOW_ID:
		var ghost: ColorRect = _rect(-piece.hit_size * 0.5, piece.hit_size, Color(1, 1, 1, 0.12))
		slot.add_child(ghost)
	return slot


## 窗越套越深，出生点跟着往里挪（正式关里对应逐幕的 spawn_x），
## 免得人物站在窗框边上。按"本幕放完窗之后"的层数算。
func _spawn_position(act: Dictionary) -> Vector2:
	var depth: int = _frame_depth
	for data: Dictionary in act["pieces"]:
		if data["id"] == WINDOW_ID:
			depth += 1
	var spawn: Vector2 = get_default_spawn_position()
	spawn.x = maxf(spawn.x, STAGE_RECT.position.x + frame_step * float(depth) + 70.0)
	return spawn


func _set_mom_grey(grey: bool) -> void:
	_mom_grey = grey
	_mom_body.color = Color(0.62, 0.62, 0.64) if grey else Color(0.72, 0.2, 0.18)
	_mom_belly.visible = grey


func _rebuild_frames() -> void:
	for child: Node in _frames.get_children():
		child.queue_free()
	for depth: int in range(1, _frame_depth + 1):
		_frames.add_child(_frame_outline(_frame_rect(depth), 26.0, Color(0.1, 0.1, 0.1)))


## 第 depth 层窗：左右上三边内缩，底边始终落在戏台底（像台口，人物站在框里）。
func _frame_rect(depth: int) -> Rect2:
	var inset: float = frame_step * float(depth)
	return Rect2(STAGE_RECT.position + Vector2(inset, inset),
		STAGE_RECT.size - Vector2(inset * 2.0, inset))


## 三边框（不画底边，否则横穿人物）。
func _frame_outline(rect: Rect2, thickness: float, color: Color) -> Node2D:
	var root: Node2D = Node2D.new()
	root.add_child(_rect(rect.position, Vector2(rect.size.x, thickness), color))
	root.add_child(_rect(rect.position, Vector2(thickness, rect.size.y), color))
	root.add_child(_rect(rect.position + Vector2(rect.size.x - thickness, 0), Vector2(thickness, rect.size.y), color))
	return root


func _rect(pos: Vector2, size: Vector2, color: Color) -> ColorRect:
	var rect: ColorRect = ColorRect.new()
	rect.position = pos
	rect.size = size
	rect.color = color
	# ColorRect 默认 STOP 会吃掉鼠标，CollageBoard 走 _unhandled_input，必须放行。
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## 调试读数：左下角常显，状态变化时同时打到控制台（`[COLLAGE]`）。
func _update_debug() -> void:
	var locks: Array = _player_node.get_input_lock_sources()
	var state: String = "act=%d playing=%s trans=%s board=%s locks=%s wall_armed=%s" % [
		_act, _playing, _transitioning,
		"none" if _board == null else ("active" if _board.is_active() else ("done" if _board.is_finished() else "idle")),
		locks, _ratchet.armed]
	if state != _last_debug_state:
		_last_debug_state = state
		print("[COLLAGE] ", state)
	_debug.text = "%s\nx=%.1f vx=%.1f floor=%s wall_x=%.1f left=%s right=%s" % [
		state, _player_node.global_position.x, _player_node.velocity.x, _player_node.is_on_floor(),
		_ratchet.global_position.x, Input.is_action_pressed(&"move_left"),
		Input.is_action_pressed(&"move_right")]


func _flash_hint(text: String) -> void:
	_hint.text = text
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	_hint_tween = create_tween()
	_hint_tween.tween_property(_hint, "modulate:a", 1.0, 0.5)
	_hint_tween.tween_interval(2.2)
	_hint_tween.tween_property(_hint, "modulate:a", 0.0, 0.9)
