extends Node2D
## 第三庭院的落笺和借火演出：灯笼垂下字条；墓前的烛火飞到丽娘手里，换成持烛的待机和步行帧。
## 进度交给本关 Director。

const CANDLE := preload("res://resources/sprite_frames/liniang_candle.tres")
const SLIPS := preload("res://assets/shaders/lantern_slips.gdshader")
const PAPER_SOUND := preload("res://assets/audio/sfx/paper/paper_page_turn.wav")
# 持烛步行六个单格的烛芯，按 liniang_Candle_centered.png 的 512 方格计
# （各帧已按头部居中平移，见 tools/center_sprite_frames.py --ref）。
const WICKS := [Vector2(274, 166), Vector2(273, 169), Vector2(273, 167),
		Vector2(272, 167), Vector2(273, 169), Vector2(272, 167)]
# 持烛待机四帧（liniang_Candle_idle.png）只有眼睛在动，烛芯同一个位置。
const IDLE_WICK := Vector2(272, 167)
const ASH := Vector2(4507, 495)

@onready var _actor: AnimatedSprite2D = $"../Player/PlayerVisual/Sprite"
@onready var _normal: SpriteFrames = _actor.sprite_frames
@onready var _lamps: Array[Sprite2D] = [$"../Lanterns/LanternOne/Art", $"../Lanterns/LanternTwo/Art"]
@onready var _camera: Camera2D = $"../FollowCamera2D"
@onready var _shade: Polygon2D = $Shade
@onready var _sound: AudioStreamPlayer = $Rustle

var _paper := ShaderMaterial.new()
var _clock := 0.0
var _carry := false
var _borrowing := false
var _travel := 0.0
var _gust := 0.0
var _tomb_flame: Vector2
var _ember := 0.0
var _zoom: Vector2
var _halo := GradientTexture2D.new()


func _ready() -> void:
	_paper.shader = SLIPS
	_sound.stream = PAPER_SOUND
	_sound.max_polyphony = 3
	_halo.width = 128
	_halo.height = 128
	_halo.fill = GradientTexture2D.FILL_RADIAL
	_halo.fill_from = Vector2(0.5, 0.5)
	_halo.fill_to = Vector2(1, 0.5)
	_halo.gradient = Gradient.new()
	_halo.gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	_halo.gradient.colors = PackedColorArray([Color("ffcc80b0"), Color("ffac483c"), Color("ff862400")])


func apply_candle(carrying: bool) -> void:
	_carry = carrying
	_ember = 0.0
	var frames := CANDLE if carrying else _normal
	if _actor.sprite_frames != frames:
		var pose := _actor.animation
		_actor.sprite_frames = frames
		_actor.play(pose)
	queue_redraw()


func foreshadow() -> void:
	_ember = 1.0
	create_tween().tween_property(self, "_ember", 0.0, 1.45).set_trans(Tween.TRANS_SINE)


func unfold() -> void:
	_zoom = _camera.zoom
	for lamp in _lamps:
		lamp.material = _paper
		lamp.get_node("../BrightnessPulse").set_process(false)
		lamp.self_modulate = Color.WHITE
	_paper.set_shader_parameter(&"elapsed", 0.0)
	var show := create_tween().set_parallel()
	show.tween_property(_shade, "modulate:a", 0.48, 0.32)
	show.tween_property(_camera, "zoom", _zoom * 1.08, 0.9).set_trans(Tween.TRANS_SINE)
	show.tween_property(_paper, "shader_parameter/elapsed", 1.4, 1.4)
	for i in 3:
		show.tween_callback(_sound.play).set_delay(0.10 + i * 0.32)
	await show.finished


## 解谜界面收起后：镜头和暗场还原，字条留在灯下。
func settle_slips() -> void:
	var back := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	back.tween_property(_camera, "zoom", _zoom, 0.6)
	back.tween_property(_shade, "modulate:a", 0.0, 0.6)
	await back.finished
	for lamp in _lamps:
		lamp.material = null
		lamp.get_node("../BrightnessPulse").set_process(true)


## 墓前的烛火飘到手边；火一到，丽娘换成持烛的姿势。
func borrow_fire(flame: Vector2) -> void:
	_tomb_flame = flame
	_travel = 0.0
	_borrowing = true
	var take := create_tween()
	take.tween_property(self, "_travel", 1.0, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await take.finished
	_borrowing = false
	apply_candle(true)
	flutter()


func flutter() -> void:
	_gust = 1.0
	create_tween().tween_property(self, "_gust", 0.0, 1.4)


func _process(delta: float) -> void:
	if _carry or _borrowing or _ember > 0.0:
		_clock += delta
		queue_redraw()


## 当前画面里烛芯的世界坐标；火还没到手时，按持烛待机算。
func wick_position() -> Vector2:
	var walking := _carry and _actor.animation == &"walk"
	var wick: Vector2 = WICKS[_actor.frame] if walking else IDLE_WICK
	var offset := wick - Vector2(256, 256)
	if _actor.flip_h:
		offset.x = -offset.x
	return _actor.to_global(offset + _actor.offset)


func _draw() -> void:
	if _ember > 0.0:
		draw_texture_rect(_halo, Rect2(ASH - Vector2(33, 33), Vector2(66, 66)), false, Color(1, 1, 1, _ember))
		draw_circle(ASH, 2.0, Color(1.0, 0.52, 0.28, _ember))
	if _borrowing:
		var spark := _tomb_flame.lerp(wick_position(), _travel) - Vector2(0, sin(PI * _travel) * 46.0)
		var glow := 24.0 + _travel * 20.0
		draw_texture_rect(_halo, Rect2(spark - Vector2.ONE * glow, Vector2.ONE * glow * 2.0), false)
		draw_circle(spark, 3.0, Color("ffdda3"), true, -1, true)
	if not _carry:
		return
	var point := wick_position()
	var near := 1.0 - smoothstep(150.0, 650.0, absf(point.x - ASH.x))
	var radius := 44.0 + near * 26.0 + sin(_clock * 6.0) * 3.0
	draw_texture_rect(_halo, Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false)
	var lean := -4.0 - _gust * 19.0 + sin(_clock * 3.6) * 1.4
	var tip := point + Vector2(lean, -9.0 + sin(_clock * 8.0))
	draw_colored_polygon(PackedVector2Array([point + Vector2(-3, 0), tip,
			point + Vector2(3, -1), point + Vector2(1, 4)]), Color("ffbf67cd"))
	draw_circle(point, 2.2, Color("fff1bd"), true, -1, true)
