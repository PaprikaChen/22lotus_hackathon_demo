extends Control
## 帘边三只香炉的近景：点选、送火、起烟。照片摆在右侧供对照，上面是中间那只。
## 灯谜本身在同一场景的 Puzzle（lantern_puzzle.gd）。
## 只发选择结果；输入锁、对白和进出回忆都归第三庭院 Director。

signal vessel_chosen(index: int)

enum Mode { OFF, CHOOSING, BUSY }
## 从左到右；名字跟着「香炉.psd」的图层（香炉2 / 香炉 / 香炉3），照片上的是 BURNER。
enum Vessel { BURNER_2, BURNER, BURNER_3 }
const DEFAULT_COLD := preload("res://assets/art/sprites/ambient/courtyard_01/censer_unlit.png")
const DEFAULT_SPARK := preload("res://assets/art/sprites/ambient/courtyard_01/censer_lit.png")
const DEFAULT_SMOKE := preload("res://assets/art/sprites/ambient/courtyard_01/censer_smoke.png")
const GOLD := Color("efce96")
# 以中景原画坐标取景；不取前景、玩家、眼睛及飘动的遮挡物。
const CROP := Rect2(6980, 543, 780, 436)
const SCALE := 1.22
const CORNER := Vector2(260, 148)
const BOWL := Rect2(7439, 793, 146, 148)
# 另外两只点不燃，只有冷的样子；位置和关卡里的 IncenseBurner2 / 3 一致。
const BURNER_2_ART := preload("res://assets/art/sprites/interactables/courtyard_03/xianglu_2.png")
const BURNER_3_ART := preload("res://assets/art/sprites/interactables/courtyard_03/xianglu_3.png")
const BURNER_2_RECT := Rect2(7269, 794, 152, 159)
const BURNER_3_RECT := Rect2(7522, 757, 142, 160)
# 照画面由前往后命中。
const VESSEL_BY_OUTLINE := [Vessel.BURNER, Vessel.BURNER_2, Vessel.BURNER_3]
const VESSEL_HINT := "点击香炉送火　　　←  →  选择　　E  送火　　Esc  离开"

@export_group("香炉素材 · 留空时暂借第一庭院")
@export var unlit_texture: Texture2D
@export var ember_texture: Texture2D
@export var smoke_sheet: Texture2D
@export_range(1, 48, 1) var smoke_frames: int = 7
@export_range(1.0, 30.0, 0.1) var smoke_fps: float = 4.0
@export var smoke_rect := Rect2(7404, 464, 179, 356)
@export var ember_point := Vector2(7515, 811)

@export_group("香炉轮廓 · 以近景左上角为原点的原画像素")
@export var burner_outline: PackedVector2Array
@export var burner_2_outline: PackedVector2Array
@export var burner_3_outline: PackedVector2Array

@onready var _photo := $Photo
@onready var _hint: Label = $Hint
@onready var _smoke: Sprite2D = $Window/Smoke
@onready var _window: Control = $Window

var _mode := Mode.OFF
var _closeup := false
var _selection := -1
var _outlines: Array[PackedVector2Array] = []
var _backgrounds: Array[Texture2D] = []
var _held := 0
var _flight := -1.0
var _start: Vector2
var _lit := false
var _pulse := 0.0


func _ready() -> void:
	for shape: PackedVector2Array in [burner_outline, burner_2_outline, burner_3_outline]:
		_outlines.append(_make_outline(shape))
	for i in 3:
		_photo.show_piece(i, true)
	close()


func setup(back: Texture2D, middle: Texture2D) -> void:
	_backgrounds = [back, middle]
	_smoke.texture = smoke_sheet if smoke_sheet else DEFAULT_SMOKE
	_smoke.hframes = smoke_frames if smoke_sheet else 7
	_smoke.set(&"fps", smoke_fps)
	_smoke.scale = smoke_rect.size * SCALE / (_smoke.texture.get_size() / Vector2(_smoke.hframes, 1))
	# 烟根钉在香头，白幕亮起时只放大上方烟团。
	_smoke.position = (ember_point - CROP.position) * SCALE
	_smoke.offset = ((smoke_rect.position - CROP.position) * SCALE - _smoke.position) / _smoke.scale


func open_vessels() -> void:
	_closeup = true
	_hover_at(get_local_mouse_position())
	_photo.show()
	_window.show()
	queue_redraw()


func choose() -> int:
	_mode = Mode.CHOOSING
	_hint.text = VESSEL_HINT
	_hint.show()
	queue_redraw()
	var result: int = await vessel_chosen
	_hint.hide()
	return result


func ignite(from: Vector2) -> void:
	_start = from
	_selection = -1
	_flight = 0.0
	var fly := create_tween()
	fly.tween_property(self, "_flight", 1.0, 0.55).set_trans(Tween.TRANS_SINE)
	await fly.finished
	_lit = true
	await get_tree().create_timer(0.45).timeout
	_smoke.call(&"restart")
	var spread := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	spread.tween_property(_smoke, "scale:x", _smoke.scale.x * 2.8, 0.9).set_delay(1.15)
	await get_tree().create_timer(1.15).timeout


func close() -> void:
	_mode = Mode.OFF
	_closeup = false
	_lit = false
	_flight = -1.0
	_smoke.set(&"playing", false)
	if _smoke.texture:
		_smoke.scale.x = smoke_rect.size.x * SCALE * _smoke.hframes / _smoke.texture.get_width()
	_window.hide()
	_photo.hide()
	_hint.hide()
	queue_redraw()


