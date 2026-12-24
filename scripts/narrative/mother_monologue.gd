extends Node
## 主屋坠墙真相前面的独白：全黑，白字居中，娘的第一人称，空格一句句推进；中间有一段墙外的街市声。
## 说到箱子来历的那句，上面配一张拼好的箱子（c03 拼箱子那套模型拍的，tools/render_travel_box.gd）。
## 从攀上墙头那句到“不过一墙之隔”，黑底换成夕阳里她坐在墙头的那张画（就是定格动画的第 1 帧），字用墨色写在画的下半。
## 只管画面和声音，不读写 Flag、不锁玩家；什么时候开始、之后接什么由 StoryDirector 决定。
##
## 用法：
##     await monologue.play()     # 从当前画面沉进全黑，放完停在全黑
##     ...（下一段演出从黑里亮起来）
##     monologue.close()          # 收掉黑底
##
## 不挂全局类名：新 class_name 对 headless 运行不可见（见 AGENTS.md）。

signal line_started(index: int)

const OVERLAY := preload("res://scenes/ui/narration_overlay.tscn")
## 只借它的素材路径和位置表，画才和后面的定格动画对得上。
const WALL_MEMORY := preload("res://scripts/narrative/mother_wall_memory_cutscene.gd")
const BOX_ART := "res://assets/art/cg/mother_monologue/travel_box.png"

## 街声的几个时机，写在台词后面那一栏。
const NONE := &""
const STREET_FAR := &"street_far" ## 这句关掉之后：只剩闷着的街声，停一会儿
const STREET_OPEN := &"street_open" ## 这句出来的同时：街声变清楚（看见了）
const STREET_LEAVE := &"street_leave" ## 这句出来的同时：街声慢慢散掉
const SILENCE := &"silence" ## 这句出来之前：确保街声已经全静，再停一拍

## 写在第三栏：这句配哪张画。没写就是全黑。
const ON_WALL := &"wall" ## 她坐在墙头的那张，铺满画面，字用墨色写在墙下面
const BOX := &"box" ## 拼好的箱子，浮在黑里，白字在它下面

## 口吻是浅近的白话（自称“我”，拜神时自称“信女”），按 2026-12-24 的《游戏文本整理》。
## 每行 = 一屏：[文字, 街声时机, 配哪张画]。文字里的单个换行就是屏上的换行；
## 文字留空 = 这一屏没有字，只停 `wordless_seconds` 听声音。
const LINES: Array[Array] = [
	["如今周身已无一处不痛，今日不知怎的，又回想起了从前。", NONE],
	["仆役开库在庭中晒旧物，\n其中有个箱子，是我从前往来江州时所带。", NONE, BOX],
	["今日疼痛稍轻，我偷偷将箱子拖至墙下。", NONE],
	["踏箱费力攀上墙头。", NONE, ON_WALL],
	["从前百般相求出府皆不行。\n谁曾想竟如此容易。", NONE, ON_WALL],
	["我如今已油尽灯枯。", NONE, ON_WALL],
	["生命最后一刻，还能见得这人间烟火，真好。", STREET_FAR, ON_WALL],
	["", STREET_OPEN, ON_WALL],
	["这般热闹，\n与我不过一墙之隔。", STREET_LEAVE, ON_WALL],
	["也罢，也罢。", NONE],
	["神明在上。\n信女云岫，此生已矣。", SILENCE],
	["但求神明，佑我女丽娘。\n莫叫她这一生，如我这般。", NONE],
	["若许我再贪一念，", NONE],
	["愿于梦中，再见她几回。", NONE],
	["我家丽娘……长成之后……该是……何等模样啊……", NONE],
]

## 画面层：低于坠墙真相（58），那段演出直接从这块黑里亮起来。
@export var canvas_layer: int = 57
@export var font_size: int = 26
@export var line_spacing: int = 16

@export_group("Rhythm")
@export_range(0.0, 5.0, 0.05, "suffix:s") var to_black_seconds: float = 1.4
@export_range(0.0, 3.0, 0.05, "suffix:s") var line_fade_seconds: float = 0.5
## 沉黑之后、第一句之前。
@export_range(0.0, 5.0, 0.05, "suffix:s") var before_first_seconds: float = 0.8
## 「这人间烟火」那句关掉之后，只有闷着的街声的那几秒。
@export_range(0.0, 10.0, 0.1, "suffix:s") var listen_seconds: float = 3.0
## 没有字的那一屏（街声变清楚，叫卖、货郎鼓都在里面）停多久。
@export_range(0.0, 20.0, 0.1, "suffix:s") var wordless_seconds: float = 6.0
## 许愿之前街声全静的那一拍（音乐不归这里管，由 Director 放）。
@export_range(0.0, 5.0, 0.05, "suffix:s") var silence_seconds: float = 1.2
## 最后一句淡掉之后，接定格动画之前。
@export_range(0.0, 5.0, 0.05, "suffix:s") var after_last_seconds: float = 1.2

