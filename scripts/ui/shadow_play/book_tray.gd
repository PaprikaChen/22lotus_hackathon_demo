class_name BookTray
extends Node2D
## 素材栏外观：一本摊开的线装书，皮影用纸相角夹在书页上（interior_02 皮影戏用）。
##
## 纯表现：只负责画书、给出每块皮影的摆放点（`get_slot_positions()`）；
## 拖拽 / 回栏仍由 CollageBoard 负责，本节点只是素材栏里垫在零件下面的底板。
## 全部用代码画（Polygon2D / Line2D / Label），坐标以素材栏左上角为原点。
##
## 版式参考木刻线装书：朱红双线版框、竖行界栏、页外缘半个鱼尾（版心折在书口）、
## 淡墨竖排文字右起；书页往中缝弯下去、侧面一叠页厚、靛蓝布面封皮。

const FONT_PATH: String = "res://assets/fonts/汇文明朝体.otf"
## 占位文字（《牡丹亭·皂罗袍》），只作版面肌理，可换。
const DEFAULT_TEXT: String = "原来姹紫嫣红开遍似这般都付与断井颓垣良辰美景奈何天赏心乐事谁家院朝飞暮卷云霞翠轩雨丝风片烟波画船锦屏人忒看的这韶光贱"

const PAPER: Color = Color(0.91, 0.86, 0.74)
const PAPER_EDGE: Color = Color(0.80, 0.72, 0.56)
const INK: Color = Color(0.22, 0.17, 0.13)
const CINNABAR: Color = Color(0.66, 0.27, 0.19)
const COVER: Color = Color(0.17, 0.22, 0.32)
const CORNER: Color = Color(0.74, 0.66, 0.50)
const STACK_LAYERS: int = 13
## 每层纸边往外、往下错开多少（书越厚，两侧露出越多）。
const STACK_STEP: Vector2 = Vector2(4.6, 1.3)

@export var book_width: float = 1440.0
@export var book_top: float = -26.0
@export var book_height: float = 276.0
@export var column_width: float = 34.0
@export var text: String = DEFAULT_TEXT

var _slots: Array[Vector2] = []
var _slot_size: Vector2 = Vector2.ZERO
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## 每个摆放格画在书页上的投影 / 叠在皮影上的相角，按格分组，好整格藏起来。
var _slot_groups: Array[Node2D] = []
var _overlay_groups: Array[Node2D] = []


## 画一本能放 `count` 块皮影的书；`tray_width` 是素材栏宽（书居中）。
func setup(tray_width: float, count: int) -> void:
	for child: Node in get_children():
		child.queue_free()
	_rng.seed = 22
	var left: float = (tray_width - book_width) * 0.5
	var gutter_x: float = tray_width * 0.5
	var page_w: float = book_width * 0.5
	var top: float = book_top
	var bottom: float = book_top + book_height

	_shadow(Rect2(left - 66, top, book_width + 132, book_height + 20))
	_cover(Rect2(left - 80, top - 12, book_width + 160, book_height + 40))
	var pages: Array[Rect2] = [Rect2(left, top, page_w, book_height), Rect2(gutter_x, top, page_w, book_height)]
	for i: int in 2:
		_page_stack(pages[i], i == 0)
		_page(pages[i], i == 0)
	_gutter(gutter_x, top, bottom)
	_bookmark(gutter_x, top, bottom)
	_layout_slots(pages, count)
	_slot_groups.clear()
	for i: int in _slots.size():
		var first: int = get_child_count()
		_slot_decor(_slots[i])
		var group: Node2D = Node2D.new()
		group.name = "Slot%d" % i
		var added: Array[Node] = []
		for k: int in range(first, get_child_count()):
			added.append(get_child(k))
		add_child(group)
		for node: Node in added:
			node.reparent(group, false)
		_slot_groups.append(group)
	_overlay_groups.clear()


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


# --- 书的各层 ----------------------------------------------------------------------

func _shadow(r: Rect2) -> void:
	# 三层由大到小、由淡到浓的投影，假装是软阴影。
	for k: int in 3:
		var grow: float = 26.0 - k * 9.0
		_poly(_round_rect(Rect2(r.position + Vector2(10, 16), r.size).grow(grow), 24.0),
			Color(0, 0, 0, 0.10 + k * 0.07))


