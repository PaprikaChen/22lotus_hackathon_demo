extends Control
## 灯谜界面：三盏灯各含一张字条，点进去三选一。素材来自 灯谜界面.psd
##（tools/split_lantern_riddle_psd.py），坐标是 PSD 画布的一半（1472×648），
## 正好铺满上下黑边之间的画面。
##
## 选项是三张吊着的纸签（lantern_riddle_tag.gd）。答错第一次：灯光一颤，签染血断线，字条慢慢洇成半红；
## 第二次：灯灭，镜头推近，灯笼发抖，血从嘴里淌满字条，黑一下、贴脸闪一下、再黑（灯笼本身不变色，用户 2026-12-23 定）。
## 错签掉了就不再出现，所以没有失败，也不会卡死。答对圈朱砂，得一块照片碎片，三块齐了合成一张。
## 只报 `riddle_solved` / `closed`；输入锁、存档、台词归第三庭院 Director。
## 画中画规矩：只用鼠标点，E / Esc 只用来退一层。

signal riddle_solved(index: int)
signal closed

enum Mode { OFF, OVERVIEW, DETAIL, BUSY, PIECE, PHOTO }

const Config := preload("res://scripts/globals/lantern_riddle_config.gd")
const Photo := preload("res://scripts/ui/lantern_photo.gd")
const Tag := preload("res://scripts/ui/lantern_riddle_tag.gd")
const ART := "res://assets/art/ui/lantern_riddle/"
const STRIP_BLOOD := preload("res://assets/shaders/riddle_strip_blood.gdshader")
## PSD 里三盏灯和三张字条的左上角（原稿像素）。
const LANTERN_AT: Array[Vector2] = [Vector2(545, 0), Vector2(1207, 0), Vector2(1869, 0)]
const STRIP_AT: Array[Vector2] = [Vector2(719, 141), Vector2(1381, 141), Vector2(2043, 141)]
const PSD_SCALE := 0.5
## 字条上写字的范围（相对字条左上角，界面像素）：避开嘴里那截和纸尾撕口。
const INK_RECT := Rect2(6, 42, 81, 385)
## 谜面整体缩放（字号、字距、列距一起），给字条四周留白。
const VERSE_SCALE := 0.74
const SOLVED_PIXELS := 31
## 贴脸图上两眼之间的位置（图内像素）。
const FACE_EYES := Vector2(283, 430)
## 照片平时缩在右下角；刚拿到碎片、三块拼齐时放大到这么宽。
const PIECE_SHOW_WIDTH := 323.0
const PHOTO_SHOW_WIDTH := 408.0
const INK := Color("2c1f24")
const INK_ON_BLOOD := Color("f0d9c6")
## 每盏灯自己的光，颜色取自灯面。
const GLOWS: Array[Color] = [Color("8d93b4"), Color("8a79c4"), Color("6b9fb0")]
## 三张签的左上角：高低错落。
const TAG_AT: Array[Vector2] = [Vector2(654, 112), Vector2(832, 172), Vector2(1010, 132)]
## 嘴在灯笼图里的位置（界面像素），镜头推近时对准它。
const MOUTH := Vector2(132, 72)
## 点进去之后：放大多少、灯笼中轴和字条顶端摆在哪里。
const DETAIL_ZOOM := 1.2
const DETAIL_AXIS_X := 430.0
const DETAIL_STRIP_TOP := 66.0
## 右边选项和碎片的中轴；提示字跟着它走，别压在字条上。
const DETAIL_SIDE_X := 898.0
const CENTER_X := 736.0
const HINT_OVERVIEW := "点一张字条"
const HINT_DETAIL := "选一张谜底"
const HINT_CONTINUE := "点击继续"

@export_group("节奏")
@export_range(0.1, 3.0, 0.05, "suffix:s") var zoom_seconds: float = 0.55
## 第一次答错：字条洇成半红用多久。
@export_range(0.1, 8.0, 0.1, "suffix:s") var half_blood_seconds: float = 2.4
## 第二次答错：灯灭之后，发抖 + 血淌满字条用多久。
@export_range(0.1, 8.0, 0.1, "suffix:s") var full_blood_seconds: float = 2.6
## 贴脸那一下露多久。
@export_range(0.0, 1.0, 0.01, "suffix:s") var face_flash_seconds: float = 0.42
## 抖到最厉害时的幅度（放大前的界面像素）。
@export_range(0.0, 40.0, 0.5, "suffix:px") var shake_pixels: float = 8.0
@export_group("")

