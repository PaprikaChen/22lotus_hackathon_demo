class_name BookTray
extends Node2D
## 素材栏外观：一本摊开的线装书，皮影用纸相角夹在书页上（interior_02 皮影戏用）。
##
## 纯表现：只负责显示书、给出每块皮影的摆放点（`get_slot_positions()`）；
## 拖拽 / 回栏仍由 CollageBoard 负责，本节点只是素材栏里垫在零件下面的底板。
## 书本身是一张手绘图（`book_tray.png`），摆放格按图里两页的朱红版框排；
## 相角与投影仍用代码画。坐标以素材栏左上角为原点。

const TEXTURE: Texture2D = preload("res://assets/art/backgrounds/drama/book_tray.png")
## 图里书本身所占的范围（原图 1280×720，书上方是透明留白）。
const BOOK_REGION: Rect2 = Rect2(100, 482, 1080, 236)
## 左 / 右页朱红版框（原图像素坐标）。皮影摆在框里。
const PAGE_FRAMES: Array[Rect2] = [Rect2(178, 517, 434, 164), Rect2(667, 517, 434, 164)]
## 摆放格离版框的留白（原图像素）。
const FRAME_INSET: Vector2 = Vector2(14.0, 10.0)
const CORNER: Color = Color(0.74, 0.66, 0.50)
const CORNER_SIZE: float = 30.0

## 书图放大倍数（原图像素 → 素材栏坐标）。
@export var art_scale: float = 1.15
## 书图上沿在素材栏里的 y（负数 = 稍微探出素材栏上沿）。
@export var book_y: float = -41.0

## 版框在素材栏里的上沿与高度（"开演"印按它居中）；`setup()` 后有效。
var book_top: float = 0.0
var book_height: float = 0.0

var _slots: Array[Vector2] = []
var _slot_size: Vector2 = Vector2.ZERO
var _origin: Vector2 = Vector2.ZERO
## 每个摆放格画在书页上的投影 / 叠在皮影上的相角，按格分组，好整格藏起来。
var _slot_groups: Array[Node2D] = []
var _overlay_groups: Array[Node2D] = []


## 摆一本能放 `count` 块皮影的书；`tray_width` 是素材栏宽（书居中）。
func setup(tray_width: float, count: int) -> void:
	for child: Node in get_children():
		child.queue_free()
	_origin = Vector2((tray_width - BOOK_REGION.size.x * art_scale) * 0.5, book_y)

	var sprite: Sprite2D = Sprite2D.new()
	sprite.name = "Art"
	sprite.texture = TEXTURE
	sprite.centered = false
	sprite.region_enabled = true
	sprite.region_rect = BOOK_REGION
	sprite.scale = Vector2.ONE * art_scale
	sprite.position = _origin
	add_child(sprite)

	var pages: Array[Rect2] = [_to_local_rect(PAGE_FRAMES[0]), _to_local_rect(PAGE_FRAMES[1])]
	book_top = pages[0].position.y
	book_height = pages[0].size.y
	_layout_slots(pages, count)
	_slot_groups.clear()
	for i: int in _slots.size():
		var group: Node2D = Node2D.new()
		group.name = "Slot%d" % i
		add_child(group)
		_slot_decor(group, _slots[i])
		_slot_groups.append(group)
	_overlay_groups.clear()


## 整本书盖住的范围（素材栏坐标）。
func get_cover_rect() -> Rect2:
	return Rect2(_origin, BOOK_REGION.size * art_scale)


func get_slot_positions() -> Array[Vector2]:
	return _slots


## 皮影拿走 → 这一格连投影带相角整个不显示；放回来再显示。
func set_slot_filled(index: int, filled: bool) -> void:
	if index >= 0 and index < _slot_groups.size():
		_slot_groups[index].visible = filled
	if index >= 0 and index < _overlay_groups.size():
		_overlay_groups[index].visible = filled


func is_slot_shown(index: int) -> bool:
	return index >= 0 and index < _slot_groups.size() and _slot_groups[index].visible