# 在点击事件发生时命中，不依赖下一帧的光标位置；一次按下只处理一次。
func _input(event: InputEvent) -> void:
	if _mode != Mode.CHOOSING:
		return
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if not click and not event is InputEventMouseMotion:
		return
	if click:
		get_viewport().set_input_as_handled()
	var local := get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouse).position
	_hover_at(local)
	if click and _selection >= 0:
		_commit(_selection)


# 只在初始化时把折角修圆并换算到 View 坐标。命中、填色、描边共用同一条轮廓。
func _make_outline(points: PackedVector2Array) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for i in points.size():
		var point := points[i]
		outline.append(CORNER + point.lerp(points[i - 1], 0.22) * SCALE)
		outline.append(CORNER + point.lerp(points[(i + 1) % points.size()], 0.22) * SCALE)
	return outline


func _hover_at(local: Vector2) -> void:
	_selection = -1
	for i in _outlines.size():
		if Geometry2D.is_point_in_polygon(local, _outlines[i]):
			_selection = VESSEL_BY_OUTLINE[i]
			break


func _commit(index: int) -> void:
	_mode = Mode.BUSY
	vessel_chosen.emit(index)


# 始终采样按键，打开近景的 E 和持续按住的按键都不会选中香炉。
enum KeyEdge { CONFIRM = 1, PREV = 2, NEXT = 4, CANCEL = 8 }


func _process(delta: float) -> void:
	var keys := 0
	if Input.is_action_pressed(&"interact") or Input.is_action_pressed(&"ui_accept"):
		keys |= KeyEdge.CONFIRM
	if Input.is_action_pressed(&"move_left"):
		keys |= KeyEdge.PREV
	if Input.is_action_pressed(&"move_right"):
		keys |= KeyEdge.NEXT
	if Input.is_action_pressed(&"ui_cancel"):
		keys |= KeyEdge.CANCEL
	var pressed := keys & ~_held
	_held = keys
	if _mode == Mode.OFF:
		return
	if _closeup:
		_pulse += delta
		queue_redraw()
	if _mode != Mode.CHOOSING:
		return
	if pressed & KeyEdge.PREV:
		_selection = 2 if _selection < 0 else posmod(_selection - 1, 3)
	elif pressed & KeyEdge.NEXT:
		_selection = (_selection + 1) % 3
	if pressed & KeyEdge.CANCEL:
		_commit(-1)
	elif pressed & KeyEdge.CONFIRM:
		if _selection < 0:
			_selection = 0
		else:
			_commit(_selection)


func _local_rect(source: Rect2) -> Rect2:
	return Rect2(CORNER + (source.position - CROP.position) * SCALE, source.size * SCALE)


func _draw_vessel(vessel: Vessel, art: Texture2D, source: Rect2) -> void:
	draw_texture_rect(art, _local_rect(source), false)
	if _mode == Mode.CHOOSING and _selection == vessel:
		_draw_vessel_glow(_outlines[VESSEL_BY_OUTLINE.find(vessel)])


func _draw_vessel_glow(outline: PackedVector2Array) -> void:
	var strength := 0.88 + 0.12 * sin(_pulse * 3.2)
	draw_colored_polygon(outline, Color(GOLD, 0.14 * strength))
	var edge := outline.duplicate()
	edge.append(outline[0])
	# 宽而淡的烛晕衬着细亮边，保留器身的原画纹理。
	for width: float in [26.0, 19.0, 13.0, 8.0, 4.5]:
		draw_polyline(edge, Color(1.0, 0.69, 0.26, 0.96 * strength / width), width, true)
	draw_polyline(edge, Color(1.0, 0.91, 0.64, strength), 1.65, true)


func _draw() -> void:
	if not _closeup:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("080914db"))
	var frame := _local_rect(CROP)
	draw_rect(frame.grow(8), Color("271e24"))
	for tex in _backgrounds:
		var ratio := tex.get_height() / 1080.0
		draw_texture_rect_region(tex, frame, Rect2(CROP.position * ratio, CROP.size * ratio))
	draw_rect(frame.grow(5), Color("aa916a"), false, 1.5)
	var art := unlit_texture if unlit_texture else DEFAULT_COLD
	if _lit:
		art = ember_texture if ember_texture else DEFAULT_SPARK
	# 由后往前画，亮边跟着自己那只：后面那只的亮边会被前面的挡住。
	_draw_vessel(Vessel.BURNER_3, BURNER_3_ART, BURNER_3_RECT)
	_draw_vessel(Vessel.BURNER_2, BURNER_2_ART, BURNER_2_RECT)
	_draw_vessel(Vessel.BURNER, art, BOWL)
	if _flight >= 0.0:
		var point := _start.lerp(CORNER + (ember_point - CROP.position) * SCALE, _flight)
		point.y -= 93.0 * sin(_flight * PI)
		var glow := 1.0 + 0.12 * sin(_pulse * 12.0)
		for r: float in [38.0, 25.0, 16.0, 9.0]:
			draw_circle(point, r * glow, Color(1.0, 0.56, 0.17, 0.12))
		draw_circle(point, 3.6 if _lit else 5.0, Color("fff0b6"))