@onready var _stage: Control = $Stage
@onready var _backdrop: ColorRect = $Backdrop
@onready var _tags: Control = $Tags
@onready var _back: Label = $Back
@onready var _photo: Photo = $Photo
@onready var _hint: Label = $Hint
@onready var _caption: Label = $Caption
@onready var _veil: ColorRect = $Black
@onready var _face: TextureRect = $Face
@onready var _rustle: AudioStreamPlayer = $Rustle
@onready var _face_sting: AudioStreamPlayer = $FaceSting

var _mode := Mode.OFF
var _current := -1
var _hovered := -1
var _solved: Array[bool] = [false, false, false]
## 每则答错过的选项下标。只在本次进关内记着。
var _wrong: Array[Array] = [[], [], []]
var _groups: Array[Control] = []
var _strips: Array[TextureRect] = []
var _inks: Array[Control] = []
var _strip_mats: Array[ShaderMaterial] = []
var _lights: Array[TextureRect] = []
## 每盏灯的亮度：1 = 常态，0 = 灭。
var _power: Array[float] = [1.0, 1.0, 1.0]
var _glow: Array[float] = [1.0, 1.0, 1.0]
var _shake: Array[float] = [0.0, 0.0, 0.0]
var _buttons: Array[Tag] = []
var _photo_rest: Rect2
var _photo_tilt := 0.0
var _clock := 0.0
var _back_held := true
var _halo := GradientTexture2D.new()


func _ready() -> void:
	_halo.width = 256
	_halo.height = 256
	_halo.fill = GradientTexture2D.FILL_RADIAL
	_halo.fill_from = Vector2(0.5, 0.5)
	_halo.fill_to = Vector2(1.0, 0.5)
	_halo.gradient = Gradient.new()
	_halo.gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	_halo.gradient.colors = PackedColorArray([Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.05), Color(1, 1, 1, 0)])
	for i in 3:
		_make_light(i)
	for i in 3:
		_make_lantern(i)
		var tag := Tag.new()
		_tags.add_child(tag)
		tag.setup(i + 1, TAG_AT[i])
		tag.picked.connect(choose.bind(i))
		_buttons.append(tag)
	_photo_rest = Rect2(_photo.position, _photo.size)
	_photo_tilt = _photo.rotation
	hide()


func _make_light(index: int) -> void:
	var light := TextureRect.new()
	light.texture = _halo
	light.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	light.size = Vector2(620, 760)
	light.position = LANTERN_AT[index] * PSD_SCALE + Vector2(132, 190) - light.size * 0.5
	light.mouse_filter = MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	light.material = add
	_stage.add_child(light)
	_lights.append(light)


func _make_lantern(index: int) -> void:
	var group := Control.new()
	group.name = "Lantern%d" % (index + 1)
	group.position = LANTERN_AT[index] * PSD_SCALE
	group.pivot_offset = Vector2(132, -120)  # 吊点在画面外，摆起来像挂着
	group.mouse_filter = MOUSE_FILTER_IGNORE
	_stage.add_child(group)
	_add_art(group, "lantern_%d" % (index + 1), Vector2.ZERO, null)
	var strip_mat := ShaderMaterial.new()
	strip_mat.shader = STRIP_BLOOD
	strip_mat.set_shader_parameter(&"half_tex", load(ART + "strip_half_%d.png" % (index + 1)))
	strip_mat.set_shader_parameter(&"full_tex", load(ART + "strip_full_%d.png" % (index + 1)))
	strip_mat.set_shader_parameter(&"seed", float(index))
	# 没写过的 uniform 读回来是 null，先写上初值。
	strip_mat.set_shader_parameter(&"half_blood", 0.0)
	strip_mat.set_shader_parameter(&"full_blood", 0.0)
	var strip := _add_art(group, "strip_clean_%d" % (index + 1),
			(STRIP_AT[index] - LANTERN_AT[index]) * PSD_SCALE, strip_mat)
	var ink := Control.new()
	ink.mouse_filter = MOUSE_FILTER_IGNORE
	ink.draw.connect(_draw_verse.bind(index, ink))
	strip.add_child(ink)
	_groups.append(group)
	_strips.append(strip)
	_inks.append(ink)
	_strip_mats.append(strip_mat)