@export_group("Picture")
@export_range(0.0, 10.0, 0.1, "suffix:s") var picture_in_seconds: float = 2.0
## 画亮起来以后、出字之前，先让人看一会儿画。
@export_range(0.0, 10.0, 0.1, "suffix:s") var picture_alone_seconds: float = 1.2
## 「不过一墙之隔」之后，画慢慢暗下去，「也罢，也罢」和许愿都在全黑里。
@export_range(0.0, 10.0, 0.1, "suffix:s") var picture_out_seconds: float = 2.6
@export var picture_size: Vector2 = Vector2(1472.0, 648.0)
@export var picture_text_color: Color = Color(0.17, 0.07, 0.05, 1.0)
## 画上的字在这一段高度里居中（画自己的坐标，上 → 下）：墙下面那片空的。
@export var picture_text_span: Vector2 = Vector2(486.0, 640.0)

@export_group("Box Picture")
@export_range(0.0, 10.0, 0.1, "suffix:s") var box_in_seconds: float = 1.2
@export_range(0.0, 10.0, 0.1, "suffix:s") var box_alone_seconds: float = 0.4
@export_range(0.0, 10.0, 0.1, "suffix:s") var box_out_seconds: float = 0.9
@export var box_rect: Rect2 = Rect2(326.0, 24.0, 820.0, 520.0)
@export var box_text_span: Vector2 = Vector2(540.0, 632.0)

@export_group("Street")
## 闷着的（隔着墙）和清楚的两版，同一段录音、同样长，一起放、交叉淡化。留空就没有街声。
@export var street_far: AudioStream = null
@export var street_open: AudioStream = null
@export var street_volume_db: float = 0.0
@export_range(0.0, 10.0, 0.1, "suffix:s") var street_in_seconds: float = 2.6
@export_range(0.0, 10.0, 0.1, "suffix:s") var street_open_seconds: float = 1.8
@export_range(0.0, 20.0, 0.1, "suffix:s") var street_leave_seconds: float = 8.0

var _overlay: NarrationOverlay = null
var _far: AudioStreamPlayer = null
var _open: AudioStreamPlayer = null
var _tweens := {}
var _picture: Control = null
## 盖在画上的黑幕：画的进出都靠它，不去淡画本身（人物那层自带纸底，半透明时会叠出毛边）。
var _picture_cover: ColorRect = null
## 现在亮着哪张画，空 = 全黑。
var _picture_id: StringName = NONE
## 后台正在读、还没取走的图。
var _loading: Array[String] = []
var _playing: bool = false


func is_playing() -> bool:
	return _playing


func get_overlay() -> NarrationOverlay:
	return _overlay


## 现在配着哪张画：`ON_WALL` / `BOX`，空 = 全黑（测试用）。
func get_picture_id() -> StringName:
	return _picture_id


## 街声现在多响（0..1，两版取大的那个；测试用）。
func get_street_level() -> float:
	var level := 0.0
	for player: AudioStreamPlayer in [_far, _open]:
		if player != null and player.playing:
			level = maxf(level, db_to_linear(player.volume_db - street_volume_db))
	return level


func play() -> void:
	if _playing:
		return
	_playing = true
	_build()
	await _overlay.begin_session()
	await _hold(before_first_seconds)
	for i in LINES.size():
		var cue: StringName = LINES[i][1]
		await _show_picture(LINES[i][2] if LINES[i].size() > 2 else NONE)
		match cue:
			STREET_OPEN:
				_fade(_far, 0.0, street_open_seconds)
				_fade(_open, 1.0, street_open_seconds)
			STREET_LEAVE:
				_fade(_far, 0.0, street_leave_seconds)
				_fade(_open, 0.0, street_leave_seconds)
			SILENCE:
				await _silence_street()
		line_started.emit(i)
		if (LINES[i][0] as String).is_empty():
			await _hold(wordless_seconds)
		else:
			await _overlay.show_line(LINES[i][0])
		if cue == STREET_FAR and _start_street():
			await _hold(listen_seconds)
	await _hold(after_last_seconds)
	_playing = false


## 收掉黑底。调用前画面应当已经被别的东西盖住。
func close() -> void:
	_take_loaded(_loading.duplicate())
	if _overlay == null:
		return
	_overlay.queue_free()
	_overlay = null
	_picture = null
	_picture_cover = null
	_picture_id = NONE
	for player: AudioStreamPlayer in [_far, _open]:
		if player != null:
			player.queue_free()
	_far = null
	_open = null
	_tweens.clear()


func _build() -> void:
	close()
	_overlay = OVERLAY.instantiate() as NarrationOverlay
	_overlay.backdrop_color = Color.BLACK
	_overlay.text_color = Color(0.92, 0.9, 0.87, 1.0)
	_overlay.font_size = font_size
	_overlay.line_spacing = line_spacing
	_overlay.fade_in_duration = to_black_seconds
	_overlay.line_fade_duration = line_fade_seconds
	_overlay.min_hold_time = maxf(line_fade_seconds, 0.25)
	add_child(_overlay)
	_overlay.layer = canvas_layer
	for id: StringName in [BOX, ON_WALL]:
		for path: String in _get_picture_parts(id):
			if ResourceLoader.load_threaded_request(path, "Texture2D") == OK:
				_loading.append(path)
	_far = _make_player(street_far)
	_open = _make_player(street_open)


