extends Cutscene
## 花窗现身。只演画面与对白；导演收到 finished 后才允许关卡激活追兵。

const SERVANT := "■■，您不是早已逃出府去了么……\n既回来了，便休怪小的。这一回，小的再不能放您走了。\n若再叫您走脱了，主君……主君非活活打死小的不可！"
const LINIANG := "那是……什么东西……\n此处留不得了……只得往左边逃了。"
const SHOCKED := preload("res://assets/art/sprites/liniang/liniang_portrait_scared.png")
const CHANGE_SECONDS := 3.25
const CLOSE_ZOOM := 2.35
const WIDE_ZOOM := 1.42
const CLOSE_Y := 151.0
const WIDE_Y := 220.0

@onready var _normal: Sprite2D = $"../Background/Art/Mid/WindowServant"
@onready var _ghost: ChaseGhost = $"../Ghost"
@onready var _boss: Node2D = $"../Ghost/Visual"
@onready var _camera: Camera2D = $"../FollowCamera2D"
@onready var _dialogue: CanvasLayer = $"../DialogueBox"
@onready var _dimmer: ColorRect = $"../DialogueBox/WorldDimmer/Dimmer"
@onready var _bars: FrameBars = $"../FrameBars"
var _hidden: Array[Node] = []
var _old_zoom: Vector2
var _old_height: float
var _old_dim: float
var _old_click: bool
var _old_mode: Node.ProcessMode
var _old_pause: bool
var _timer: Tween
var _tremor: Tween
var _rest_offset: Vector2
var _mask: TextureRect
var _origin: Vector2


func _perform() -> void:
	_old_pause = get_tree().paused
	_old_mode = _boss.process_mode
	_old_height = _bars.gameplay_height
	_old_zoom = _camera.zoom
	_old_dim = _dimmer.modulate.a
	_old_click = _dialogue.advance_on_click
	_origin = _normal.global_position
	$"../FollowCamera2D/ScreenShake".stop()
	get_tree().paused = true
	_dialogue.advance_on_click = true
	_dimmer.modulate.a = 0.38
	# 主角和近景在特写外，露出原画右侧花窗。正常人始终在墙后。
	for item in [_get_player(), $"../UI", $"../LineArtLayer",
			$"../Background/Art/FrontText", $"../Background/Art/Near/NearRoof03",
			$"../Background/Art/Near/NearRailing04", $"../Background/Art/Front"]:
		if item.visible:
			_hidden.append(item)
			item.hide()
	_shot(CLOSE_ZOOM, CLOSE_Y)
	_bars.gameplay_height = 576.0
	# 不等长的三次局部闪现，间距逐次收紧，最后一次停在窗内。
	_timer = _timeline()
	for beat: Vector3 in [Vector3(-16, 0.38, 0.09), Vector3(0, 0, 0.16),
			Vector3(8, 0.78, 0.12), Vector3(0, 0, 0.075), Vector3(-3, 1, 0.08)]:
		_timer.tween_callback(_flash.bind(beat.x, beat.y))
		_timer.tween_interval(beat.z)
	_timer.tween_property(_normal, "global_position", _origin, 0.17)
	await _timer.finished
	_dialogue.line_shown.connect(_on_servant_line)
	_dialogue.show_text(SERVANT, null, "家丁")
	_mask_name()
	await _dialogue.closed
	_stop_tremor()
	if not is_playing():
		return
	_mask.queue_free()
	_boss.process_mode = Node.PROCESS_MODE_ALWAYS
	_change(0.0)
	_ghost.show()
	_timer = _timeline()
	_timer.tween_method(_change, 0.0, 1.0, CHANGE_SECONDS)
	_timer.tween_interval(0.38)
	await _timer.finished
	# 两张立绘共用画布，沿用常态的裁切，换表情时保持脸的位置和大小。
	var portrait := AtlasTexture.new()
	portrait.atlas = SHOCKED
	portrait.region = (_dialogue.liniang_portrait as AtlasTexture).region
	_dialogue.show_text(LINIANG, portrait, "丽娘")
	await _dialogue.closed
	if not is_playing():
		return
	_restore()
	finish()


## 只在家丁末句震动整层，背景、镜头和黑幕保持静止。
func _on_servant_line(line: String) -> void:
	if line != SERVANT.get_slice("\n", 2):
		return
	_rest_offset = _dialogue.offset
	_tremor = _timeline().set_loops()
	for shift: Vector2 in [Vector2(-3, 1), Vector2(2, -2), Vector2(-1, 2),
			Vector2(3, 0), Vector2(-2, -1), Vector2(1, 1)]:
		_tremor.tween_property(_dialogue, "offset", _rest_offset + shift, 0.045)


func _stop_tremor() -> void:
	if _dialogue.line_shown.is_connected(_on_servant_line):
		_dialogue.line_shown.disconnect(_on_servant_line)
	if _tremor != null:
		_tremor.kill()
		_tremor = null
		_dialogue.offset = _rest_offset