func _cover(r: Rect2) -> void:
	_poly(_round_rect(r, 10.0), COVER)
	# 布纹：细斜线
	var x: float = r.position.x - r.size.y
	while x < r.end.x:
		var a: Vector2 = Vector2(maxf(x, r.position.x), r.position.y + maxf(0.0, r.position.x - x))
		var b: Vector2 = Vector2(minf(x + r.size.y, r.end.x), r.end.y - maxf(0.0, x + r.size.y - r.end.x))
		_line(PackedVector2Array([a, b]), 1.0, Color(1, 1, 1, 0.035))
		x += 7.0
	_line(_round_rect(r.grow(-3.0), 8.0), 1.5, Color(0, 0, 0, 0.35), true)


## 书页的厚度：外侧一叠错开的纸边（越往下越暗）；有几层之间夹着别的皮影，
## 露出一角（袖口、花边、签子头），暗示书里还夹着别的戏。
func _page_stack(r: Rect2, is_left: bool) -> void:
	var out_dir: float = -1.0 if is_left else 1.0
	# 哪几层之间夹了东西：层号 → 露出的样式
	var peeks: Dictionary = {10: 0, 4: 2} if is_left else {11: 1, 5: 0}
	var ys: Array = [0.12, 0.66] if is_left else [0.22, 0.74]
	var n: int = 0
	for k: int in range(STACK_LAYERS, 0, -1):
		var off: Vector2 = Vector2(out_dir * k * STACK_STEP.x, k * STACK_STEP.y)
		var page_r: Rect2 = Rect2(r.position + off, r.size)
		var shade: float = 0.015 * k + (0.04 if k % 3 == 0 else 0.0)
		_poly(_page_shape(page_r, is_left), PAPER_EDGE.darkened(shade))
		_line(PackedVector2Array([
			Vector2(page_r.position.x if is_left else page_r.end.x, page_r.position.y + 2),
			Vector2(page_r.position.x if is_left else page_r.end.x, page_r.end.y)]), 1.0, Color(0.35, 0.26, 0.15, 0.35))
		if peeks.has(k):
			var edge_x: float = (page_r.position.x if is_left else page_r.end.x)
			var y: float = lerpf(r.position.y + 30.0, r.end.y - 20.0, ys[n])
			_peek_piece(Vector2(edge_x, y + off.y), out_dir, peeks[k])
			n += 1


## 一块夹在别页里的皮影，只露出书口外的一截。往里伸的部分会被更上层的纸盖住。
## 和台上的皮影同一套语言：深色半透明皮子 + 浅色虚线镂刻。
## `style`：0 = 暗红袖口带穗，1 = 墨色镂花边，2 = 灰青衣角 + 一截签子。
func _peek_piece(at: Vector2, out_dir: float, style: int) -> void:
	var colors: Array[Color] = [Color(0.46, 0.17, 0.13, 0.93), Color(0.20, 0.20, 0.21, 0.93), Color(0.27, 0.33, 0.31, 0.93)]
	var col: Color = colors[style]
	var reach: float = [44.0, 30.0, 38.0][style] # 露出书口多少
	var half_h: float = [24.0, 36.0, 20.0][style]
	var inner_x: float = at.x - out_dir * 70.0
	var tip_x: float = at.x + out_dir * reach
	var pts: PackedVector2Array = PackedVector2Array([Vector2(inner_x, at.y - half_h)])
	match style:
		0: # 袖口：往外张开、末端斜切
			pts.append(Vector2(tip_x - out_dir * 10.0, at.y - half_h - 8.0))
			pts.append(Vector2(tip_x, at.y + half_h + 6.0))
		1: # 镂花边：书口外一串圆弧
			for i: int in 9:
				var t: float = float(i) / 8.0
				pts.append(Vector2(tip_x + out_dir * (8.0 if i % 2 == 1 else 0.0), lerpf(at.y - half_h, at.y + half_h, t)))
		2: # 衣角：尖下摆
			pts.append(Vector2(tip_x - out_dir * 12.0, at.y - half_h))
			pts.append(Vector2(tip_x + out_dir * 6.0, at.y + half_h + 14.0))
	pts.append(Vector2(inner_x, at.y + half_h))
	_poly(_offset(pts, Vector2(out_dir * 3.0, 4.0)), Color(0.12, 0.07, 0.03, 0.30)) # 投在下层纸上的影
	_poly(pts, col)
	_line(pts, 1.4, Color(0.08, 0.05, 0.03, 0.9), true)
	var carve: Color = Color(0.93, 0.89, 0.80, 0.75)
	match style:
		0:
			_dashes(Vector2(at.x - out_dir * 6.0, at.y - half_h + 4.0), Vector2(at.x + out_dir * 14.0, at.y + half_h), carve)
			_dashes(Vector2(at.x + out_dir * 8.0, at.y - half_h + 0.0), Vector2(at.x + out_dir * 26.0, at.y + half_h + 2.0), carve)
			for i: int in 5: # 穗子
				var y0: float = at.y + half_h + 2.0 - i * 5.0
				_line(PackedVector2Array([Vector2(tip_x - out_dir * 2.0, y0), Vector2(tip_x + out_dir * (14.0 + i * 3.0), y0 + 14.0 + i * 2.0)]),
					1.5, Color(0.36, 0.11, 0.08, 0.95))
		1:
			for i: int in 4:
				_poly(_ellipse(Vector2(at.x + out_dir * 14.0, at.y - half_h + 9.0 + i * 18.0), Vector2(4.0, 6.0)), carve)
			_dashes(Vector2(at.x - out_dir * 4.0, at.y - half_h + 4.0), Vector2(at.x - out_dir * 4.0, at.y + half_h - 4.0), carve)
		2:
			_dashes(Vector2(at.x - out_dir * 8.0, at.y - half_h + 6.0), Vector2(tip_x - out_dir * 4.0, at.y + half_h + 4.0), carve)
			_line(PackedVector2Array([Vector2(at.x - out_dir * 40.0, at.y + 2.0), Vector2(tip_x + out_dir * 52.0, at.y + 28.0)]),
				3.0, Color(0.13, 0.09, 0.06, 0.95)) # 签子


