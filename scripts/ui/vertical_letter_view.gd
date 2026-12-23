class_name VerticalLetterView
extends CanvasLayer
## 竖排信笺：屋内压暗，正中一张手绘的旧信纸；信文从右往左竖排，
## 每按一次空格浮现一段，已出现的段落留在纸上。没写到的列留白——
## 纸上剩下的空白本身就在说"信没写完"。
##
## 纸是手绘贴图（`PAPER_TEXTURE`，原稿提亮成旧纸色以托住墨字），朱丝栏程序画。
## 每段墨色深浅不同（`INK`），对应"很多个日子慢慢写的"。
##
## 本节点**只管画面**：不锁玩家、不动流程，那是调用方（Director）的事。
## 用法（一次完整交互）：
##     await view.open()
##     await view.show_caption("……")   # 纸还没出来时：压暗的屋里正中一句旁白
##     await view.show_letter(text)     # 空行分段，每段等一次空格
##     await view.show_caption("……")   # 纸已在：旁白落在信纸下方
##     await view.close()

signal step_finished

const FONT_PATH: String = "res://assets/fonts/汇文明朝体.otf"
## 分段：和 NarrationOverlay 一样，空一行 = 下一段。
const PAGE_SEPARATOR: String = "\n\n"
## 这些标点不放在列首：挤到上一列末尾（避头）。
const NO_COLUMN_START: String = "，。、：；！？）」』"
## 竖排标点：字体里有竖排字形就换成竖排字形，没有就按偏移画。
const VERTICAL_FORMS: Dictionary = {
	"，": "︐", "、": "︑", "。": "︒", "：": "︓", "；": "︔", "！": "︕", "？": "︖", "—": "︱",
}
## 横排标点偏到格子右上角（竖排习惯）。
const CORNER_PUNCT: String = "，。、：；！？"

const BACKDROP: Color = Color(0.03, 0.025, 0.02, 0.82)
const PAPER_TEXTURE: Texture2D = preload(
	"res://assets/art/sprites/interactables/interior_01/letter_paper.png")
## 纸边有深色排线、轮廓起伏，字格要离边这么远（占纸宽、高的比例）。
const PAPER_MARGIN: Vector2 = Vector2(0.075, 0.105)
const RULE: Color = Color(0.70, 0.24, 0.19, 0.55)
const CAPTION_COLOR: Color = Color(0.90, 0.87, 0.80)
## 每段的墨色：深浅、冷暖略有不同，像不同日子、不同的墨。按段循环。
const INK: Array[Color] = [
	Color(0.10, 0.08, 0.07, 0.95),
	Color(0.16, 0.13, 0.11, 0.90),
	Color(0.08, 0.07, 0.08, 0.97),
	Color(0.19, 0.16, 0.13, 0.86),
	Color(0.12, 0.10, 0.09, 0.90),
	Color(0.18, 0.15, 0.13, 0.88),
	Color(0.09, 0.08, 0.08, 0.93),
]

## 信纸最大占屏幕的比例（宽、高）；实际尺寸在这个框内保持贴图长宽比。
@export var paper_ratio: Vector2 = Vector2(0.80, 0.80)
@export var font_size: int = 24
## 字距、列距（相对字号）。
@export var char_step_ratio: float = 1.12
@export var column_step_ratio: float = 1.75
@export var fade_duration: float = 0.35
@export var reveal_duration: float = 0.6
## 每步至少停留这么久才接受推进，防连按一路跳过。
@export var min_hold_time: float = 0.3

var _root: Control = null
var _paper: Control = null
var _paragraph_nodes: Array[Control] = []
var _caption: Label = null
var _hint: Label = null
var _font: Font = null
var _open: bool = false
var _awaiting: bool = false
var _elapsed: float = 0.0
var _accept_held: bool = true
var _revealed: int = 0
var _tweens: Array[Tween] = []
# 版面（`_layout()` 算出）
var _cols_total: int = 0
var _chars_per_col: int = 0
var _char_step: float = 0.0
var _col_step: float = 0.0
var _grid: Rect2 = Rect2()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 80
	_font = load(FONT_PATH) as Font
	_build()


