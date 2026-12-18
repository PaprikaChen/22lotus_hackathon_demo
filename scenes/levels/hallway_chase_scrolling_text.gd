extends Node2D
## 右侧每列文字独立下滚，整列离开画面后从上方接回循环。

const COLUMN_SPEEDS: Array[float] = [43.5, 61.5, 49.5, 70.5, 54.0, 36.0, 66.0, 46.5]

var _columns: Array[Sprite2D] = []


func _ready() -> void:
	for child: Node in get_children():
		if child is Sprite2D and child.texture != null:
			_columns.append(child)


func _process(delta: float) -> void:
	var screen_in_local: Rect2 = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	for i: int in _columns.size():
		var column: Sprite2D = _columns[i]
		var rect: Rect2 = column.get_rect()
		var start: float = screen_in_local.position.y - rect.end.y
		var end: float = screen_in_local.end.y - rect.position.y
		var speed: float = COLUMN_SPEEDS[i % COLUMN_SPEEDS.size()]
		var next_y: float = column.position.y + speed * delta
		column.position.y = start + fposmod(next_y - end, end - start) if next_y >= end else next_y