func _timeline() -> Tween:
	return create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)


func _flash(dx: float, alpha: float) -> void:
	_normal.visible = alpha > 0.0
	_normal.global_position = _origin + Vector2(dx, absf(dx) * 0.5)
	_normal.modulate = Color(1.0, 1.0, 1.0, alpha)


## 始终把右沿压在墙边。放宽视野时保留窗沿和最终落地的底座。
func _shot(magnification: float, center_y: float) -> void:
	_camera.zoom = Vector2.ONE * magnification
	_camera.offset = Vector2.ZERO
	_camera.force_update_scroll()
	var half_width := get_viewport().get_visible_rect().size.x * 0.5 / magnification
	var focus := Vector2(_camera.limit_right - half_width, center_y)
	_camera.offset = focus - _camera.get_screen_center_position()
	_camera.force_update_scroll()


func _change(t: float) -> void:
	var push := smoothstep(0.23, 0.84, t)
	var weight := smoothstep(0.44, 0.88, t)
	var strain := sin(PI * push)
	var impact := sin(PI * smoothstep(0.85, 1.0, t))
	var widen := smoothstep(0.16, 0.94, t)
	var landing := clampf((t - 0.87) / 0.13, 0.0, 1.0)
	var jolt := 5.0 * sin(landing * TAU * 2.0) * (1.0 - landing) * (1.0 - landing)
	_shot(lerpf(CLOSE_ZOOM, WIDE_ZOOM, widen), lerpf(CLOSE_Y, WIDE_Y, widen) - 12.0 * strain + jolt)
	_bars.gameplay_height = lerpf(576.0, _old_height, widen)
	_normal.modulate = Color.WHITE.lerp(Color(0.32, 0.09, 0.12, 0.0), smoothstep(0.12, 0.54, t))
	_normal.visible = t < 0.54
	# 窗内头顶贴着拱沿，先探肩，再把下半身拖下窗台。触地时重量压到底座。
	var sill := _origin + Vector2(20.0, 205.0)
	var start := sill - _ghost.global_position
	_boss.position = Vector2(start.x * (1.0 - push) - 18.0 * strain, start.y * (1.0 - weight))
	_boss.scale = Vector2(lerpf(0.44, 1.0, push) - 0.09 * strain + 0.055 * impact,
			lerpf(0.48, 1.0, weight) - 0.065 * impact)
	_boss.set_window_progress(t)


## 首句只存两个占位符。按对白框实际字体量出两字宽，像素块不含姓名原文。
func _mask_name() -> void:
	var label := _dialogue.get_node("Root/Panel/Margin/HBox/TextColumn/TextLabel") as Label
	var font := label.get_theme_font(&"font")
	var px := label.get_theme_font_size(&"font_size")
	var full := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var width := font.get_string_size("■■", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	# 黑底白字的 Boss 框上用浅灰马赛克，否则深色块会和底色糊在一起。
	var boss: bool = _dialogue.is_boss_style()
	var dark := Color("7d737a") if boss else Color("130f18")
	var light := Color("d9d2d6") if boss else Color("695660")
	var tiles := Image.create(13, 6, false, Image.FORMAT_RGBA8)
	for y in 6:
		for x in 13:
			var k := (x * 13 + y * 7 + x * y * 3) % 11
			tiles.set_pixel(x, y, dark.lerp(light, float(k) / 12.0))
	_mask = TextureRect.new()
	_mask.name = "RedactedName"
	_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mask.texture = ImageTexture.create_from_image(tiles)
	label.add_child(_mask)
	_mask.set_anchors_preset(Control.PRESET_CENTER)
	_mask.offset_left = -full * 0.5 - 1.0
	_mask.offset_right = _mask.offset_left + width + 2.0
	_mask.offset_top = -px * 0.5
	_mask.offset_bottom = px * 0.5
	_dialogue.line_shown.connect(_mask.hide.unbind(1), CONNECT_ONE_SHOT)


func _restore() -> void:
	_normal.hide()
	_normal.global_position = _origin
	_normal.modulate = Color.WHITE
	_boss.position = Vector2.ZERO
	_boss.scale = Vector2.ONE
	_boss.set_window_progress(1.0)
	_boss.process_mode = _old_mode
	_dialogue.advance_on_click = _old_click
	_dimmer.modulate.a = _old_dim
	_bars.gameplay_height = _old_height
	_camera.zoom = _old_zoom
	_camera.offset = Vector2.ZERO
	_camera.force_update_scroll()
	for item in _hidden:
		item.show()
	_hidden.clear()
	get_tree().paused = _old_pause


func skip() -> void:
	if not is_playing():
		return
	_timer.kill()
	_stop_tremor()
	if is_instance_valid(_mask):
		_mask.queue_free()
	_restore()
	finish()
	if _dialogue.is_showing():
		_dialogue.hide_box()


func _exit_tree() -> void:
	if is_playing():
		get_tree().paused = _old_pause