## 皮影上的浅色虚线镂刻。
func _dashes(a: Vector2, b: Vector2, color: Color) -> void:
	var length: float = a.distance_to(b)
	var d: float = 0.0
	while d < length:
		var e: float = minf(d + 6.0, length)
		_line(PackedVector2Array([a.lerp(b, d / length), a.lerp(b, e / length)]), 2.0, color)
		d += 11.0


func _page(r: Rect2, is_left: bool) -> void:
	var shape: PackedVector2Array = _page_shape(r, is_left)
	_poly(shape, PAPER)
	# 往中缝弯下去的阴影（靠中缝一侧的渐变条）
	var gw: float = 90.0
	var gx: float = r.end.x - gw if is_left else r.position.x
	var shade: Polygon2D = _poly(_rect(Rect2(gx, r.position.y - 8, gw, r.size.y + 14)), Color.WHITE)
	var dark: Color = Color(0.30, 0.22, 0.12, 0.30)
	var clear: Color = Color(0.30, 0.22, 0.12, 0.0)
	shade.vertex_colors = PackedColorArray([clear, dark, dark, clear]) if is_left \
		else PackedColorArray([dark, clear, clear, dark])
	# 外缘泛黄
	var ew: float = 40.0
	var ex: float = r.position.x if is_left else r.end.x - ew
	var aged: Polygon2D = _poly(_rect(Rect2(ex, r.position.y, ew, r.size.y)), Color.WHITE)
	var tan: Color = Color(0.62, 0.48, 0.28, 0.22)
	var none: Color = Color(0.62, 0.48, 0.28, 0.0)
	aged.vertex_colors = PackedColorArray([tan, none, none, tan]) if is_left \
		else PackedColorArray([none, tan, tan, none])
	# 纸上的霉斑、纤维
	for k: int in 7:
		var p: Vector2 = Vector2(_rng.randf_range(r.position.x + 30, r.end.x - 30), _rng.randf_range(r.position.y + 20, r.end.y - 20))
		_poly(_ellipse(p, Vector2(_rng.randf_range(2, 6), _rng.randf_range(2, 5))), Color(0.60, 0.45, 0.25, 0.18))
	for k: int in 26:
		var p: Vector2 = Vector2(_rng.randf_range(r.position.x + 20, r.end.x - 20), _rng.randf_range(r.position.y + 10, r.end.y - 10))
		var d: Vector2 = Vector2.RIGHT.rotated(_rng.randf() * TAU) * _rng.randf_range(6, 16)
		_line(PackedVector2Array([p, p + d]), 1.0, Color(0.55, 0.45, 0.30, 0.16))
	_print_block(r, is_left)


