extends "res://scripts/narrative/mother_wall_memory_cutscene.gd"
## 坠墙真相 + 灵堂（主屋，点开梦奁里的木头之后）。用户 2026-12-23 的「妈妈跳墙真回忆.psd」，25 帧。
##
## 1. 重放假回忆开头那几个镜头（`replay_false_opening`），推到她嘴角那一扬。
## 2. 画面故障、褪成灰白：那不是笑，是嘴角的血（第 1–8 帧）。镜头一直往嘴角推，免得看漏。
## 3. 夕阳里的背影同样故障、褪色：没有风，她垂着头，一点点歪倒，从墙头滑下去（第 9–23 帧）。
##    墙空了，墙外一声闷响。
## 4. 黑一会儿（第 24 帧）→ 灵堂（第 25 帧）。每响一声木鱼灭一点烛光，最后只剩一炉香的火星和烟，
##    沉成黑。**演完停在全黑**，由 Director 接回主屋——同一只香炉随后出现在屋里。
##
## 声音全用现成录音，不合成：第一次故障 = 音乐像卡住的唱片一样原地重复，褪色时整个断掉，**之后再也没有音乐**
## （回到夕阳、第二次故障都是静的；2026-12-23 用户定）。音乐可以从前面的演出一路接过来，见 `use_music()`；
## 木鱼是拼箱子时拿起木板的那一声；闷响由匾额砸地的 CC0 录音压掉高频做成（像隔着墙听见）。
##
## 灵堂里现在没有台词（2026-12-23 用户先拿掉），亮稳后静静停 `mourning_hold` 秒就往下演。
## 要加回来：由 Director 放，灵堂亮稳后发 `mourning_shown` 停住，说完调 `release()` 再往下演
## （`wait_for_release` 为假时不等）。
##
## 占位 / 待定：灵堂那只香炉是另外叠上去的（原画里没有；和主屋同一张黑白香炉图），`mourning_censer` 可关；每帧停多久、
## 推多近全是导出参数，节奏终稿归用户。
## 不挂全局类名：新 class_name 对 headless 运行不可见（见 AGENTS.md）。

signal mourning_shown ## 灵堂亮稳了（Director 在这之后放台词）
signal body_fell ## 墙外那声闷响
signal _release_requested

## 先放一遍假回忆的前六帧，让玩家认出是同一段记忆。关掉就从她嘴角那一扬开始。
@export var replay_false_opening: bool = true
## 为真：灵堂亮稳后停住，等 Director 调 `release()`。
@export var wait_for_release: bool = false

@export_group("Rhythm")
## 重放的六帧各停多久（比 c03 那次快一点）。
@export var opening_seconds: PackedFloat32Array = PackedFloat32Array([1.0, 0.4, 0.4, 0.35, 0.6, 0.7])
## 嘴角那一扬停多久，然后画面开始坏。
@export var smile_seconds: float = 1.6
## 每张故障帧停多久。
@export var glitch_seconds: float = 0.07
## 第一次故障中途，画面挣回原样停一下。
@export var glitch_recover_seconds: float = 0.45
## 褪色后看清嘴角的血。
@export var bleeding_seconds: float = 3.0
## 回到夕阳里的背影，再坏一次之前。
@export var sunset_seconds: float = 1.1
## 灰白的七帧（第 16–22 帧）：坐着、垂头、歪倒、滑下去。先慢后快。
@export var slump_seconds: PackedFloat32Array = PackedFloat32Array([1.8, 1.0, 0.8, 0.55, 0.26, 0.18, 0.14])
## 墙空了多久才听见闷响；响完再停多久。
@export var thud_delay: float = 0.9
@export var after_thud_seconds: float = 1.8
@export var black_seconds: float = 1.6

@export_group("Push In")
## 她嘴角的位置（游戏区坐标）。
@export var mouth_point: Vector2 = Vector2(744.0, 238.0)
@export_range(1.0, 2.0, 0.01) var smile_zoom: float = 1.22
@export_range(1.0, 2.5, 0.01) var bleeding_zoom: float = 1.75

