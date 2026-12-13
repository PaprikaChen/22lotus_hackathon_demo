class_name ShadowBackstage
extends Control
## 戏台背面（interior_02 皮影戏用），妈妈的第一人称视角：
## 低头看见自己的两只手握着竿子（伸向前面被灯照透的幕布），轻轻摇。
##
## 美术来自 `皮影幕后（合并版.psd`（2944×1656 画布），图层按原位裁切导出到
## `assets/art/sprites/backstage/`，偏移见同目录 `backstage_layers.json`。
## 整张画布按视口等比缩放、居中。爸爸的手见 `DAD_ART_SUFFIX` / `DAD_SCALE`。
## 提供：
##   - `open_flip()` / `close_flip()`：像翻纸一样从右边翻进 / 翻出；
##   - `set_open()`：瞬间打开 / 关上（黑幕下切换用）；
##   - 妈妈双手固定的轻摇循环（`start_sway()` / `stop_sway()`）：手绕手腕摆，
##     袖子不动、盖住手腕；
##   - `play_dad_frames()`：三帧硬切定格——爸爸（站在她身后）更大的两只手
##     突然从左右两侧下方压进来（张开）、逼近（张开，画在原位）、盖住她的拳头
##     （握），画面四周一帧比一帧暗；第三帧落下时妈妈的手停住。
## 不碰玩家、不知道第几幕；流程由关卡驱动。

signal dad_frame_shown(frame: int)

const ART_DIR: String = "res://assets/art/sprites/backstage/"
const CANVAS: Vector2 = Vector2(2944, 1656)
const FONT_PATH: String = "res://assets/fonts/汇文明朝体.otf"
## 图层在 PSD 画布上的左上角（与 backstage_layers.json 一致）。
const LAYER_OFFSETS: Dictionary = {
	&"backstage_bg": Vector2(0, 0),
	&"mom_left_hand": Vector2(660, 0),
	&"mom_left_sleeve": Vector2(262, 1401),
	&"mom_right_hand": Vector2(1309, 0),
	&"mom_right_sleeve": Vector2(1540, 1356),
	&"dad_open_left": Vector2(675, 630),
	&"dad_open_right": Vector2(1543, 629),
	&"dad_grip_left": Vector2(679, 723),
	&"dad_grip_right": Vector2(1578, 724),
}
## 手腕支点（画布坐标）：袖口上沿和手相交处。
const MOM_WRISTS: Array[Vector2] = [Vector2(944, 1402), Vector2(1830, 1356)]
## 爸爸的手用调过色的版本（`*_scholar.png`：原图偏暖偏暗 50%，书生的手），
## 并以图层底边中点为锚放大一圈，手腕仍从画面底边伸进来。
const DAD_ART_SUFFIX: String = "_scholar"
const DAD_SCALE: float = 1.10
## 轻摇幅度：竿子和皮影都画在手的图层里、离手腕很远，角度要小。
const SWAY_DEG: float = 1.2
## 上下浮动的高低两点（画布像素，向上为正）。皮影在 PSD 里画到画布顶边就截断了，
## 手转 SWAY_DEG 时皮影顶边离手腕最远的一角会下沉约 11px，所以最低点也要比原位高，
## 截断的边才不会露进画面。
const SWAY_HIGH: float = 28.0
const SWAY_LOW: float = 16.0
## 三帧：用哪张图、离画好的位置还差多远（画布像素，左手的；右手 x 取反）、暗角浓度。
const DAD_FRAMES: Array[Dictionary] = [
	{"pose": &"open", "back": Vector2(-260, 300), "vignette": 0.45},
	{"pose": &"open", "back": Vector2(0, 0), "vignette": 0.7},
	{"pose": &"grip", "back": Vector2(0, 0), "vignette": 0.9},
]

var _mom_hands: Array[Node2D] = []
var _mom_rest: Array[Transform2D] = []
var _dad_hands: Array[Node2D] = []
var _vignette: TextureRect = null
var _sway_tweens: Array[Tween] = []
var _flip_tween: Tween = null
var _dad_frame: int = -1
var _line: Label = null
var _line_tween: Tween = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP # 背面打开时挡住点到台前的东西
	_build()
	set_open(false)


# --- 查询 ----------------------------------------------------------------------

func is_open() -> bool:
	return visible and scale.x > 0.999


func is_swaying() -> bool:
	for tween: Tween in _sway_tweens:
		if tween != null and tween.is_valid() and tween.is_running():
			return true
	return false


func get_dad_frame() -> int:
	return _dad_frame


func get_mom_hands() -> Array[Node2D]:
	return _mom_hands