## 木刻版面：双线版框、界栏、外缘半个鱼尾、竖排淡墨字（右起）。
func _print_block(r: Rect2, is_left: bool) -> void:
	var frame: Rect2 = Rect2(r.position + Vector2(28, 22), r.size - Vector2(56, 44))
	if is_left:
		frame.size.x -= 18.0
	else:
		frame.position.x += 18.0
		frame.size.x -= 18.0
	_line(_rect(frame), 3.0, Color(CINNABAR, 0.55), true)
	_line(_rect(frame.grow(-5.0)), 1.0, Color(CINNABAR, 0.45), true)
	var inner: Rect2 = frame.grow(-5.0)
	# 鱼尾：版心在书口（页外缘），打开后每页外缘各露半个
	var fy: float = inner.position.y + inner.size.y * 0.30
	var fx: float = inner.position.x if is_left else inner.end.x
	var s: float = 1.0 if is_left else -1.0
	_poly(PackedVector2Array([Vector2(fx, fy - 12), Vector2(fx + s * 16, fy - 12), Vector2(fx + s * 8, fy - 2),
		Vector2(fx + s * 16, fy + 8), Vector2(fx, fy + 8)]), Color(CINNABAR, 0.6))
	# 界栏 + 文字：从右往左一列一列
	var font: Font = load(FONT_PATH) as Font
	var cols: int = int(inner.size.x / column_width)
	var chars_per_col: int = int((inner.size.y - 8.0) / 22.0)
	var cursor: int = 0 if not is_left else cols * chars_per_col # 两页接着读：右页先
	for c: int in cols:
		var x: float = inner.end.x - (c + 1) * column_width
		if c < cols - 1:
			_line(PackedVector2Array([Vector2(x, inner.position.y), Vector2(x, inner.end.y)]), 1.0, Color(CINNABAR, 0.22))
		if text.is_empty():
			continue
		var column: String = ""
		for k: int in chars_per_col:
			column += text[(cursor + k) % text.length()] + ("\n" if k < chars_per_col - 1 else "")
		cursor += chars_per_col
		var label: Label = Label.new()
		label.text = column
		label.add_theme_font_override(&"font", font)
		label.add_theme_font_size_override(&"font_size", 19)
		label.add_theme_constant_override(&"line_spacing", -5)
		label.add_theme_color_override(&"font_color", Color(INK, 0.09 + _rng.randf() * 0.04))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.position = Vector2(x, inner.position.y + 2.0)
		label.size = Vector2(column_width, inner.size.y)
		label.clip_text = true
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)


func _gutter(x: float, top: float, bottom: float) -> void:
	_line(PackedVector2Array([Vector2(x, top - 6), Vector2(x, bottom + 4)]), 2.0, Color(0.25, 0.18, 0.10, 0.55))


