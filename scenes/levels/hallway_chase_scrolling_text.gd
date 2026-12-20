extends Node2D
## 八列手书保持直立，沿用各列的彩稿、线稿和波前材质。

const COLUMN_SPEEDS: Array[float] = [43.5, 61.5, 49.5, 70.5, 54.0, 36.0, 66.0, 46.5]
const LOOP_GAP := 22.0
enum Beat { FREE, LOOK, HOLD, RELEASE, ESCAPE }

var reverse: bool = false
var pressure: float = 0.0
var _columns: Array[Sprite2D] = []
var _sheets: Array[Node2D] = []
var _player: Node2D
var _beat: Beat = Beat.FREE
var _time: float = 0.0
var _focus_x: float = 0.0
var _release_strength: float = 0.0


func setup(player: Node2D) -> void:
	_player = player
	for child: Node in get_children():
		if child is Sprite2D and child.texture != null:
			_columns.append(child)
	for i: int in _columns.size():
		var original: Sprite2D = _columns[i]
		var sheet := Node2D.new()
		sheet.material = original.material
		add_child(sheet)
		sheet.draw.connect(_draw_column.bind(sheet, original.texture, i < 5))
		_sheets.append(sheet)
		original.hide()


func look_around() -> void:
	_beat = Beat.LOOK
	_time = 0.0


func focus_on_precepts() -> void:
	_beat = Beat.HOLD
	_time = 0.0
	_focus_x = _player.global_position.x


func start_escape(first_time: bool) -> void:
	reset_pose()
	reverse = true
	if first_time:
		_beat = Beat.ESCAPE
		_time = 0.0


func reset_pose() -> void:
	_beat = Beat.FREE
	pressure = 0.0
	reverse = false
	modulate.a = 1.0


func _process(delta: float) -> void:
	_update_cues(delta)
	scroll(delta)


func scroll(delta: float) -> void:
	var screen: Rect2 = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var direction: float = -1.0 if reverse else 1.0
	for i: int in _columns.size():
		var column: Sprite2D = _columns[i]
		var height: float = column.get_rect().size.y
		var y: float = column.position.y + COLUMN_SPEEDS[i] * delta * direction
		# 靠近独白与起跑点的几列首尾续接。
		var period: float = height + LOOP_GAP if i < 5 else screen.size.y + height
		column.position.y = screen.end.y - fposmod(screen.end.y - y, period)
		_sheets[i].position = column.position


## 保留初见文字时的亮度和镜头提示，走开后恢复。
func _update_cues(delta: float) -> void:
	_time += delta
	match _beat:
		Beat.LOOK:
			pressure = .58 * smoothstep(0.0, 1.12, _time)
		Beat.HOLD:
			pressure = lerpf(.58, 1.0, smoothstep(0.0, .58, _time))
			if absf(_player.global_position.x - _focus_x) > 115.0:
				_release_strength = pressure
				_beat = Beat.RELEASE
				_time = 0.0
		Beat.RELEASE:
			pressure = _release_strength * (1.0 - smoothstep(0.0, .52, _time))
			if _time >= .52:
				_beat = Beat.FREE
		Beat.ESCAPE:
			modulate.a = lerpf(.42, 1.0, smoothstep(0.0, .22, _time))
			if _time >= .22:
				_beat = Beat.FREE


func _draw_column(sheet: Node2D, texture: Texture2D, loop: bool) -> void:
	sheet.draw_texture(texture, Vector2.ZERO)
	if loop:
		var offset := Vector2(0.0, texture.get_height() + LOOP_GAP)
		sheet.draw_texture(texture, -offset)
		sheet.draw_texture(texture, offset)
