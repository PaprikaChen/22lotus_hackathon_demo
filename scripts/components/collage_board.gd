class_name CollageBoard
extends Node2D
## 一幕戏的「摆放阶段」：素材栏升起 → 拖零件到落点吸附 → 全部摆好 →
## （`require_confirm` 时等关卡确认）→ 素材栏收起 → 发 `placement_finished` 让关卡开演。
##
## 职责边界：不碰 Player、不知道演出内容、不换幕、不写 Flag。关卡负责
## 开场调 `begin_placement()`、摆放期间自己锁玩家输入、收到
## `placement_finished(placements)` 后解锁开演，并按 `piece_placed` /
## `get_variant()` 决定特殊后果（例如灰衣落到人物身上就换装）。
##
## 结构约定：
##   - 本节点下任意位置的 CollageSlot 都是落点；
##   - `tray_path` 指向的素材栏 Node2D 里的 CollagePiece 是"待摆"零件；
##   - 给了 `start_slot_path` 的 CollagePiece 是"预放"零件（可以在任意位置）。
## 没有待摆零件的一幕（如第十幕）调用 `begin_placement()` 会直接发完成信号，
## 素材栏不升起。
##
## 输入：直接读鼠标事件（不是 InputMap 动作，不新增输入映射）。
## 鼠标和测试走同一套公共方法：`pick_at()` / `drag_to()` / `release()`。

signal placement_started
signal piece_placed(piece: CollagePiece, slot: CollageSlot)
signal piece_returned(piece: CollagePiece)
signal locked_piece_touched(piece: CollagePiece)
signal placement_finished(placements: Dictionary)
## `require_confirm` 模式下"是否全部摆好、可以开演"变化时发出。
signal ready_changed(ready: bool)

@export var tray_path: NodePath = ^"Tray"
## 素材栏升起 / 收起后的位置（本节点坐标）。
@export var tray_shown_position: Vector2 = Vector2.ZERO
@export var tray_hidden_position: Vector2 = Vector2.ZERO
@export_range(0.0, 2.0, 0.05) var tray_slide_duration: float = 0.45
@export_range(0.0, 1.0, 0.05) var snap_duration: float = 0.15
## 最后一块落稳后停多久再收素材栏（给玩家看一眼摆好的戏台）。
@export_range(0.0, 3.0, 0.05) var finish_delay: float = 0.6
## 拖动中的零件用的 z（相对本节点），保证盖在别的零件上面。
@export var drag_z: int = 200
## 零件待在素材栏里时的 z（相对素材栏节点），保证画在素材栏底板上面。
@export var tray_piece_z: int = 1
## 自由摆放零件（`CollagePiece.free_place`）可以落下的区域（本节点坐标）。
## 零件原点落在区域外 = 回素材栏。
@export var free_area: Rect2 = Rect2()
## 开：全部摆好后不自动收尾，等关卡调 `confirm_placement()`（例如玩家点"开演"）；
## 在那之前自由摆放的零件还能再拖动，吸附到固定落点的零件不能再拿起。
## 关（默认）：最后一块落稳就自动收尾。
@export var require_confirm: bool = false

## 素材栏底板盖住的范围（素材栏坐标）。栏没收起时，这里面只拿得到栏里的零件，
## 不会误抓到被它挡在后面、已经摆上台的。空 = 不挡。
var tray_cover: Rect2 = Rect2()

var _tray: Node2D = null
var _pieces: Array[CollagePiece] = []
var _slots: Array[CollageSlot] = []
var _piece_tweens: Dictionary = {}
var _tray_tween: Tween = null
var _active: bool = false
var _finished: bool = false
var _dragging: CollagePiece = null
var _drag_offset: Vector2 = Vector2.ZERO
var _ready_to_finish: bool = false
var _tray_closed: bool = false
var _pick_position: Vector2 = Vector2.ZERO


func begin_placement() -> void:
	_tray = get_node_or_null(tray_path) as Node2D
	_pieces.clear()
	_slots.clear()
	_collect(self)
	_finished = false
	_ready_to_finish = false
	_tray_closed = false
	for piece: CollagePiece in _pieces:
		piece.stage_z = piece.z_index
		var start: CollageSlot = piece.get_start_slot()
		if start != null:
			_attach(piece, start, false)
		elif _tray != null and piece.get_parent() == _tray:
			piece.home_position = piece.position
			piece.scale = Vector2.ONE * piece.tray_scale
			piece.z_index = tray_piece_z
		else:
			push_warning("CollageBoard: 零件 %s 既不在素材栏里也没有预放落点。" % piece.piece_id)
	if _tray != null:
		_tray.position = tray_hidden_position
	if _all_placed():
		_finished = true
		placement_finished.emit(get_placements())
		return
	_active = true
	placement_started.emit()
	_slide_tray(tray_shown_position)