func get_dad_hands() -> Array[Node2D]:
	return _dad_hands


## 任一只爸爸的手（两只同进同出）。
func get_dad_hand() -> Node2D:
	return _dad_hands[0] if not _dad_hands.is_empty() else null


func get_vignette_alpha() -> float:
	return _vignette.modulate.a if _vignette != null else 0.0


# --- 开合 ----------------------------------------------------------------------

func set_open(open: bool) -> void:
	_kill_flip()
	pivot_offset = Vector2(size.x, 0.0)
	scale = Vector2.ONE if open else Vector2(0.0, 1.0)
	visible = open


## 从右边缘翻进来（像把纸翻到背面）。
func open_flip(duration: float) -> void:
	_kill_flip()
	pivot_offset = Vector2(size.x, 0.0)
	visible = true
	if duration <= 0.0:
		scale = Vector2.ONE
		return
	scale = Vector2(0.0, 1.0)
	_flip_tween = create_tween()
	_flip_tween.tween_property(self, "scale:x", 1.0, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await _flip_tween.finished


func close_flip(duration: float) -> void:
	_kill_flip()
	pivot_offset = Vector2(size.x, 0.0)
	if duration > 0.0:
		_flip_tween = create_tween()
		_flip_tween.tween_property(self, "scale:x", 0.0, duration) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		await _flip_tween.finished
	scale = Vector2(0.0, 1.0)
	visible = false


# --- 妈妈的手 --------------------------------------------------------------------

## 回到初始：妈妈双手原位、爸爸的手藏起来、没有暗角。
func reset() -> void:
	stop_sway()
	for i: int in _mom_hands.size():
		_mom_hands[i].transform = _mom_rest[i]
	for dad: Node2D in _dad_hands:
		dad.visible = false
	_vignette.modulate.a = 0.0
	_dad_frame = -1
	hide_line()


## 幕布上浮出一句话（停在那里，直到 `hide_line()` / `reset()`）。
func show_line(text: String, fade: float) -> void:
	if _line_tween != null and _line_tween.is_valid():
		_line_tween.kill()
	_line.text = text
	_line.visible = true
	if fade <= 0.0:
		_line.modulate.a = 1.0
		return
	_line.modulate.a = 0.0
	_line_tween = create_tween()
	_line_tween.tween_property(_line, "modulate:a", 1.0, fade)
	await _line_tween.finished


func hide_line() -> void:
	if _line_tween != null and _line_tween.is_valid():
		_line_tween.kill()
	if _line != null:
		_line.visible = false


func get_line_text() -> String:
	return _line.text if _line != null and _line.visible else ""


## 固定的轻摇：两只手错开相位，绕手腕小幅摆动、上下浮一点（竿子跟着动）。
func start_sway() -> void:
	stop_sway()
	for i: int in _mom_hands.size():
		var hand: Node2D = _mom_hands[i]
		var rest: Transform2D = _mom_rest[i]
		var dir: float = -1.0 if i == 0 else 1.0
		var period: float = 1.15 + 0.2 * float(i)
		var tween: Tween = create_tween().set_loops()
		tween.tween_property(hand, "rotation", rest.get_rotation() + deg_to_rad(SWAY_DEG * dir), period) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.parallel().tween_property(hand, "position:y", rest.origin.y - SWAY_HIGH, period) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(hand, "rotation", rest.get_rotation() - deg_to_rad(SWAY_DEG * dir), period) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.parallel().tween_property(hand, "position:y", rest.origin.y - SWAY_LOW, period) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_sway_tweens.append(tween)


## 停在当前姿势（不归位）——"妈妈的手就不动了"。
func stop_sway() -> void:
	for tween: Tween in _sway_tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_sway_tweens.clear()


# --- 爸爸的手：三帧定格 ------------------------------------------------------------

## 每帧硬切、停 `hold` 秒；第三帧落下的同时妈妈的手停住。
func play_dad_frames(hold: float) -> void:
	for i: int in DAD_FRAMES.size():
		_show_dad_frame(i)
		if i == DAD_FRAMES.size() - 1:
			stop_sway()
		if hold > 0.0:
			await get_tree().create_timer(hold).timeout
		else:
			await get_tree().process_frame


func _show_dad_frame(i: int) -> void:
	var frame: Dictionary = DAD_FRAMES[i]
	var pose: StringName = frame["pose"]
	var back: Vector2 = frame["back"]
	for k: int in _dad_hands.size():
		var dad: Node2D = _dad_hands[k]
		dad.visible = true
		dad.position = back if k == 0 else Vector2(-back.x, back.y)
		for sprite: Node in dad.get_children():
			(sprite as Sprite2D).visible = sprite.name == String(pose).capitalize()
	_vignette.modulate.a = float(frame["vignette"])
	_dad_frame = i
	dad_frame_shown.emit(i)


# --- 搭建 ----------------------------------------------------------------------

func _build() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	size = view
	position = Vector2.ZERO

	var dark: ColorRect = ColorRect.new()
	dark.color = Color(0.05, 0.035, 0.03)
	dark.size = view
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)

	# 整张画布等比缩放进视口、居中；下面的坐标全部是 PSD 画布像素。
	var k: float = minf(view.x / CANVAS.x, view.y / CANVAS.y)
	var art: Node2D = Node2D.new()
	art.name = "Art"
	art.scale = Vector2(k, k)
	art.position = (view - CANVAS * k) * 0.5
	add_child(art)
	art.add_child(_layer(&"backstage_bg"))

	var hands: Node2D = Node2D.new()
	hands.name = "Hands"
	art.add_child(hands)
	# 每只手：手（连竿子、皮影）挂在手腕支点上摇，袖子盖在上面不动。
	for i: int in 2:
		var side: String = "left" if i == 0 else "right"
		var wrist: Vector2 = MOM_WRISTS[i]
		var arm: Node2D = Node2D.new()
		arm.name = "MomLeft" if i == 0 else "MomRight"
		arm.position = wrist
		hands.add_child(arm)
		var hand: Sprite2D = _layer(StringName("mom_%s_hand" % side))
		hand.position -= wrist
		arm.add_child(hand)
		hands.add_child(_layer(StringName("mom_%s_sleeve" % side)))
		_mom_hands.append(arm)
		_mom_rest.append(arm.transform)

	# 爸爸的手：每只两张图（张开 / 握），节点原点即画好的位置，按帧平移。
	for i: int in 2:
		var side: String = "left" if i == 0 else "right"
		var dad: Node2D = Node2D.new()
		dad.name = "DadLeft" if i == 0 else "DadRight"
		hands.add_child(dad)
		for pose: String in ["open", "grip"]:
			var sprite: Sprite2D = _layer(StringName("dad_%s_%s" % [pose, side]), DAD_ART_SUFFIX)
			sprite.name = pose.capitalize()
			var tex_size: Vector2 = sprite.texture.get_size()
			sprite.scale = Vector2(DAD_SCALE, DAD_SCALE)
			sprite.position += Vector2(tex_size.x * 0.5, tex_size.y) * (1.0 - DAD_SCALE)
			dad.add_child(sprite)
		dad.visible = false
		_dad_hands.append(dad)

	# 四周暗角：爸爸的手每近一帧就更暗一点。
	_vignette = TextureRect.new()
	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0))
	grad.set_color(1, Color(0, 0, 0, 1))
	grad.add_point(0.55, Color(0, 0, 0, 0))
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.62)
	tex.fill_to = Vector2(1.05, 0.62)
	tex.width = 256
	tex.height = 256
	_vignette.texture = tex
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.size = view
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	_vignette.z_index = 5
	add_child(_vignette)

	# 幕布上的一句话（爸爸说的），平时隐藏；盖在手和暗角上面。
	var unit: float = view.y / 828.0 # 按项目视口 1472×828 设计
	_line = Label.new()
	_line.name = "Line"
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.add_theme_font_override(&"font", load(FONT_PATH) as Font)
	_line.add_theme_font_size_override(&"font_size", int(43.0 * unit))
	_line.add_theme_color_override(&"font_color", Color(0.96, 0.91, 0.82))
	_line.add_theme_color_override(&"font_shadow_color", Color(0.15, 0.08, 0.04, 0.7))
	_line.add_theme_constant_override(&"shadow_offset_x", 2)
	_line.add_theme_constant_override(&"shadow_offset_y", 3)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line.position = Vector2(0.0, view.y * 0.17)
	_line.size = Vector2(view.x, view.y * 0.14)
	_line.visible = false
	_line.z_index = 10
	add_child(_line)


## 一个图层：放在它在 PSD 画布上的原位；`suffix` 选同一图层的调色版本。
func _layer(key: StringName, suffix: String = "") -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.name = String(key)
	sprite.texture = load(ART_DIR + String(key) + suffix + ".png") as Texture2D
	sprite.centered = false
	sprite.position = LAYER_OFFSETS[key]
	return sprite


func _kill_flip() -> void:
	if _flip_tween != null and _flip_tween.is_valid():
		_flip_tween.kill()
	_flip_tween = null