func _add_art(parent: Control, art: String, at: Vector2, mat: Material) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = load(ART + art + ".png")
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.position = at
	rect.size = rect.texture.get_size() * PSD_SCALE
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	rect.material = mat
	parent.add_child(rect)
	return rect


## 血漫到哪里，哪里的字就从墨色翻成骨白，红纸上也认得出。`v` 是字在字条上的高度（0 顶 1 底）。
func _ink_at(index: int, v: float) -> Color:
	var half := float(_strip_mats[index].get_shader_parameter(&"half_blood"))
	var full := float(_strip_mats[index].get_shader_parameter(&"full_blood"))
	var soaked := maxf(smoothstep(0.0, 0.25, half * 1.15 - 1.0 + v - 0.1) * smoothstep(0.555, 0.565, v),
			smoothstep(0.0, 0.2, full * 1.75 - v - 0.42))
	return INK.lerp(INK_ON_BLOOD, soaked)


## 竖排：一句一列，从右往左。字号按最长一句和列数自动缩，换长谜面不用改版式。
func _draw_verse(index: int, ink: Control) -> void:
	var columns := String(Config.RIDDLES[index]["verse"]).split("\n", false)
	var longest := 1
	for column in columns:
		longest = maxi(longest, column.length())
	var pitch := minf(INK_RECT.size.y / longest, 44.0) * VERSE_SCALE
	var width := minf(INK_RECT.size.x / columns.size(), 40.0) * VERSE_SCALE
	var pixels := int(minf(pitch * 0.86, width * 0.86))
	var font := get_theme_default_font()
	var right := INK_RECT.get_center().x + width * columns.size() * 0.5
	var top := INK_RECT.position.y + (INK_RECT.size.y - pitch * longest) * 0.5
	for c in columns.size():
		for k in columns[c].length():
			var glyph := columns[c][k]
			var at := Vector2(right - width * (c + 0.5), top + pitch * k)
			var v := (at.y + pitch * 0.5) / _strips[index].size.y
			at.x -= font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x * 0.5
			# 竖排的标点靠右上，不能照横排落在左下。
			if glyph in "，。；、：":
				at += Vector2(0.5, -0.5) * pixels
			ink.draw_string(font, at + Vector2(0, pitch * 0.5 + pixels * 0.36), glyph,
					HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, _ink_at(index, v))
	if _solved[index]:
		# 解开的字条：纸尾同一支笔写一个“解”，不加框、不加底色。
		var foot := Vector2(_strips[index].size.x * 0.5, 440)
		ink.draw_string(font, foot + Vector2(-0.5, 0.36) * SOLVED_PIXELS, "解",
				HORIZONTAL_ALIGNMENT_LEFT, -1, SOLVED_PIXELS, _ink_at(index, foot.y / _strips[index].size.y))


# --- 开关 ---------------------------------------------------------------------

func open(solved: Array[bool]) -> void:
	_solved = solved.duplicate()
	for i in 3:
		_photo.show_piece(i, _solved[i])
		_shake[i] = 0.0
		_power[i] = 1.0
		_groups[i].modulate.a = 1.0
		_inks[i].queue_redraw()
		_buttons[i].hide()
	_current = -1
	_stage.modulate.a = 1.0
	_stage.scale = Vector2.ONE
	_photo.modulate.a = 1.0
	_stage.position = Vector2.ZERO
	_photo.position = _photo_rest.position
	_photo.size = _photo_rest.size
	_photo.rotation = _photo_tilt
	_caption.hide()
	_veil.hide()
	_face.hide()
	_set_gloom(0.0)
	_back_held = true
	_rustle.play()
	modulate.a = 0.0
	show()
	_mode = Mode.BUSY
	var fade := create_tween()
	fade.tween_property(self, "modulate:a", 1.0, 0.3)
	await fade.finished
	_enter_overview()


func is_open() -> bool:
	return _mode != Mode.OFF


func is_busy() -> bool:
	return _mode == Mode.BUSY


func all_solved() -> bool:
	return not false in _solved


func wrong_count(index: int) -> int:
	return _wrong[index].size()


func _enter_overview() -> void:
	_current = -1
	_mode = Mode.OVERVIEW
	_back.text = "E　离开"
	_back.show()
	_set_hint(HINT_OVERVIEW)