@export_group("Mourning")
@export var mourning_fade_in: float = 1.8
## 亮稳之后先静多久，再让 Director 放台词。
@export var mourning_hold: float = 1.6
## 整段灵堂慢慢往牌位推。
@export_range(1.0, 1.5, 0.01) var mourning_zoom: float = 1.08
@export var tablet_point: Vector2 = Vector2(736.0, 400.0)
## 木鱼隔多久一声；每声灭一点烛光（位置见 `flame_points`）。
@export var knock_interval: float = 1.05
@export var flame_points: PackedVector2Array = PackedVector2Array([
	Vector2(625, 379), Vector2(851, 379), Vector2(650, 379),
	Vector2(824, 379), Vector2(673, 379), Vector2(797, 379),
])
@export var mourning_censer: bool = true
## 和主屋里那只是同一只（「妈妈房内」PSD 的黑白香炉），不调色、点燃不换图。
@export var censer_texture: Texture2D = preload("res://assets/art/sprites/interactables/interior_01/room/censer.png")
## 中间那根香的香头（贴图像素）和画在上面的红火星半径。
@export var censer_tip: Vector2 = Vector2(107.0, 3.5)
@export_range(0.0, 20.0, 0.5) var censer_tip_dot_radius: float = 8.0
## 飘落的白纸钱，几片；0 = 不要。
@export var paper_coin_count: int = 22
## 香炉左上角（游戏区坐标）和缩放。
@export var censer_position: Vector2 = Vector2(708.0, 448.4)
@export var censer_scale: float = 0.258
## 烟画得很实，照原样会挡住牌位。
@export_range(0.0, 1.0, 0.01) var censer_smoke_alpha: float = 0.22
## 烟在画面上的大小，和香炉各调各的。
@export var censer_smoke_scale: float = 0.38
## 只剩香火之后停多久、再用多久沉成黑。
@export var ember_seconds: float = 2.6
@export var to_black_seconds: float = 1.4

@export_group("Sound")
## 没人调 `use_music()` 时自己放的那条（单独试这段用）；主屋里放的是关卡的 TruthBgm。
@export var music: AudioStream = preload("res://assets/audio/music/02memory.mp3")
@export var music_volume_db: float = -13.0
@export var thud_sound: AudioStream = preload("res://assets/audio/sfx/impacts/wall_fall_thud.wav")
@export var thud_volume_db: float = 0.0
@export var knock_sound: AudioStream = preload("res://assets/audio/sfx/box_pick_mokugyo_cut.ogg")
@export var knock_volume_db: float = -8.0
## 灵堂出现的那一刻，一声很响的钟。
@export var bell_sound: AudioStream = preload("res://assets/audio/sfx/bell/temple_bell_toll.ogg")
@export var bell_volume_db: float = 0.0

const TRUTH_DIR := "res://assets/art/cg/wall_truth/"
const PAPER_COINS := preload("res://scripts/components/paper_coins.gd")
const CENSER_ART := preload("res://scripts/components/incense_burner_art.gd")
## 烟雾横条里烟根的位置（贴图像素），对准香头。
const SMOKE_ROOT := Vector2(113.0, 364.0)
const GAME_RECT := Rect2(0.0, 0.0, 1472.0, 648.0)
## 灰白墙上那七帧的位置（拆图脚本打印的）。其余几张都是整幅。
const TRUTH_RECTS := {
	"slump_16": Rect2(557.48, 72.00, 249.03, 322.80),
	"slump_17": Rect2(592.88, 99.60, 214.23, 288.00),
	"slump_18": Rect2(559.28, 115.80, 313.84, 294.60),
	"slump_19": Rect2(538.27, 148.20, 287.44, 287.40),
	"slump_20": Rect2(445.86, 191.40, 387.65, 164.40),
	"slump_21": Rect2(441.06, 248.40, 389.45, 156.60),
	"slump_22": Rect2(432.66, 238.20, 396.05, 113.40),
}
const FULL_FRAMES: Array[String] = ["bleeding", "wall_empty", "mourning"]

## 放映单：[PSD 帧号（0 = 假回忆的重放）, 图层, 停多久]。`_perform()` 时按导出参数排好。
var _steps: Array[Array] = []
## 镜头：缩放和平移都落在它身上，外面的 `_picture` 只管裁切。
var _stage: Node2D = null
var _dim: ColorRect = null
var _coins: Node2D = null
var _flames: Array[Sprite2D] = []
var _music: AudioStreamPlayer = null
var _borrowed_music: AudioStreamPlayer = null
var _sfx: AudioStreamPlayer = null
## 钟的余音很长，要和木鱼声叠着响，单独一个。
var _bell: AudioStreamPlayer = null
var _view_center := GAME_RECT.size * 0.5
var _view_zoom: float = 1.0
var _view_tween: Tween = null
var _released: bool = false
var _flicker_time: float = 0.0