func _process(delta: float) -> void:
	if not _awaiting:
		return
	_elapsed += delta
	var accept: bool = Input.is_action_pressed("ui_accept")
	if _elapsed >= min_hold_time and accept and not _accept_held:
		_finish_step()
	_accept_held = accept


# --- 查询 ----------------------------------------------------------------------

func is_showing() -> bool:
	return _open


func is_paper_visible() -> bool:
	return _paper.visible and _paper.modulate.a > 0.0


func get_revealed_count() -> int:
	return _revealed


func get_paragraph_count() -> int:
	return _paragraph_nodes.size()


func get_caption_text() -> String:
	return _caption.text if _caption.visible else ""


## 当前版面一共多少列、写了多少列（测试 / 调版式用）。
func get_column_usage() -> Vector2i:
	var used: int = 0
	for node: Control in _paragraph_nodes:
		used += (node.get_meta(&"columns") as PackedStringArray).size()
	return Vector2i(used, _cols_total)


# --- 公开流程 --------------------------------------------------------------------

func open() -> void:
	if _open:
		return
	_open = true
	_root.visible = true
	_paper.visible = false
	_caption.visible = false
	await _fade(_root, 1.0, fade_duration)


## 一句旁白，等一次空格。纸没出来时在屏幕正中，纸在时落到信纸下方。
func show_caption(text: String) -> void:
	if not _open:
		await open()
	# 先定宽度再填字、再定一次尺寸：自动换行的 Label 若在零宽时填字，
	# 最小高度会按一字一行算，把整块撑出屏幕。
	_place_caption()
	_caption.text = text
	_caption.visible = true
	_place_caption()
	await _fade(_caption, 1.0, fade_duration)
	await _wait_step()
	await _fade(_caption, 0.0, fade_duration)
	_caption.visible = false


## 铺开信纸，逐段浮现；每段等一次空格。第一段和纸一起出来。
func show_letter(text: String) -> void:
	if not _open:
		await open()
	_set_text(text)
	_paper.visible = true
	_paper.modulate.a = 0.0
	await _fade(_paper, 1.0, fade_duration)
	for i: int in _paragraph_nodes.size():
		_revealed = i + 1
		await _fade(_paragraph_nodes[i], 1.0, reveal_duration)
		await _wait_step()


func close() -> void:
	if not _open:
		return
	_awaiting = false
	_hint.visible = false
	await _fade(_root, 0.0, fade_duration)
	_root.visible = false
	_paper.visible = false
	_caption.visible = false
	_open = false


## 测试 / 强制推进：不依赖键盘也能推进当前这一步。
func advance() -> void:
	if _awaiting:
		_finish_step()


# --- 排版（静态，方便测试） ------------------------------------------------------