## 每个摆放格的大小（皮影缩略图应缩到这里面）。
func get_slot_size() -> Vector2:
	return _slot_size


# --- 皮影摆放格 ------------------------------------------------------------------------

## 两页各放一半（右页先，中文从右往左读），每页版框里均匀排开，不跨中缝。
func _layout_slots(pages: Array[Rect2], count: int) -> void:
	_slots.clear()
	if count <= 0:
		return
	var right_n: int = ceili(count / 2.0)
	var left_n: int = count - right_n
	var per_page: int = maxi(right_n, 1)
	var inset: Vector2 = FRAME_INSET * art_scale
	var inner_w: float = pages[0].size.x - inset.x * 2.0
	_slot_size = Vector2(minf(220.0, inner_w / per_page - 12.0), pages[0].size.y - inset.y * 2.0)
	for page_i: int in [1, 0]:
		var n: int = right_n if page_i == 1 else left_n
		var inner: Rect2 = pages[page_i].grow_individual(-inset.x, -inset.y, -inset.x, -inset.y)
		for k: int in n:
			var slot_k: int = n - 1 - k # 从右往左排
			_slots.append(Vector2(inner.position.x + (slot_k + 0.5) * inner.size.x / n, inner.get_center().y))


## 摆放格：皮影下面一点投影 + 相角投在纸上的影（相角本身在 `make_corner_overlay`，盖在皮影上）。
func _slot_decor(group: Node2D, c: Vector2) -> void:
	var half: Vector2 = _slot_size * 0.5
	_poly(group, _ellipse(c + Vector2(6, 10), half * Vector2(0.78, 0.62)), Color(0.35, 0.25, 0.12, 0.10))
	for tri: PackedVector2Array in _corner_tris(c):
		_poly(group, _offset(tri, Vector2(2, 3)), Color(0, 0, 0, 0.18))


## 相角要盖在皮影上面才像"夹住"——由调用方把这个节点放到零件之上。
func make_corner_overlay() -> Node2D:
	var overlay: Node2D = Node2D.new()
	overlay.name = "Corners"
	_overlay_groups.clear()
	for c: Vector2 in _slots:
		var group: Node2D = Node2D.new()
		overlay.add_child(group)
		_overlay_groups.append(group)
		for tri: PackedVector2Array in _corner_tris(c):
			_poly(group, tri, CORNER)
			var edge: Line2D = Line2D.new()
			edge.points = PackedVector2Array([tri[1], tri[2]])
			edge.width = 1.2
			edge.default_color = CORNER.darkened(0.25)
			group.add_child(edge)
	return overlay


## 摆放格左上、右下两只相角三角形。
func _corner_tris(c: Vector2) -> Array[PackedVector2Array]:
	var half: Vector2 = _slot_size * 0.5
	var out: Array[PackedVector2Array] = []
	for corner: Array in [[c - half, Vector2(1, 1)], [c + half, Vector2(-1, -1)]]:
		var p: Vector2 = corner[0]
		var d: Vector2 = corner[1]
		out.append(PackedVector2Array([p, p + Vector2(d.x * CORNER_SIZE, 0), p + Vector2(0, d.y * CORNER_SIZE)]))
	return out


# --- 小工具 ------------------------------------------------------------------------

## 原图像素矩形 → 素材栏坐标。
func _to_local_rect(r: Rect2) -> Rect2:
	return Rect2(_origin + (r.position - BOOK_REGION.position) * art_scale, r.size * art_scale)


func _poly(parent: Node, pts: PackedVector2Array, color: Color) -> Polygon2D:
	var p: Polygon2D = Polygon2D.new()
	p.polygon = pts
	p.color = color
	p.antialiased = true
	parent.add_child(p)
	return p


func _ellipse(c: Vector2, r: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in 40:
		var t: float = TAU * float(i) / 40.0
		out.append(c + Vector2(cos(t) * r.x, sin(t) * r.y))
	return out


func _offset(pts: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		out.append(p + by)
	return out