func _set_hint(text: String, center_x: float = CENTER_X) -> void:
	_hint.text = text
	_hint.position.x = center_x - _hint.size.x * 0.5
	_hint.visible = not text.is_empty()
	_back.visible = _hint.visible and _mode in [Mode.OVERVIEW, Mode.DETAIL]


func _show_caption(text: String, center_x: float) -> void:
	_caption.text = text
	_caption.position.x = center_x - _caption.size.x * 0.5
	_caption.show()


func _close() -> void:
	_mode = Mode.BUSY
	_set_hint("")
	var fade := create_tween()
	fade.tween_property(self, "modulate:a", 0.0, 0.25)
	await fade.finished
	hide()
	_mode = Mode.OFF
	closed.emit()


# --- 进出一则灯谜 -------------------------------------------------------------

func enter_riddle(index: int) -> void:
	if _mode != Mode.OVERVIEW or _solved[index]:
		return
	_mode = Mode.BUSY
	_current = index
	_set_hint("")
	_rustle.play()
	var axis := (STRIP_AT[index].x * PSD_SCALE) + _strips[index].size.x * 0.5
	var target := Vector2(DETAIL_AXIS_X - axis * DETAIL_ZOOM,
			DETAIL_STRIP_TOP - STRIP_AT[index].y * PSD_SCALE * DETAIL_ZOOM)
	await _move_stage(target, DETAIL_ZOOM)
	_hang_tags()
	_enter_detail()


func _enter_detail() -> void:
	_mode = Mode.DETAIL
	_back.text = "E　退回"
	_set_hint(HINT_DETAIL, DETAIL_SIDE_X)


## 还没错过的签依次垂下来。
func _hang_tags() -> void:
	var delay := 0.0
	for i in 3:
		if i not in _wrong[_current]:
			_buttons[i].drop_in(Config.RIDDLES[_current]["options"][i], delay)
			delay += 0.09


func _pull_tags() -> void:
	for tag in _buttons:
		tag.pull_up()


func leave_riddle() -> void:
	if _mode != Mode.DETAIL:
		return
	_mode = Mode.BUSY
	await _return_to_overview()


func _return_to_overview() -> void:
	_pull_tags()
	_set_hint("")
	await _move_stage(Vector2.ZERO, 1.0)
	_enter_overview()


func _move_stage(to: Vector2, zoom: float) -> void:
	var others := 0.0 if zoom > 1.0 else 1.0
	var move := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_property(_stage, "position", to, zoom_seconds)
	move.tween_property(_stage, "scale", Vector2.ONE * zoom, zoom_seconds)
	for i in 3:
		if i != _current:
			move.tween_property(_groups[i], "modulate:a", others, zoom_seconds)
			move.tween_property(_lights[i], "self_modulate:a", others, zoom_seconds)
	move.tween_property(_photo, "modulate:a", others, zoom_seconds)
	await move.finished


# --- 作答 ---------------------------------------------------------------------

func choose(option: int) -> void:
	if _mode != Mode.DETAIL or option in _wrong[_current]:
		return
	_mode = Mode.BUSY
	_set_hint("")
	if option == int(Config.RIDDLES[_current]["answer"]):
		for i in _buttons.size():
			if i != option:
				_buttons[i].dim()
		await _buttons[option].light_up()
		await _answer_right()
		return
	_wrong[_current].append(option)
	_buttons[option].fall()
	if _wrong[_current].size() == 1:
		await _stain_half(_current)
	else:
		await _stain_full(_current)
	_enter_detail()


