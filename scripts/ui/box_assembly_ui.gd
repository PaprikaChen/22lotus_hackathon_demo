extends CanvasLayer
## courtyard_03 回程墙下拼箱子：把捡来的三块箱板拖回箱子轮廓上，一次成功、十秒内能拼完。
## 三块 = c01、c02、c03 各一块（2026-12-15 定）；追逐战里的第四块留到主屋，不进这里。
##
## 复用皮影拼贴的 CollageBoard / CollagePiece / CollageSlot（拖拽、吸附、
## 回素材栏都在那边）。这里只搭一块灰盒画板、开关界面、锁玩家输入。
##
## 职责边界（同 RotaryLockUI）：拼好只发 `assembled`，不写 Flag、不碰箱子；
## 后果由 StoryDirector 决定。画板节点在第一次 `open()` 时现建。
## 外观是灰盒色块，终稿归用户。

signal assembled

const LOCK_SOURCE := &"box_assembly"
const BOARD_COLOR := Color(0, 0, 0, 0.72)
const WOOD := Color(0.48, 0.34, 0.22)
const GHOST := Color(1, 1, 1, 0.12)
const TRAY_HEIGHT := 170.0
## 每块箱板：id、尺寸、相对画面中心的落点。灰盒：两块侧板 + 盖板，正侧面看像一只立在地上的箱子。
const PIECES := [
	{"id": &"board_left", "size": Vector2(44, 180), "offset": Vector2(-138, 0)},
	{"id": &"board_right", "size": Vector2(44, 180), "offset": Vector2(138, 0)},
	{"id": &"board_lid", "size": Vector2(320, 44), "offset": Vector2(0, -110)},
]

@export var player_path: NodePath
## 灰盒提示文字（占位）。
@export var hint_text: String = "（把箱板拖回原处）"

var _board: CollageBoard = null
var _root: Control = null
var _open: bool = false


func _ready() -> void:
	layer = 70
	visible = false


func is_open() -> bool:
	return _open


## 测试用：拿到画板直接 `pick_at()` / `drag_to()` / `release()`。
func get_board() -> CollageBoard:
	return _board


## 每块箱板该落的全局坐标（测试用）。
func get_slot_position(piece_id: StringName) -> Vector2:
	var slot := _board.get_slot(piece_id) if _board != null else null
	return slot.global_position if slot != null else Vector2.ZERO


func open() -> void:
	if _open:
		return
	_open = true
	_build()
	visible = true
	var player := get_node_or_null(player_path)
	if player != null and player.has_method("lock_input"):
		player.lock_input(LOCK_SOURCE)
	_board.begin_placement()


func _on_placement_finished(_placements: Dictionary) -> void:
	_open = false
	visible = false
	var player := get_node_or_null(player_path)
	if player != null and player.has_method("unlock_input"):
		player.unlock_input(LOCK_SOURCE)
	assembled.emit()


func _build() -> void:
	if _board != null:
		_board.queue_free()
		_root.queue_free()
	var size := get_viewport().get_visible_rect().size
	var center := Vector2(size.x * 0.5, size.y * 0.42)
	_root = Control.new()
	_root.size = size
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 鼠标交给画板的 _unhandled_input
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = BOARD_COLOR
	dim.size = size
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	var hint := Label.new()
	hint.text = hint_text
	hint.position = Vector2(0, 40)
	hint.size = Vector2(size.x, 40)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(hint)

	_board = CollageBoard.new()
	_board.name = "Board"
	_board.tray_shown_position = Vector2.ZERO
	_board.tray_hidden_position = Vector2(0, TRAY_HEIGHT + 40)
	_board.finish_delay = 0.4
	var tray := Node2D.new()
	tray.name = "Tray"
	_board.add_child(tray)
	var tray_bg := Polygon2D.new()
	tray_bg.color = Color(0.12, 0.1, 0.1, 0.9)
	tray_bg.polygon = _rect(Vector2(size.x * 0.5, size.y - TRAY_HEIGHT * 0.5), Vector2(size.x, TRAY_HEIGHT))
	tray.add_child(tray_bg)
	# 素材栏里打乱一下顺序摆，不按落点顺序排。
	var tray_order := [2, 0, 1]
	for i in PIECES.size():
		var spec: Dictionary = PIECES[i]
		var slot := CollageSlot.new()
		slot.slot_id = spec.id
		var accepts: Array[StringName] = [spec.id]
		slot.accepts = accepts
		slot.position = center + spec.offset
		_board.add_child(slot)
		var ghost := Polygon2D.new()
		ghost.color = GHOST
		ghost.polygon = _rect(Vector2.ZERO, spec.size)
		slot.add_child(ghost)
		var piece := CollagePiece.new()
		piece.name = String(spec.id)
		piece.piece_id = spec.id
		piece.hit_size = spec.size + Vector2(24, 24)
		piece.tray_scale = 0.6
		var column := float(tray_order.find(i))
		piece.position = Vector2(size.x * (0.3 + 0.2 * column), size.y - TRAY_HEIGHT * 0.5)
		var art := Polygon2D.new()
		art.color = WOOD.lightened(0.06 * i)
		art.polygon = _rect(Vector2.ZERO, spec.size)
		piece.add_child(art)
		tray.add_child(piece)
	add_child(_board)
	_board.placement_finished.connect(_on_placement_finished)


func _rect(center: Vector2, rect_size: Vector2) -> PackedVector2Array:
	var h := rect_size * 0.5
	return PackedVector2Array([
		center + Vector2(-h.x, -h.y), center + Vector2(h.x, -h.y),
		center + Vector2(h.x, h.y), center + Vector2(-h.x, h.y)])