static func split_paragraphs(text: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for raw: String in text.split(PAGE_SEPARATOR):
		var p: String = raw.strip_edges().replace("\n", "")
		if not p.is_empty():
			out.append(p)
	return out


## 一段切成若干列，每列最多 `per_col` 字；列首遇到避头标点就挂到上一列末尾。
static func split_columns(paragraph: String, per_col: int) -> PackedStringArray:
	var cols: PackedStringArray = PackedStringArray()
	var cur: String = ""
	for ch: String in paragraph:
		if cur.length() >= per_col:
			if NO_COLUMN_START.contains(ch):
				cur += ch
				continue
			if ch == "—" and cur.length() > 1 and not cur.ends_with("—"):
				# 破折号不打头：把上一列最后一个字带下来，和破折号同列。
				cols.append(cur.left(-1))
				cur = cur.right(1)
			elif ch == "—" and cur.length() > 2:
				# 双破折号不拆到两列：连同前面一个字一起带下来。
				cols.append(cur.left(-2))
				cur = cur.right(2)
			else:
				cols.append(cur)
				cur = ""
		cur += ch
	if not cur.is_empty():
		cols.append(cur)
	return cols


# --- 搭建 ----------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.modulate.a = 0.0
	_root.visible = false
	add_child(_root)

	var dim: ColorRect = ColorRect.new()
	dim.name = "Backdrop"
	dim.color = BACKDROP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	_paper = Control.new()
	_paper.name = "Paper"
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.visible = false
	_paper.draw.connect(_draw_paper)
	_root.add_child(_paper)

	_caption = Label.new()
	_caption.name = "Caption"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.add_theme_font_override(&"font", _font)
	_caption.add_theme_font_size_override(&"font_size", 22)
	_caption.add_theme_color_override(&"font_color", CAPTION_COLOR)
	_caption.visible = false
	_root.add_child(_caption)

	_hint = Label.new()
	_hint.name = "ContinueHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.text = "空格 ▸"
	_hint.add_theme_font_size_override(&"font_size", 15)
	_hint.add_theme_color_override(&"font_color", Color(CAPTION_COLOR, 0.45))
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -110.0
	_hint.offset_top = -48.0
	_hint.offset_right = -36.0
	_hint.offset_bottom = -20.0
	_hint.visible = false
	_root.add_child(_hint)


## 按视口算信纸、朱丝栏格子；字放不下就缩字号。
func _layout(view: Vector2, columns_needed: Callable) -> void:
	var texture_size: Vector2 = PAPER_TEXTURE.get_size()
	var limit: Vector2 = view * paper_ratio / texture_size
	var paper_size: Vector2 = texture_size * minf(limit.x, limit.y)
	_paper.position = (view - paper_size) * 0.5 - Vector2(0, view.y * 0.03)
	_paper.size = paper_size
	var size: int = font_size
	while true:
		_char_step = size * char_step_ratio
		_col_step = size * column_step_ratio
		var margin: Vector2 = paper_size * PAPER_MARGIN
		_grid = Rect2(margin, paper_size - margin * 2.0)
		_chars_per_col = int(_grid.size.y / _char_step)
		_cols_total = int(_grid.size.x / _col_step)
		if int(columns_needed.call(_chars_per_col)) <= _cols_total or size <= 14:
			break
		size -= 1
	_paper.set_meta(&"font_size", size)
	# 格子居中
	var used_w: float = _cols_total * _col_step
	_grid.position.x = (paper_size.x - used_w) * 0.5
	_grid.size.x = used_w
	var used_h: float = _chars_per_col * _char_step
	_grid.position.y = (paper_size.y - used_h) * 0.5
	_grid.size.y = used_h


func _set_text(text: String) -> void:
	for node: Control in _paragraph_nodes:
		node.queue_free()
	_paragraph_nodes.clear()
	_revealed = 0
	var paragraphs: PackedStringArray = split_paragraphs(text)
	_layout(_root.get_viewport_rect().size, _columns_counter(paragraphs))
	var col: int = 0
	for i: int in paragraphs.size():
		var cols: PackedStringArray = split_columns(paragraphs[i], _chars_per_col)
		var node: Control = Control.new()
		node.name = "Paragraph%d" % i
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.size = _paper.size
		node.modulate.a = 0.0
		node.set_meta(&"columns", cols)
		node.set_meta(&"first_column", col)
		node.set_meta(&"ink", INK[i % INK.size()])
		node.draw.connect(_draw_paragraph.bind(node))
		_paper.add_child(node)
		_paragraph_nodes.append(node)
		col += cols.size()
	_paper.queue_redraw()


func _columns_counter(paragraphs: PackedStringArray) -> Callable:
	return func(per_col: int) -> int:
		var n: int = 0
		for p: String in paragraphs:
			n += split_columns(p, per_col).size()
		return n


## 按给定视口排一遍（不建节点），返回（写了多少列，一共多少列）。测试 / 调版式用。
func layout_for(view: Vector2, text: String) -> Vector2i:
	var paragraphs: PackedStringArray = split_paragraphs(text)
	_layout(view, _columns_counter(paragraphs))
	var used: int = _columns_counter(paragraphs).call(_chars_per_col)
	return Vector2i(used, _cols_total)


func get_layout_font_size() -> int:
	return _paper.get_meta(&"font_size", font_size)


func _place_caption() -> void:
	var view: Vector2 = _root.get_viewport_rect().size
	if _paper.visible:
		var bottom: float = _paper.position.y + _paper.size.y
		_caption.position = Vector2(0, bottom + 8.0)
		_caption.size = Vector2(view.x, view.y - bottom - 16.0)
	else:
		_caption.position = Vector2(view.x * 0.15, 0)
		_caption.size = Vector2(view.x * 0.7, view.y)


# --- 绘制 ----------------------------------------------------------------------

func _draw_paper() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, _paper.size)
	_paper.draw_texture_rect(PAPER_TEXTURE, Rect2(Vector2(6, 8), r.size), false,
		Color(0, 0, 0, 0.35)) # 投影
	_paper.draw_texture_rect(PAPER_TEXTURE, r, false)
	# 朱丝栏：上下两道横线 + 每列之间一道竖线
	var g: Rect2 = _grid.grow_individual(0, 10, 0, 10)
	_paper.draw_line(g.position, Vector2(g.end.x, g.position.y), RULE, 2.0)
	_paper.draw_line(Vector2(g.position.x, g.end.y), g.end, RULE, 2.0)
	for c: int in _cols_total + 1:
		var x: float = _grid.position.x + c * _col_step
		_paper.draw_line(Vector2(x, g.position.y), Vector2(x, g.end.y), RULE, 1.0)