func _ready() -> void:
	canvas_layer = 58  # 比对话框（60）低一层：灵堂里的台词要压在画面上
	_preload_ahead = 4  # 故障帧一闪而过，后面那张整幅灰白图得早点开始读


## 用外面已经在放的音乐（`play()` 之前调）：不从头放，第一次故障时卡住、褪色时停。节点归调用方。
func use_music(player: AudioStreamPlayer) -> void:
	_borrowed_music = player


func release() -> void:
	_released = true
	_release_requested.emit()


## 第 index 步（0 起）放的是 PSD 的第几帧；0 = 假回忆的重放。
func get_psd_frame(index: int) -> int:
	return int(_steps[index][0]) if index >= 0 and index < _steps.size() else -1


func get_step_count() -> int:
	return _steps.size()


func get_lit_flame_count() -> int:
	return _flames.filter(func(f: Sprite2D) -> bool: return bool(f.get_meta(&"lit"))).size()


func is_music_playing() -> bool:
	return _music != null and _music.playing


# --- 放映单 --------------------------------------------------------------------

func _build_steps() -> void:
	_steps.clear()
	if replay_false_opening:
		for i in opening_seconds.size():
			_steps.append([0, FRAMES[i], opening_seconds[i]])
	var smile: Array = FRAMES[6]  # 真回忆第 1 帧 = 假回忆第 7 帧
	_steps.append([1, smile, smile_seconds])
	_add_glitch([2, 3, 4])
	_steps.append([1, smile, glitch_recover_seconds])
	_add_glitch([5, 6, 7])
	_steps.append([8, ["bleeding"], bleeding_seconds])
	_steps.append([9, FRAMES[0], sunset_seconds])  # 真回忆第 9 帧 = 假回忆第 1 帧
	_add_glitch([10, 11, 12, 13, 14, 15])
	for i in 7:
		_steps.append([16 + i, ["wall_empty", "slump_%d" % (16 + i)], slump_seconds[i]])
	_steps.append([23, ["wall_empty"], 0.0])
	_steps.append([25, ["mourning"], 0.0])


func _add_glitch(numbers: Array) -> void:
	for n: int in numbers:
		# 第 6 帧和第 3 帧是同一张。
		_steps.append([n, ["glitch_%02d" % (3 if n == 6 else n)], glitch_seconds])


func _get_frame_count() -> int:
	return _steps.size()


func _get_layers(index: int) -> Array:
	return _steps[index][1]


func _get_rect(id: String) -> Rect2:
	if RECTS.has(id):
		return RECTS[id]
	return TRUTH_RECTS.get(id, GAME_RECT)


func _path(id: String) -> String:
	if id == BACKDROP or RECTS.has(id):
		return super._path(id)
	return TRUTH_DIR + id + ".png"


# --- 演出 ----------------------------------------------------------------------

func _perform() -> void:
	_build_steps()
	_build()
	_released = false
	_request([BACKDROP])
	_request(_get_layers(0))
	if not await _wait_loaded([BACKDROP]) or not await _show_frame(0):
		return
	var root := _layer.get_node(^"Root") as Control
	_play_music()
	# 揭开一块黑幕，不去淡整组画：人物那层自带纸底，半透明时会在墙下面叠出一块毛边。
	var cover := ColorRect.new()
	cover.color = Color.BLACK
	cover.size = root.size
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cover)
	root.modulate.a = 1.0
	var tween := cover.create_tween()
	tween.tween_property(cover, ^"color:a", 0.0, fade_in_seconds / playback_speed)
	await tween.finished
	cover.queue_free()
	for i in _steps.size():
		if not is_playing() or (i > 0 and not await _show_frame(i)):
			return
		var number := get_psd_frame(i)
		var seconds: float = _steps[i][2]
		_on_step(i, number, seconds)
		if number == 23:
			await _fall_behind_wall()
		elif number == 25:
			await _mourn()
		else:
			await _hold(seconds)
	if not is_playing():
		return
	_teardown()
	finish()


