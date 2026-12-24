extends Node2D
## 自由摆放的一幕里，每块皮影"原位"上的投影（目前只有第三幕：9 块，最容易不知道往哪放）。
##
## 只提示、不强制：
##   没拿东西   还没摆的皮影各有一片淡影，合起来就是整幅景的样子；
##   拿起一块   它自己的影子亮起来，其余再淡一层；书变半透明，露出被书挡住的落点；
##   摆上台     这块的影子收走（放在别处也收），再拿起来又会亮。
## 对不对得上由 CollagePiece.home_spot / CollageBoard.release() 管，这里只画。
## 挂在 CollageBoard 下，坐标、前后层级都和摆好的皮影一样。

const HINT_SHADER := preload("res://assets/shaders/puppet_place_hint.gdshader")
## 拿着别的皮影时，其余影子剩几成。
const OTHERS_RATIO: float = 0.45
const HIGHLIGHT_ALPHA: float = 0.62
## 拖动时书剩多少不透明。
const TRAY_DRAG_ALPHA: float = 0.28
## 浓淡变化从 0 到满要多久（秒）。
const FADE_SECONDS: float = 0.45

## 平时的浓淡（0 = 看不见）。
var idle_alpha: float = 0.2

var _board: CollageBoard = null
var _tray: Node2D = null
var _hints: Dictionary = {} # CollagePiece -> Sprite2D
var _elapsed: float = 0.0


## 在皮影进书之前调用：这时 `home_spot` 和 `z_index` 都是它在台上的值。
func setup(board: CollageBoard, tray: Node2D, pieces: Array[CollagePiece]) -> void:
	_board = board
	_tray = tray
	for piece: CollagePiece in pieces:
		if piece.home_spot_radius <= 0.0:
			continue
		var material_: ShaderMaterial = ShaderMaterial.new()
		material_.shader = HINT_SHADER
		var hint: Sprite2D = Sprite2D.new()
		hint.name = "Hint_%s" % piece.piece_id
		hint.texture = (piece.get_node(^"Sprite") as Sprite2D).texture
		hint.position = piece.home_spot
		hint.z_index = piece.z_index
		hint.material = material_
		add_child(hint)
		_hints[piece] = hint


func get_hint(piece: CollagePiece) -> Sprite2D:
	return _hints.get(piece, null) as Sprite2D


## 这块皮影的影子此刻该不该亮着（测试也用它）。
func is_hinting(piece: CollagePiece) -> bool:
	return _hints.has(piece) and _board.is_active() and not piece.is_placed()


func is_highlighted(piece: CollagePiece) -> bool:
	return is_hinting(piece) and _board.get_dragging() == piece


func _process(delta: float) -> void:
	_elapsed += delta
	var step: float = delta / FADE_SECONDS
	var dragging: bool = _board.get_dragging() != null
	var breath: float = 0.5 + 0.5 * sin(_elapsed * 2.2)
	for piece: CollagePiece in _hints:
		var hint: Sprite2D = _hints[piece]
		var alpha: float = 0.0
		if is_highlighted(piece):
			alpha = HIGHLIGHT_ALPHA + 0.1 * breath
		elif is_hinting(piece):
			alpha = idle_alpha * (OTHERS_RATIO if dragging else 0.85 + 0.3 * breath)
		_approach(hint, &"strength", alpha, step)
		_approach(hint, &"highlight", 1.0 if is_highlighted(piece) else 0.0, step * 1.8)
		hint.visible = float(hint.get_meta(&"strength", 0.0)) > 0.001
	# 书收掉以后（只剩"开演"印）不再变淡。
	var tray_alpha: float = TRAY_DRAG_ALPHA if dragging and not _board.is_tray_closed() else 1.0
	_tray.modulate.a = move_toward(_tray.modulate.a, tray_alpha, step * 1.4)


func _approach(hint: Sprite2D, parameter: StringName, target: float, step: float) -> void:
	var value: float = move_toward(float(hint.get_meta(parameter, 0.0)), target, step)
	hint.set_meta(parameter, value)
	(hint.material as ShaderMaterial).set_shader_parameter(parameter, value)