func _draw_paragraph(node: Control) -> void:
	var cols: PackedStringArray = node.get_meta(&"columns")
	var first: int = node.get_meta(&"first_column")
	var ink: Color = node.get_meta(&"ink")
	var size: int = _paper.get_meta(&"font_size", font_size)
	var ascent: float = _font.get_ascent(size)
	for k: int in cols.size():
		# 从右往左：第 0 列贴最右边
		var center_x: float = _grid.end.x - (first + k + 0.5) * _col_step
		var text: String = cols[k]
		for i: int in text.length():
			var ch: String = text[i]
			var top: float = _grid.position.y + i * _char_step
			_draw_glyph(node, ch, center_x, top, size, ascent, ink)


func _draw_glyph(node: Control, ch: String, center_x: float, top: float, size: int,
		ascent: float, ink: Color) -> void:
	var vertical: String = VERTICAL_FORMS.get(ch, "")
	if not vertical.is_empty() and _font.has_char(vertical.unicode_at(0)):
		ch = vertical
	elif ch == "—":
		# 字体没有竖排破折号：直接画一道竖线占满格子。
		var x: float = center_x
		node.draw_line(Vector2(x, top + 1.0), Vector2(x, top + _char_step - 1.0), ink, maxf(1.5, size * 0.07))
		return
	var code: int = ch.unicode_at(0)
	var w: float = _font.get_char_size(code, size).x
	var pos: Vector2 = Vector2(center_x - w * 0.5, top + ascent)
	if CORNER_PUNCT.contains(ch):
		pos += Vector2(size * 0.35, -size * 0.45) # 横排标点挪到格子右上
	_font.draw_char(node.get_canvas_item(), pos, code, size, ink)


# --- 内部 ----------------------------------------------------------------------

func _wait_step() -> void:
	_elapsed = 0.0
	_accept_held = true # 进场时视为已按下，免得上一下顺延推进
	_awaiting = true
	_hint.visible = true
	await step_finished


func _finish_step() -> void:
	_awaiting = false
	_hint.visible = false
	step_finished.emit()


func _fade(target: CanvasItem, alpha: float, duration: float) -> void:
	if duration <= 0.0:
		target.modulate.a = alpha
		return
	var t: Tween = create_tween()
	t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS) # 暂停期间也要能淡入淡出
	t.tween_property(target, "modulate:a", alpha, duration)
	_tweens.append(t)
	await t.finished
	_tweens.erase(t)


func _exit_tree() -> void:
	for t: Tween in _tweens:
		if t != null and t.is_valid():
			t.kill()