## 每换一帧：镜头推到哪、音乐怎么坏。
func _on_step(index: int, number: int, seconds: float) -> void:
	match number:
		1:
			if get_psd_frame(index - 1) != 4:
				_push_to(mouth_point, smile_zoom, seconds)
		2, 5:
			_break_music()
		3, 4, 6, 7:
			_stutter_music()
		8:
			_music.stop()  # 过了第一次故障，音乐就没了，后面一直静着
			_push_to(mouth_point, bleeding_zoom, seconds * 0.7)
		9:
			_set_view(GAME_RECT.size * 0.5, 1.0)


## 墙空了 → 停一下 → 墙外一声闷响，画面轻轻一震 → 再停 → 切黑（第 24 帧）。
func _fall_behind_wall() -> void:
	if not await _hold(thud_delay):
		return
	_play_sfx(thud_sound, thud_volume_db)
	body_fell.emit()
	var shake := create_tween()
	for offset: float in [3.0, -2.0, 1.2, -0.6, 0.0]:
		shake.tween_property(_picture, ^"position:y", _rest_y() + offset, 0.05 / playback_speed)
	if not await _hold(after_thud_seconds):
		return
	_stage.visible = false
	await _hold(black_seconds)


func _mourn() -> void:
	if not is_playing():
		return
	_build_mourning()
	_stage.modulate.a = 0.0
	_stage.visible = true
	if bell_sound != null:
		_bell.play()
	var quiet := mourning_fade_in + mourning_hold
	_push_to(tablet_point, mourning_zoom, quiet + knock_interval * flame_points.size() + ember_seconds)
	var tween := create_tween()
	tween.tween_property(_stage, ^"modulate:a", 1.0, mourning_fade_in / playback_speed)
	if not await _hold(quiet):
		return
	mourning_shown.emit()
	if wait_for_release and not _released:
		await _release_requested
	if not is_playing():
		return
	for i in _flames.size():
		_play_sfx(knock_sound, knock_volume_db)
		_flames[i].set_meta(&"lit", false)
		var dimmer := create_tween()
		dimmer.tween_property(_dim, ^"color:a", 0.96 * float(i + 1) / _flames.size(), 0.5 / playback_speed)
		if not await _hold(knock_interval):
			return
	if not await _hold(ember_seconds):
		return
	var out := create_tween()
	out.tween_property(_stage, ^"modulate:a", 0.0, to_black_seconds / playback_speed)
	out.parallel().tween_property(_bell, ^"volume_db", -60.0, to_black_seconds / playback_speed)
	await out.finished


# --- 镜头 ----------------------------------------------------------------------

## 暂停菜单打开时演出一起停。返回 false = 中途被 skip()。
func _hold(seconds: float) -> bool:
	if seconds > 0.0:
		await get_tree().create_timer(seconds / playback_speed, false).timeout
	return is_playing() and is_inside_tree()