func is_active() -> bool:
	return _active


func is_finished() -> bool:
	return _finished


func get_dragging() -> CollagePiece:
	return _dragging


func get_pieces() -> Array[CollagePiece]:
	return _pieces


func get_piece(piece_id: StringName) -> CollagePiece:
	for piece: CollagePiece in _pieces:
		if piece.piece_id == piece_id:
			return piece
	return null


func get_slot(slot_id: StringName) -> CollageSlot:
	for slot: CollageSlot in _slots:
		if slot.slot_id == slot_id:
			return slot
	return null


## piece_id → slot_id（含预放零件）；自由摆放的零件给本节点坐标 Vector2。
func get_placements() -> Dictionary:
	var out: Dictionary = {}
	for piece: CollagePiece in _pieces:
		if piece.slot != null:
			out[piece.piece_id] = piece.slot.slot_id
		elif piece.free_placed:
			out[piece.piece_id] = piece.position
	return out


## 零件当前落点的演出变体；没摆上返回空。
func get_variant(piece_id: StringName) -> StringName:
	var piece: CollagePiece = get_piece(piece_id)
	if piece == null or piece.slot == null:
		return &""
	return piece.slot.get_variant()


## 在 `point`（全局坐标）拿起最上面的零件。锁定零件拿不起，只发信号。
func pick_at(point: Vector2) -> bool:
	if not _active or _dragging != null:
		return false
	var piece: CollagePiece = _piece_at(point)
	if piece == null:
		return false
	if piece.locked:
		locked_piece_touched.emit(piece)
		return false
	if require_confirm and piece.slot != null:
		return false # 固定落点的零件吸附后就不再动
	if piece.slot != null:
		piece.slot.occupant = null
		piece.slot = null
	piece.free_placed = false
	_pick_position = piece.position if piece.get_parent() == self else Vector2.INF
	_kill_piece_tween(piece)
	if piece.get_parent() != self:
		piece.reparent(self, true)
	piece.scale = Vector2.ONE
	piece.z_index = drag_z
	_drag_offset = piece.global_position - point
	_dragging = piece
	_update_ready()
	return true


## `require_confirm` 下全部摆好后关掉素材栏：之后零件不能再回栏，
## 自由零件落到 `free_area` 外会回到拿起前的位置。
func close_tray() -> void:
	_tray_closed = true


func is_tray_closed() -> bool:
	return _tray_closed


## 是否已全部摆好、正等着 `confirm_placement()`（只在 `require_confirm` 下为真）。
func is_ready_to_finish() -> bool:
	return _ready_to_finish


## `require_confirm` 下确认开演：全部摆好且没在拖时收尾，返回是否生效。
func confirm_placement() -> bool:
	if not _active or not require_confirm or _dragging != null or not _all_placed():
		return false
	_ready_to_finish = false
	_finish()
	return true


func drag_to(point: Vector2) -> void:
	if _dragging != null:
		_dragging.global_position = point + _drag_offset


## 松手：附近有能接的空落点就吸附；自由零件靠近自己的 `home_spot` 就对齐过去，
## 落在 `free_area` 内就原地放下；否则回素材栏。返回吸附到的落点（自由放下 / 回栏都返回 null）。
func release() -> CollageSlot:
	if _dragging == null:
		return null
	var piece: CollagePiece = _dragging
	_dragging = null
	var target: CollageSlot = _find_slot(piece)
	if target != null:
		_attach(piece, target, true)
	elif piece.is_near_home_spot():
		piece.free_placed = true
		piece.z_index = piece.stage_z
		_glide_to(piece, piece.home_spot)
	elif piece.free_place and free_area.has_point(piece.position):
		piece.free_placed = true
		piece.z_index = piece.stage_z
	elif _tray_closed and piece.free_place and _pick_position != Vector2.INF:
		# 素材栏已收：落到区域外就回到拿起前的位置，不回栏。
		piece.position = _pick_position
		piece.free_placed = true
		piece.z_index = piece.stage_z
	else:
		_return_to_tray(piece)
		piece_returned.emit(piece)
		_update_ready()
		return null
	piece_placed.emit(piece, target)
	if require_confirm:
		_update_ready()
	elif _all_placed():
		_finish()
	return target


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			if pick_at(get_global_mouse_position()):
				get_viewport().set_input_as_handled()
		elif _dragging != null:
			release()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _dragging != null:
		drag_to(get_global_mouse_position())
		get_viewport().set_input_as_handled()