## 第一次答错：安安静静地洇上来。
func _stain_half(index: int) -> void:
	_flicker(index, [0.35, 1.0, 0.5, 1.0])
	var stain := create_tween()
	stain.tween_method(_set_blood.bind(index, &"half_blood"), 0.0, 1.0, half_blood_seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await stain.finished


## 灯光按给定的亮度一格一格跳。
func _flicker(index: int, levels: Array) -> void:
	for level: float in levels:
		_power[index] = level
		await get_tree().create_timer(randf_range(0.05, 0.13)).timeout


func _set_gloom(value: float) -> void:
	(_backdrop.material as ShaderMaterial).set_shader_parameter(&"gloom", value)


## 第二次答错。恐怖靠光、靠近和节奏：灯先灭，剩下那张纸和嘴，血自己往下淌；最后贴脸一闪。
func _stain_full(index: int) -> void:
	await get_tree().create_timer(0.5).timeout  # 等错签落下去，静一拍
	_pull_tags()
	await _flicker(index, [0.3, 0.9, 0.2, 0.7, 0.1])
	var rest := _stage.position
	var focus := (LANTERN_AT[index] * PSD_SCALE + MOUTH)
	var near := 1.62
	var pour := create_tween().set_parallel()
	pour.tween_method(_set_gloom, 0.0, 1.0, 0.7)
	pour.tween_method(func(v: float) -> void: _power[index] = v, 0.1, 0.62, 0.7)
	pour.tween_method(_set_blood.bind(index, &"full_blood"), 0.0, 1.0, full_blood_seconds)
	pour.tween_method(func(v: float) -> void: _shake[index] = v, 0.05, 1.0, full_blood_seconds) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	pour.tween_property(_stage, "scale", Vector2.ONE * near, full_blood_seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	pour.tween_property(_stage, "position", Vector2(560, 120) - focus * near, full_blood_seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await pour.finished
	# 全黑一拍 → 贴脸 → 全黑 → 回到原位，像什么都没发生，只有字条是红的。
	_shake[index] = 0.0
	_veil.show()
	await get_tree().create_timer(0.42).timeout
	await _flash_face()
	_stage.scale = Vector2.ONE * DETAIL_ZOOM
	_stage.position = rest
	_power[index] = 0.0
	_set_gloom(0.6)
	await get_tree().create_timer(0.5).timeout
	_veil.hide()
	var recover := create_tween().set_parallel()
	recover.tween_method(func(v: float) -> void: _power[index] = v, 0.0, 0.8, 1.1)
	recover.tween_method(_set_gloom, 0.6, 0.0, 1.1)
	await recover.finished
	_hang_tags()


## 贴脸：黑底上一张流血泪的整脸猛地扑近，一直发颤，看清了就切黑。
func _flash_face() -> void:
	# 以两眼之间为准放大，扑到最近时眼睛和血泪占满画面。
	_face.pivot_offset = FACE_EYES
	var home := Vector2(CENTER_X, 236) - FACE_EYES
	_face_sting.play()
	_face.show()
	var passed := 0.0
	while passed < face_flash_seconds:
		var near := ease(clampf(passed / face_flash_seconds, 0.0, 1.0), 0.25)
		_face.scale = Vector2.ONE * lerpf(1.05, 1.75, near)
		_face.rotation = -0.05 + randf_range(-0.012, 0.012)
		_face.position = home + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake_pixels * near
		await get_tree().process_frame
		passed += get_process_delta_time()
	_face.hide()


func _set_blood(value: float, index: int, stage: StringName) -> void:
	_strip_mats[index].set_shader_parameter(stage, value)
	_inks[index].queue_redraw()


## 答对：碎片从灯笼嘴里落出来给玩家看，点一下收进右边的照片。
func _answer_right() -> void:
	var index := _current
	_solved[index] = true
	_pull_tags()
	riddle_solved.emit(index)
	_inks[index].queue_redraw()
	_rustle.play()
	var piece := TextureRect.new()
	piece.texture = _photo.pieces[index]
	piece.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	piece.mouse_filter = MOUSE_FILTER_IGNORE
	piece.size = _photo_rest.size
	piece.pivot_offset = piece.size * 0.5
	piece.position = Vector2(DETAIL_AXIS_X, DETAIL_STRIP_TOP + 20.0) - piece.size * 0.5
	piece.scale = Vector2.ONE * 0.2
	piece.modulate.a = 0.0
	piece.rotation = -0.5
	add_child(piece)
	var fall := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fall.tween_property(piece, "modulate:a", 1.0, 0.25)
	fall.tween_property(piece, "position", Vector2(DETAIL_SIDE_X, 280) - piece.size * 0.5, 0.9)
	fall.tween_property(piece, "scale", Vector2.ONE * PIECE_SHOW_WIDTH / piece.size.x, 0.9)
	fall.tween_property(piece, "rotation", 0.0, 0.9)
	await fall.finished
	_show_caption("得到一块画像碎片。", DETAIL_SIDE_X)
	_set_hint(HINT_CONTINUE, DETAIL_SIDE_X)
	_mode = Mode.PIECE
	while _mode == Mode.PIECE:
		await get_tree().process_frame
	_caption.hide()
	_set_hint("")
	var keep := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	keep.tween_property(piece, "position", _photo_rest.position, 0.5)
	keep.tween_property(piece, "scale", Vector2.ONE, 0.5)
	keep.tween_property(piece, "rotation", _photo_tilt, 0.5)
	keep.tween_property(_photo, "modulate:a", 1.0, 0.4)
	await keep.finished
	_photo.show_piece(index, true)
	piece.queue_free()
	await _return_to_overview()
	if all_solved():
		await _show_photo()


## 三块齐了：照片移到正中放大，点一下连界面一起收掉。
func _show_photo() -> void:
	_mode = Mode.BUSY
	_set_hint("")
	_rustle.play()
	var grown := _photo_rest.size * PHOTO_SHOW_WIDTH / _photo_rest.size.x
	var join := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	join.tween_property(_photo, "position", Vector2(CENTER_X, 282) - grown * 0.5, 0.8)
	join.tween_property(_photo, "size", grown, 0.8)
	join.tween_property(_photo, "rotation", 0.0, 0.8)
	join.tween_property(_stage, "modulate:a", 0.12, 0.8)
	await join.finished
	_show_caption("碎片拼成了一张画像。", CENTER_X)
	_set_hint(HINT_CONTINUE)
	_mode = Mode.PHOTO
	while _mode == Mode.PHOTO:
		await get_tree().process_frame
	await _close()


# --- 输入 ---------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _mode == Mode.OFF:
		return
	if event is InputEventMouseMotion and _mode == Mode.OVERVIEW:
		_hovered = _lantern_at((event as InputEventMouse).position)
	var click: bool = event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT
	if not click or _mode == Mode.DETAIL:
		return  # 纸签自己收 GUI 点击
	get_viewport().set_input_as_handled()
	match _mode:
		Mode.OVERVIEW:
			var index := _lantern_at((event as InputEventMouse).position)
			if index >= 0:
				enter_riddle(index)
		Mode.PIECE, Mode.PHOTO:
			continue_reveal()


## 看完碎片 / 照片，往下走。
func continue_reveal() -> void:
	if _mode == Mode.PIECE or _mode == Mode.PHOTO:
		_mode = Mode.BUSY


func _lantern_at(viewport_position: Vector2) -> int:
	var local := get_global_transform_with_canvas().affine_inverse() * viewport_position
	for i in 3:
		var strip := Rect2(STRIP_AT[i] * PSD_SCALE, _strips[i].size)
		var face := Rect2(LANTERN_AT[i] * PSD_SCALE, Vector2(265, 170))
		if not _solved[i] and (strip.has_point(local) or face.has_point(local)):
			return i
	return -1


func _process(delta: float) -> void:
	# E / Esc 按上升沿算：打开界面时还按着的那一下不算。
	var back := Input.is_action_pressed(&"interact") or Input.is_action_pressed(&"ui_cancel")
	var pressed := back and not _back_held
	_back_held = back
	if _mode == Mode.OFF:
		return
	_clock += delta
	for i in 3:
		_groups[i].position = LANTERN_AT[i] * PSD_SCALE + _tremble(i)
		_groups[i].rotation = sin(_clock * 0.7 + i * 1.7) * 0.007 + randf_range(-1.0, 1.0) * 0.012 * _shake[i]
		var target := 1.0
		if _solved[i]:
			target = 0.6
		elif _mode == Mode.OVERVIEW:
			target = 1.22 if i == _hovered else 0.92
		_glow[i] = lerpf(_glow[i], target, minf(delta * 8.0, 1.0))
		var level := _glow[i] * _power[i]
		_groups[i].modulate = Color(level, level, level, _groups[i].modulate.a)
		var breath := 0.9 + 0.1 * sin(_clock * 1.3 + i * 2.1)
		_lights[i].modulate = GLOWS[i] * (0.62 * level * breath)
	if not pressed:
		return
	match _mode:
		Mode.OVERVIEW:
			_close()
		Mode.DETAIL:
			leave_riddle()
		Mode.PIECE, Mode.PHOTO:
			continue_reveal()


func _tremble(index: int) -> Vector2:
	return Vector2(randf_range(-1.0, 1.0), randf_range(-0.6, 0.6)) * shake_pixels * _shake[index]