func _push_to(center: Vector2, zoom: float, seconds: float) -> void:
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
	var from_center := _view_center
	var from_zoom := _view_zoom
	_view_tween = create_tween()
	_view_tween.tween_method(func(t: float) -> void:
		_set_view(from_center.lerp(center, t), lerpf(from_zoom, zoom, t), false),
		0.0, 1.0, maxf(seconds / playback_speed, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _set_view(center: Vector2, zoom: float, stop_push: bool = true) -> void:
	if stop_push and _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
	# 推近时画面不能露边。
	var half := gameplay_size * 0.5 / zoom
	_view_center = center.clamp(half, gameplay_size - half)
	_view_zoom = zoom
	if _stage != null:
		_stage.scale = Vector2.ONE * zoom
		_stage.position = gameplay_size * 0.5 - _view_center * zoom


func _rest_y() -> float:
	return (get_viewport().get_visible_rect().size.y - gameplay_size.y) * 0.5


# --- 声音 ----------------------------------------------------------------------

var _music_mark: float = 0.0


func _play_music() -> void:
	if _music.stream != null and not _music.playing:
		_music.play()


## 记下现在放到哪，之后每张故障帧都跳回这里，像卡住的唱片。
func _break_music() -> void:
	if _music.playing:
		_music_mark = _music.get_playback_position()


func _stutter_music() -> void:
	if _music.playing:
		_music.play(_music_mark)


func _play_sfx(stream: AudioStream, volume_db: float) -> void:
	if stream == null:
		return
	_sfx.stream = stream
	_sfx.volume_db = volume_db
	_sfx.play()


# --- 搭建 / 收尾 ----------------------------------------------------------------

func _build() -> void:
	super._build()
	_stage = Node2D.new()
	_stage.name = "Stage"
	_picture.add_child(_stage)
	_backdrop.reparent(_stage, false)
	for slot in _slots:
		slot.reparent(_stage, false)
	_set_view(GAME_RECT.size * 0.5, 1.0)
	_music = _borrowed_music
	if _music == null:
		_music = AudioStreamPlayer.new()
		_music.stream = music
		_music.volume_db = music_volume_db
		_layer.add_child(_music)
	_sfx = AudioStreamPlayer.new()
	_layer.add_child(_sfx)
	_bell = AudioStreamPlayer.new()
	_bell.stream = bell_sound
	_bell.volume_db = bell_volume_db
	_layer.add_child(_bell)


## 灵堂的动静，由后往前：六点烛光、压暗层、一炉香、飘落的纸钱（2026-12-24 用户定：盖在香炉上面）。叠在画上，不改画。
func _build_mourning() -> void:
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var glow := _make_glow()
	for point in flame_points:
		_flames.append(_add_glow(glow, additive, point, 0.62, Color(1.0, 0.86, 0.66, 0.0)))
		_flames[-1].set_meta(&"lit", true)
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color(0, 0, 0, 0)
	_dim.size = gameplay_size
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_dim)
	if mourning_censer:
		var censer: Node2D = CENSER_ART.new()
		censer.name = "Censer"
		censer.position = censer_position
		censer.scale = Vector2.ONE * censer_scale
		censer.set(&"unlit_texture", censer_texture)
		censer.set(&"lit_texture", censer_texture)
		censer.set(&"grade_enabled", false)
		censer.set(&"tip_offset", censer_tip)
		censer.set(&"tip_dot_radius", censer_tip_dot_radius)
		var smoke_ratio := censer_smoke_scale / censer_scale
		censer.set(&"smoke_offset", censer_tip - SMOKE_ROOT * smoke_ratio)
		_stage.add_child(censer)
		censer.call(&"set_state", true, true)
		var smoke := censer.get_node(^"Smoke") as Node2D
		smoke.scale = Vector2.ONE * smoke_ratio
		smoke.modulate.a = censer_smoke_alpha
		var tip: Vector2 = censer_position + censer_tip * censer_scale
		var ember := _add_glow(glow, additive, tip, 0.16, Color(1.0, 0.42, 0.2, 0.9))
		ember.name = "Ember"
	if paper_coin_count > 0:
		_coins = PAPER_COINS.new()
		_coins.name = "PaperCoins"
		_coins.set(&"amount", paper_coin_count)
		_coins.set(&"speed_scale", playback_speed)
		_stage.add_child(_coins)


func _add_glow(texture: Texture2D, blend: Material, at: Vector2, size: float, color: Color) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.material = blend
	sprite.position = at
	sprite.scale = Vector2.ONE * size
	sprite.modulate = color
	_stage.add_child(sprite)
	return sprite


func _make_glow() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.4), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


## 烛光各自晃；灭掉的慢慢暗下去。纸钱在压暗层上面，自己跟着暗。
func _process(delta: float) -> void:
	if _flames.is_empty():
		return
	_flicker_time += delta
	for i in _flames.size():
		var flame := _flames[i]
		var target := 0.0
		if flame.get_meta(&"lit"):
			target = 0.34 + 0.07 * sin(_flicker_time * (5.1 + i * 0.7) + i * 1.9) \
				+ 0.04 * sin(_flicker_time * (11.3 + i * 1.3))
		flame.modulate.a = lerpf(flame.modulate.a, target, 1.0 - exp(-delta * 8.0))
	if _coins != null:
		var light := 1.0 - _dim.color.a
		_coins.modulate = Color(light, light, light)


func skip() -> void:
	if _music != null:
		_music.stop()  # 借来的那条不会跟着 _layer 删掉
	super.skip()
	_release_requested.emit()  # 正在等台词的协程醒来，看到已经不在演了就退出


func _teardown() -> void:
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
	_flames.clear()
	_stage = null
	_dim = null
	_coins = null
	_music = null  # 自己建的声音节点挂在 _layer 下，跟着一起删
	_sfx = null
	_bell = null
	super._teardown()