func _update_ready() -> void:
	if not require_confirm:
		return
	var ready: bool = _active and _dragging == null and _all_placed()
	if ready != _ready_to_finish:
		_ready_to_finish = ready
		ready_changed.emit(ready)


func _collect(node: Node) -> void:
	for child: Node in node.get_children():
		if child is CollagePiece:
			_pieces.append(child as CollagePiece)
		elif child is CollageSlot:
			_slots.append(child as CollageSlot)
		_collect(child)


func _all_placed() -> bool:
	for piece: CollagePiece in _pieces:
		if not piece.is_placed():
			return false
	return true


func _piece_at(point: Vector2) -> CollagePiece:
	var best: CollagePiece = null
	var covered: bool = _tray != null and not _tray_closed \
		and tray_cover.has_point(_tray.to_local(point))
	for piece: CollagePiece in _pieces:
		if covered and piece.get_parent() != _tray:
			continue
		if not piece.is_visible_in_tree() or not piece.contains_global_point(point):
			continue
		# 同 z 时后收集的（场景树更靠后、画在上面的）优先。
		if best == null or _effective_z(piece) >= _effective_z(best):
			best = piece
	return best


## 素材栏里的零件 z 是相对素材栏的，比较时要加上素材栏自己的 z。
func _effective_z(piece: CollagePiece) -> int:
	if _tray != null and piece.get_parent() == _tray:
		return piece.z_index + _tray.z_index
	return piece.z_index


func _find_slot(piece: CollagePiece) -> CollageSlot:
	var best: CollageSlot = null
	var best_distance: float = INF
	for slot: CollageSlot in _slots:
		if not slot.can_accept(piece):
			continue
		var distance: float = piece.global_position.distance_to(slot.global_position)
		if distance <= slot.get_global_snap_radius() and distance < best_distance:
			best = slot
			best_distance = distance
	return best


func _attach(piece: CollagePiece, slot: CollageSlot, animate: bool) -> void:
	slot.occupant = piece
	piece.slot = slot
	if piece.get_parent() != self:
		piece.reparent(self, true)
	piece.z_index = piece.stage_z
	_kill_piece_tween(piece)
	var target: Vector2 = to_local(slot.global_position)
	if not animate or snap_duration <= 0.0:
		piece.position = target
		piece.scale = Vector2.ONE
		return
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(piece, "position", target, snap_duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(piece, "scale", Vector2.ONE, snap_duration)
	_piece_tweens[piece] = tween


func _glide_to(piece: CollagePiece, target: Vector2) -> void:
	_kill_piece_tween(piece)
	if snap_duration <= 0.0:
		piece.position = target
		return
	var tween: Tween = create_tween()
	tween.tween_property(piece, "position", target, snap_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_piece_tweens[piece] = tween


func _return_to_tray(piece: CollagePiece) -> void:
	if _tray == null:
		return
	piece.reparent(_tray, true)
	piece.z_index = tray_piece_z
	_kill_piece_tween(piece)
	var home_scale: Vector2 = Vector2.ONE * piece.tray_scale
	if snap_duration <= 0.0:
		piece.position = piece.home_position
		piece.scale = home_scale
		return
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(piece, "position", piece.home_position, snap_duration * 1.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(piece, "scale", home_scale, snap_duration * 1.5)
	_piece_tweens[piece] = tween


func _finish() -> void:
	_active = false
	if finish_delay > 0.0:
		await get_tree().create_timer(finish_delay).timeout
	if not is_inside_tree():
		return
	await _slide_tray(tray_hidden_position)
	_finished = true
	placement_finished.emit(get_placements())


func _slide_tray(target: Vector2) -> void:
	if _tray == null:
		return
	if _tray_tween != null and _tray_tween.is_valid():
		_tray_tween.kill()
	if tray_slide_duration <= 0.0:
		_tray.position = target
		return
	_tray_tween = create_tween()
	_tray_tween.tween_property(_tray, "position", target, tray_slide_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await _tray_tween.finished


func _kill_piece_tween(piece: CollagePiece) -> void:
	var tween: Tween = _piece_tweens.get(piece, null) as Tween
	if tween != null and tween.is_valid():
		tween.kill()
	_piece_tweens.erase(piece)