## 一张画由哪几张图叠成：路径 → 在画面里的位置。夕阳那张和定格动画第 1 帧一样。
func _get_picture_parts(id: StringName) -> Dictionary:
	if id == BOX:
		return {BOX_ART: box_rect}
	return {
		WALL_MEMORY.ART_DIR + "backdrop.png": Rect2(Vector2.ZERO, picture_size),
		WALL_MEMORY.ART_DIR + "figure_01.png": WALL_MEMORY.RECTS["figure_01"],
	}


## 取走后台读好的图；没用上也要取，不然会一直挂在加载器里。
func _take_loaded(paths: Array) -> Dictionary:
	var textures := {}
	for path: String in paths:
		if _loading.has(path):
			_loading.erase(path)
			textures[path] = ResourceLoader.load_threaded_get(path) as Texture2D
	return textures


## 轮到它才建，收掉就释放。
func _build_picture(id: StringName) -> void:
	var parts := _get_picture_parts(id)
	var textures := _take_loaded(parts.keys())
	_picture = Control.new()
	_picture.name = "Picture"
	_picture.size = picture_size
	_picture.position = (get_viewport().get_visible_rect().size - picture_size) * 0.5
	_picture.clip_contents = true
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for path: String in parts:
		var texture: Texture2D = textures.get(path)
		if texture == null:
			push_error("MotherMonologue: 读不到 %s" % path)
			continue
		var rect: Rect2 = parts[path]
		var sprite := Sprite2D.new()  # Control 会把坐标取整，线稿会错开半个像素
		sprite.centered = false
		sprite.texture = texture
		sprite.position = rect.position
		sprite.scale = rect.size / texture.get_size()
		_picture.add_child(sprite)
	_picture_cover = ColorRect.new()
	_picture_cover.color = Color.BLACK
	_picture_cover.size = picture_size
	_picture_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.add_child(_picture_cover)
	_overlay.add_picture(_picture)


## 换成这张画（`NONE` = 回到全黑）。先把现在的暗下去，再亮下一张。
func _show_picture(id: StringName) -> void:
	if id == _picture_id:
		return
	if _picture != null:
		await _fade_cover(1.0, box_out_seconds if _picture_id == BOX else picture_out_seconds)
		_picture.queue_free()
		_picture = null
		_picture_cover = null
	_picture_id = id
	if id == NONE:
		_overlay.set_text_style(_overlay.text_color)
		return
	_build_picture(id)
	var span := box_text_span if id == BOX else picture_text_span
	var below := get_viewport().get_visible_rect().size.y - _picture.position.y
	_overlay.set_text_style(_overlay.text_color if id == BOX else picture_text_color,
		roundi(_picture.position.y + span.x), roundi(below - span.y))
	await _fade_cover(0.0, box_in_seconds if id == BOX else picture_in_seconds)
	await _hold(box_alone_seconds if id == BOX else picture_alone_seconds)


func _fade_cover(alpha: float, seconds: float) -> void:
	var tween := _picture_cover.create_tween()
	tween.tween_property(_picture_cover, ^"color:a", alpha, maxf(seconds, 0.01)).set_trans(Tween.TRANS_SINE)
	await tween.finished


func _make_player(stream: AudioStream) -> AudioStreamPlayer:
	if stream == null:
		return null
	var looped := stream.duplicate() as AudioStream
	if looped is AudioStreamOggVorbis:
		(looped as AudioStreamOggVorbis).loop = true
	var player := AudioStreamPlayer.new()
	player.stream = looped
	player.volume_db = linear_to_db(0.0)
	add_child(player)
	return player


## 两版从同一刻一起放，之后只动音量，交叉淡化时才对得上。没有街声时返回 false。
func _start_street() -> bool:
	for player: AudioStreamPlayer in [_far, _open]:
		if player != null:
			player.play()
	_fade(_far, 1.0, street_in_seconds)
	return _far != null or _open != null


func _silence_street() -> void:
	if get_street_level() > 0.0:
		_fade(_far, 0.0, silence_seconds)
		_fade(_open, 0.0, silence_seconds)
		await _hold(silence_seconds)
	for player: AudioStreamPlayer in [_far, _open]:
		if player != null:
			player.stop()
	await _hold(silence_seconds)


func _fade(player: AudioStreamPlayer, amount: float, seconds: float) -> void:
	if player == null:
		return
	var old: Tween = _tweens.get(player)
	if old != null and old.is_valid():
		old.kill()
	var set_level := func(level: float) -> void: player.volume_db = linear_to_db(level) + street_volume_db
	var from := db_to_linear(player.volume_db - street_volume_db)
	var tween := player.create_tween()
	tween.tween_method(set_level, from, amount, maxf(seconds, 0.01))
	_tweens[player] = tween


func _hold(seconds: float) -> void:
	if seconds > 0.0:
		await get_tree().create_timer(seconds, false).timeout
