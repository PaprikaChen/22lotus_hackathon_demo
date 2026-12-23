extends Control
## 灯谜换来的照片：三块碎片共用一张画布，叠在一起就是完整的照片，底下垫一层影子。
## 没拿到的不画。换正式图只换 `pieces`（同尺寸、同画布）。

@export var pieces: Array[Texture2D] = []

const SHADOW := Color(0.0, 0.0, 0.0, 0.45)

var _owned: Array[bool] = [false, false, false]


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func show_piece(index: int, owned: bool) -> void:
	_owned[index] = owned
	queue_redraw()


func is_piece_shown(index: int) -> bool:
	return _owned[index]


func _draw() -> void:
	for pass_index in 2:
		for i in pieces.size():
			if not _owned[i]:
				continue
			if pass_index == 0:
				draw_texture_rect(pieces[i], Rect2(size * Vector2(0.025, 0.03), size), false, SHADOW)
			else:
				draw_texture_rect(pieces[i], Rect2(Vector2.ZERO, size), false)