## 一根从中缝垂下来的书签绳（暗红）。
func _bookmark(x: float, top: float, bottom: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in 13:
		var t: float = float(i) / 12.0
		pts.append(Vector2(x + 6 + sin(t * 2.4) * 18.0 * t, lerpf(top - 4, bottom + 30, t)))
	_line(pts, 3.0, Color(0.55, 0.14, 0.12, 0.9))
	_poly(_ellipse(pts[pts.size() - 1], Vector2(5, 9)), Color(0.55, 0.14, 0.12, 0.9))


# --- 皮影摆放格 ------------------------------------------------------------------------

## 两页各放一半（右页先，中文从右往左读），每页里均匀排开，不跨中缝。
func _layout_slots(pages: Array[Rect2], count: int) -> void:
	_slots.clear()
	if count <= 0:
		return
	var right_n: int = ceili(count / 2.0)
	var left_n: int = count - right_n
	var per_page: int = maxi(right_n, 1)
	var usable_w: float = pages[0].size.x - 120.0
	_slot_size = Vector2(minf(220.0, usable_w / per_page - 16.0), book_height - 90.0)
	var cy: float = book_top + book_height * 0.5 + 4.0
	for page_i: int in [1, 0]:
		var n: int = right_n if page_i == 1 else left_n
		var r: Rect2 = pages[page_i]
		var x0: float = r.position.x + 60.0 + (0.0 if page_i == 0 else 18.0)
		var w: float = usable_w - 18.0
		for k: int in n:
			# 右页从右往左排
			var slot_k: int = (n - 1 - k) if page_i == 1 else (n - 1 - k)
			_slots.append(Vector2(x0 + (slot_k + 0.5) * w / n, cy))


## 摆放格：皮影下面一点投影 + 相角投在纸上的影（相角本身在 `make_corner_overlay`，盖在皮影上）。
func _slot_decor(c: Vector2) -> void:
	var half: Vector2 = _slot_size * 0.5
	_poly(_ellipse(c + Vector2(6, 10), half * Vector2(0.78, 0.62)), Color(0.35, 0.25, 0.12, 0.10))
	var tl: Vector2 = c - half
	var br: Vector2 = c + half
	var k: float = 34.0
	for corner: Array in [[tl, Vector2(1, 1)], [br, Vector2(-1, -1)]]:
		var p: Vector2 = corner[0]
		var d: Vector2 = corner[1]
		var tri: PackedVector2Array = PackedVector2Array([p, p + Vector2(d.x * k, 0), p + Vector2(0, d.y * k)])
		_poly(_offset(tri, Vector2(2, 3)), Color(0, 0, 0, 0.18))


## 相角要盖在皮影上面才像"夹住"——由调用方把这个节点放到零件之上。
func make_corner_overlay() -> Node2D:
	var overlay: Node2D = Node2D.new()
	overlay.name = "Corners"
	var half: Vector2 = _slot_size * 0.5
	var k: float = 34.0
	_overlay_groups.clear()
	for c: Vector2 in _slots:
		var group: Node2D = Node2D.new()
		overlay.add_child(group)
		_overlay_groups.append(group)
		for corner: Array in [[c - half, Vector2(1, 1)], [c + half, Vector2(-1, -1)]]:
			var p: Vector2 = corner[0]
			var d: Vector2 = corner[1]
			var tri: PackedVector2Array = PackedVector2Array([p, p + Vector2(d.x * k, 0), p + Vector2(0, d.y * k)])
			var poly: Polygon2D = Polygon2D.new()
			poly.polygon = tri
			poly.color = CORNER
			poly.antialiased = true
			group.add_child(poly)
			var edge: Line2D = Line2D.new()
			edge.points = PackedVector2Array([p + Vector2(d.x * k, 0), p + Vector2(0, d.y * k)])
			edge.width = 1.2
			edge.default_color = CORNER.darkened(0.25)
			group.add_child(edge)
	return overlay


# --- 小工具 ------------------------------------------------------------------------

## 书页轮廓：靠中缝那边上沿微微翘起、下沿微微下垂（纸往中缝弯）。
func _page_shape(r: Rect2, is_left: bool) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var n: int = 16
	for i: int in n + 1: # 上沿：外 → 中缝
		var t: float = float(i) / n
		var x: float = lerpf(r.position.x, r.end.x, t) if is_left else lerpf(r.end.x, r.position.x, t)
		pts.append(Vector2(x, r.position.y - pow(t, 3.0) * 8.0))
	for i: int in n + 1: # 下沿：中缝 → 外
		var t: float = 1.0 - float(i) / n
		var x: float = lerpf(r.position.x, r.end.x, t) if is_left else lerpf(r.end.x, r.position.x, t)
		pts.append(Vector2(x, r.end.y + pow(t, 3.0) * 6.0))
	return pts


func _poly(pts: PackedVector2Array, color: Color) -> Polygon2D:
	var p: Polygon2D = Polygon2D.new()
	p.polygon = pts
	p.color = color
	p.antialiased = true
	add_child(p)
	return p


func _line(pts: PackedVector2Array, width: float, color: Color, closed: bool = false) -> void:
	var l: Line2D = Line2D.new()
	l.points = pts
	l.width = width
	l.default_color = color
	l.closed = closed
	l.antialiased = true
	add_child(l)


func _rect(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func _round_rect(r: Rect2, rad: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var corners: Array = [[r.end - Vector2(rad, rad), 0.0], [Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5],
		[r.position + Vector2(rad, rad), PI], [Vector2(r.end.x - rad, r.position.y + rad), PI * 1.5]]
	for cr: Array in corners:
		for i: int in 7:
			var t: float = float(cr[1]) + PI * 0.5 * float(i) / 6.0
			out.append((cr[0] as Vector2) + Vector2(cos(t), sin(t)) * rad)
	return out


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
