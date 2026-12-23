extends Cutscene
## c03 回程墙下「被家丁发现」：花窗后面家丁的脑袋一批一批冒出来（默认 4 批、越往后越多）；
## **只在冒脑袋的时候闪**——闪一下（黑一下、亮一下）就多一批，批与批之间画面不动；挤满之后不再闪
## → 丽娘从箱子上摔下来 → 黑幕。
## **演完停在全黑**（ScreenFade 不透明），Director 趁黑切关。
##
## 草稿：脑袋数量、出现顺序和快慢、闪烁的频率和明暗、摔落的距离和时长全是导出参数，终稿归用户。
## 只管表现（Cutscene 规则）：不写 Flag、不切关。台词由 Director 在 `crowd_filled` 之后自己放，
## 放完调 `release()` 再往下演（`wait_for_release` 为假时不等）。
##
## 家丁脑袋：复用第二次循环花窗突脸的图（servant_face.png），演出时现建在 `heads_parent_path` 下
## （关卡里是 Background/BehindMiddle：scale 0.6、z -2，画在远景之后、中景之前），坐标就是 PSD 画布坐标。
## 每扇窗一个裁切多边形（`window_polygons`，窗洞的凸包），脑袋只在窗洞里露出来；`wave_count` = 0
## 时改回一个一个从窗外滑进来（看上去是从窗沿挤进来）。窗棂画在中景上，自然压在脑袋前面。
## 闪烁：一层全屏 CanvasLayer（压暗用黑色、闪亮用叠加的冷白色），在 FrameBars / 对白框之下。
## `flicker_between_waves` 打开就退回旧草稿：从头到尾一直乱闪。
## 摔落：只动 PlayerVisual（位移 + 绕脚底旋转）和它的 Sprite 帧，不碰物理身体——人还“站”在箱顶的
## 碰撞上，不会被重力拽走。黑下来之后全部复原、现建的节点全删。
## 不挂全局类名：新 class_name 对 headless 运行不可见（见 AGENTS.md）。

signal crowd_filled ## 最后一个脑袋挤进来、停够了（Director 在这之后放台词）
signal fell ## 丽娘摔到地上的那一下
signal _release_requested

## 放脑袋的父节点（scale = 长卷倍率，子节点填 PSD 坐标）。
@export var heads_parent_path: NodePath
@export var screen_fade_path: NodePath
## 留空就不动黑边。
@export var frame_bars_path: NodePath
## 落地震屏用（只动 offset）。留空不震。
@export var camera_path: NodePath
@export var head_texture: Texture2D
## 为真：脑袋挤满后停住，等 Director 调 `release()`（中间放台词）再摔。
@export var wait_for_release: bool = false

@export_group("花窗")
## 每扇窗一个裁切多边形（PSD 画布坐标）。默认是灯谜墙左边三扇花窗窗洞的凸包：大窗、云形窗、小窗
## （从 courtyard_03_middle.png 的透明区算的）。往里加多边形就多一处冒脑袋的地方。
@export var window_polygons: Array[PackedVector2Array] = [
	PackedVector2Array([
		Vector2(10778, 728), Vector2(10688, 614), Vector2(10680, 596), Vector2(10686, 549), Vector2(10850, 355),
		Vector2(10892, 335), Vector2(10931, 330), Vector2(10973, 348), Vector2(10986, 376), Vector2(11009, 527),
		Vector2(10999, 588), Vector2(10970, 650), Vector2(10855, 732), Vector2(10823, 748),
	]),
	PackedVector2Array([
		Vector2(11160, 610), Vector2(11145, 554), Vector2(11188, 512), Vector2(11292, 450), Vector2(11376, 442),
		Vector2(11412, 448), Vector2(11540, 514), Vector2(11565, 532), Vector2(11572, 590), Vector2(11546, 623),
		Vector2(11409, 685), Vector2(11356, 696), Vector2(11275, 671), Vector2(11188, 628),
	]),
	PackedVector2Array([
		Vector2(10529, 605), Vector2(10530, 633), Vector2(10528, 674), Vector2(10517, 682), Vector2(10442, 727),
		Vector2(10378, 745), Vector2(10363, 744), Vector2(10338, 729), Vector2(10333, 717), Vector2(10338, 698),
		Vector2(10366, 657), Vector2(10378, 649), Vector2(10493, 593), Vector2(10508, 592),
	]),
]

@export_group("家丁脑袋")
## 一共冒多少个。比窗里排得下的位置多时，多出来的叠在已有位置上（更挤）。
@export_range(0, 200) var head_count: int = 36
## 0 = 每次随机；非 0 = 每次一模一样（方便对比调参）。
@export var random_seed: int = 22
## 贴图里脸的中心（贴图像素）：落点对准这里。
@export var head_pivot: Vector2 = Vector2(86.0, 100.0)
## 脑袋大小（1 = 和花窗突脸那张一样大）。
@export_range(0.1, 3.0, 0.01) var head_scale_min: float = 0.7
@export_range(0.1, 3.0, 0.01) var head_scale_max: float = 1.05
## 落点网格间距（PSD px）：越小挤得越密、叠得越多。
@export_range(10.0, 400.0, 1.0) var head_spacing: float = 70.0
## 每个脑袋落点的随机偏移（占间距的比例）。
@export_range(0.0, 1.0, 0.01) var head_scatter: float = 0.3
## 每个脑袋的随机歪头（度）。
@export_range(0.0, 45.0, 0.5) var head_tilt_degrees: float = 8.0
## 过场开始（黑边收起）后静多久才闪第一下、冒第一批。
@export_range(0.0, 5.0, 0.01, "suffix:s") var first_head_delay: float = 0.8
## 分几批冒出来：同一批的脑袋一起出现（一批就是一“帧”）。0 = 一个一个来（每个从窗沿滑进来）。
## 用户 2026-12-22：“几个几个一起出现，总共四五帧就可以了”，看过 5 批后定为 4 批。
@export_range(0, 50) var wave_count: int = 4
## 每批人数怎么分：0 = 每批一样多；1 = 按 1:2:3:4 越来越多；越大越往后堆。
@export_range(0.0, 4.0, 0.1) var wave_growth: float = 1.0
## 每批的“闪一下”：先黑 dark 秒（趁黑把这批放好）、再亮 flash 秒，然后回到不闪的画面。
## 用户 2026-12-22：“闪一下就多几个脑袋，都出现之后就不用再闪”。dark 为 0 = 不黑、直接亮。
@export_range(0.0, 1.0, 0.01, "suffix:s") var wave_dark_seconds: float = 0.1
@export_range(0.0, 1.0, 0.01, "suffix:s") var wave_flash_seconds: float = 0.08
## 每次闪几下明暗：2 = 黑一下、亮一下；4 = 黑亮黑亮……（脑袋总在第一下黑的时候放好）。
@export_range(1, 12) var wave_flicker_beats: int = 2
## 分批时也从窗沿滑进来（关 = 直接出现在位置上）。一个一个来时总是滑进来。
@export var wave_slide_in: bool = false
## 批与批（一个一个来时就是个与个）之间的间隔：从 first 渐变到 last；curve 越大，前面越慢、后面越急。
@export_range(0.0, 3.0, 0.01, "suffix:s") var first_interval: float = 0.8
@export_range(0.0, 3.0, 0.01, "suffix:s") var last_interval: float = 0.5
@export_range(0.1, 6.0, 0.1) var interval_curve: float = 1.0
## 从多远滑进来（PSD px）、用时多少。方向 = 离落点最近的那条窗沿（再随机偏一点）。
@export_range(0.0, 800.0, 1.0) var enter_distance: float = 220.0
@export_range(0.01, 2.0, 0.01, "suffix:s") var enter_seconds_min: float = 0.12
@export_range(0.01, 2.0, 0.01, "suffix:s") var enter_seconds_max: float = 0.32
## 方向的随机偏转（度）：0 = 都从最近的窗沿正着进来。
@export_range(0.0, 180.0, 1.0) var enter_spread_degrees: float = 40.0
## 新脑袋滑进来时把附近的脑袋往外顶多远（PSD px）。0 = 不顶。只在滑进来时有。
@export_range(0.0, 60.0, 0.5) var crowd_push: float = 10.0
## 后来的脑袋挤到最前面的概率（否则塞在别人后面）。
@export_range(0.0, 1.0, 0.01) var front_chance: float = 0.6
## 待着时的抖动幅度（PSD px）。
@export_range(0.0, 20.0, 0.1) var idle_jitter: float = 2.5
## 隔一会儿猛地换个歪头角度（度）；间隔在 min–max 秒之间随机。0 = 不歪。
@export_range(0.0, 45.0, 0.5) var twitch_degrees: float = 7.0
@export_range(0.05, 5.0, 0.01, "suffix:s") var twitch_every_min: float = 0.5
@export_range(0.05, 5.0, 0.01, "suffix:s") var twitch_every_max: float = 2.2
## 挤满之后停多久（之后发 `crowd_filled`，Director 放台词）。
@export_range(0.0, 5.0, 0.01, "suffix:s") var crowd_hold_seconds: float = 0.6
## 第几批（一个一个来时 = 第几个）冒出来时丽娘扭头看向花窗（0 = 一开始就看；-1 = 不扭头）。
@export var turn_at_step: int = 1
## 花窗在丽娘哪一边（-1 = 左）。
@export var look_direction: int = -1

@export_group("闪烁")
## 闪烁层（FrameBars 50、对白框 60、黑幕 95；要比它们低）。
@export var flicker_layer: int = 40
## 关（默认）= 只在冒脑袋时闪一下，平时画面不动；开 = 旧草稿，从头到尾一直乱闪
## （下面的 hold / chance / full_speedup 只在开的时候用）。
@export var flicker_between_waves: bool = false
## 每一下明暗停多久（秒，随机）。
@export_range(0.01, 2.0, 0.01, "suffix:s") var flicker_hold_min: float = 0.03
@export_range(0.01, 2.0, 0.01, "suffix:s") var flicker_hold_max: float = 0.2
## 刚开始 / 挤满时，每一下变暗的概率。
@export_range(0.0, 1.0, 0.01) var dark_chance_start: float = 0.35
@export_range(0.0, 1.0, 0.01) var dark_chance_full: float = 0.6
## 变暗时黑到什么程度（0 = 不暗，1 = 全黑）。每批的第一下黑用 max（看不见脑袋怎么放上去的）。
@export_range(0.0, 1.0, 0.01) var dark_alpha_min: float = 0.55
@export_range(0.0, 1.0, 0.01) var dark_alpha_max: float = 0.95
## 闪亮（过曝）的亮度（每批那一下亮在 min–max 之间随机），以及一直乱闪时每一下闪亮的概率。
@export_range(0.0, 1.0, 0.01) var flash_chance: float = 0.15
@export_range(0.0, 1.0, 0.01) var flash_alpha_min: float = 0.25
@export_range(0.0, 1.0, 0.01) var flash_alpha_max: float = 0.55
@export var flash_color: Color = Color(0.78, 0.84, 0.95)
## 不闪的时候画面压多暗：从 start 随脑袋增多涨到 full（只在每次闪完时换一档，不会自己动）。
@export_range(0.0, 1.0, 0.01) var base_dark_start: float = 0.0
@export_range(0.0, 1.0, 0.01) var base_dark_full: float = 0.3
## 挤满时闪烁节奏快到几倍。
@export_range(1.0, 5.0, 0.1) var full_speedup: float = 1.8

@export_group("黑边")
## 开场把上下黑边收到这个画面高度；0 = 不动黑边。
@export var frame_height: float = 590.0
@export_range(0.0, 2.0, 0.01, "suffix:s") var frame_close_seconds: float = 0.22

@export_group("摔落")
## 台词之后（或挤满之后）停多久再摔。
@export_range(0.0, 3.0, 0.01, "suffix:s") var pre_fall_seconds: float = 0.25
## 先脚下一滑：往后仰几度、身子先往上一弹多少、用时。
@export_range(0.0, 45.0, 0.5) var slip_degrees: float = 10.0
@export_range(0.0, 60.0, 0.5) var slip_rise: float = 8.0
@export_range(0.01, 2.0, 0.01, "suffix:s") var slip_seconds: float = 0.16
## 往哪边摔（1 = 右，-1 = 左；默认背对花窗往右倒）。
@export var fall_direction: int = 1
## 落地时 PlayerVisual 相对脚底挪多少（x 横向、y 往下；箱子高约 100）、身子转多少度。
@export var fall_offset: Vector2 = Vector2(70.0, 72.0)
@export_range(0.0, 180.0, 0.5) var fall_degrees: float = 84.0
@export_range(0.05, 3.0, 0.01, "suffix:s") var fall_seconds: float = 0.42
## 落地一弹：回弹几度、用时。
@export_range(0.0, 45.0, 0.5) var bounce_degrees: float = 6.0
@export_range(0.01, 1.0, 0.01, "suffix:s") var bounce_seconds: float = 0.14
## 落地震屏（像素）和时长。
@export_range(0.0, 60.0, 0.5) var impact_shake: float = 10.0
@export_range(0.0, 2.0, 0.01, "suffix:s") var impact_shake_seconds: float = 0.3
## 摔的时候把当前帧定住（不再呼吸 / 迈步），整个人当一张图转下去。
@export var freeze_sprite_on_fall: bool = true
## 摔下时 / 落地后换的动画名（不带 _left / _right，按朝向自动补）；留空 = 不换帧。
## 默认留空：c03 里丽娘空手，现有的 fall / land（跳跃）帧手里拿着蜡烛，换上会凭空多出一根蜡烛。
## 画师出了空手的摔落帧后填这里。
@export var fall_animation: StringName = &""
@export var impact_animation: StringName = &""
## 落地那一下闪多亮（0 = 不闪）。用户 2026-12-22：挤满之后就不再闪，默认 0，只剩震屏。
@export_range(0.0, 1.0, 0.01) var impact_flash: float = 0.0
## 落地后停多久再黑。
@export_range(0.0, 5.0, 0.01, "suffix:s") var after_fall_seconds: float = 0.7

@export_group("黑幕")
## 变黑用时；0 = 硬切。
@export_range(0.0, 5.0, 0.01, "suffix:s") var blackout_seconds: float = 0.0
## 黑下来之后再停多久才算演完（之后 Director 切关）。
@export_range(0.0, 5.0, 0.01, "suffix:s") var black_hold_seconds: float = 1.0

@export_group("音效")
## 全部可选，留空就静默（音效要用真实录音，还没配）。head_sound 每批闪的时候响一次；
## flicker_loop 只在 `flicker_between_waves` 打开（一直乱闪）时循环。
@export var head_sound: AudioStream
@export var impact_sound: AudioStream
@export var flicker_loop: AudioStream


## 一个脑袋的运行时状态。
class Head:
	var sprite: Sprite2D
	var window: int
	var rest: Vector2
	var tilt: float
	var phase: float
	var next_twitch: float
	var entering: bool = true


var _rng := RandomNumberGenerator.new()
var _token: int = 0
var _layer: CanvasLayer = null
var _dark: ColorRect = null
var _flash: ColorRect = null
var _crowd: Node2D = null
var _windows: Array[Node2D] = []
var _heads: Array[Head] = []
var _flicker_on: bool = false
var _flicker_left: float = 0.0
var _progress: float = 0.0
## 正在闪的这一次（一批脑袋）：一共几下、闪到第几下、这一下还剩多久。
var _burst_beats: int = 0
var _burst_index: int = 0
var _burst_left: float = 0.0
var _clock: float = 0.0
var _released: bool = false
var _bars: CanvasLayer = null
var _bars_height: float = -1.0
var _camera: Camera2D = null
var _camera_offset: Vector2 = Vector2.ZERO
var _visual: Node2D = null
var _sprite: AnimatedSprite2D = null
var _visual_saved: bool = false
var _visual_position: Vector2 = Vector2.ZERO
var _visual_rotation: float = 0.0
var _sprite_animation: StringName = &""
var _sprite_flip: bool = false
var _sfx_head: AudioStreamPlayer = null
var _sfx_impact: AudioStreamPlayer = null
var _sfx_loop: AudioStreamPlayer = null


func _ready() -> void:
	set_process(false)


## 台词放完，接着往下演（摔下 → 黑幕）。没在等也可以先调，到时就不停。
func release() -> void:
	_released = true
	_release_requested.emit()


## 现在已经冒出来的脑袋个数（测试 / 调试用）。
func get_head_count() -> int:
	return _heads.size()


## 当前闪烁层的压暗程度（0–1）和闪亮程度（0–1）（测试 / 调试用）。
func get_light_state() -> Vector2:
	if _dark == null or _flash == null:
		return Vector2.ZERO
	return Vector2(_dark.color.a, _flash.color.a)


func skip() -> void:
	_teardown()
	super.skip()
	_release_requested.emit()  # 正在等台词的协程醒来，看到已经不在演了就退出


func _perform() -> void:
	_token += 1
	var token := _token
	_released = false
	if random_seed != 0:
		_rng.seed = random_seed
	else:
		_rng.randomize()
	_build()
	_close_bars()
	var steps := _split_steps(_plan_targets())
	_flicker_on = true
	_flicker_left = 0.0
	_burst_beats = 0
	_set_light(_steady_dark(), 0.0)
	set_process(true)
	if _sfx_loop != null and flicker_between_waves:
		_sfx_loop.play()
	if turn_at_step == 0:
		_turn_player()
	await _wait(first_head_delay)
	if not _alive(token):
		return
	for i in steps.size():
		_progress = float(i + 1) / float(steps.size())
		_reveal_step(steps[i])
		if i + 1 == turn_at_step:
			_turn_player()
		if i < steps.size() - 1:
			await _wait(_interval_for(i, steps.size()))
			if not _alive(token):
				return
	_progress = 1.0
	await _wait(crowd_hold_seconds)
	if not _alive(token):
		return
	crowd_filled.emit()
	if wait_for_release and not _released:
		await _release_requested
		if not _alive(token):
			return
	await _wait(pre_fall_seconds)
	if not _alive(token):
		return
	await _fall(token)
	if not _alive(token):
		return
	await _wait(after_fall_seconds)
	if not _alive(token):
		return
	await _blackout()
	if not _alive(token):
		return
	_teardown()
	await _wait(black_hold_seconds)
	if not _alive(token):
		return
	finish()


func _process(delta: float) -> void:
	_clock += delta
	if _burst_beats > 0:
		_update_burst(delta)
	elif _flicker_on and flicker_between_waves:
		_update_flicker(delta)
	_update_heads(delta)


# --- 搭建 / 拆除 -------------------------------------------------------------------

func _build() -> void:
	_teardown()
	_layer = CanvasLayer.new()
	_layer.name = "ServantCrowdFlicker"
	_layer.layer = flicker_layer
	add_child(_layer)
	_dark = _full_rect(Color(0.0, 0.0, 0.0, 0.0))
	_dark.name = "Dark"
	_layer.add_child(_dark)
	_flash = _full_rect(Color(flash_color.r, flash_color.g, flash_color.b, 0.0))
	_flash.name = "Flash"
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_flash.material = add
	_layer.add_child(_flash)

	var parent := get_node_or_null(heads_parent_path) as Node2D
	if parent == null:
		push_warning("ServantCrowd: 没接上 heads_parent_path，家丁脑袋不会出现。")
	else:
		_crowd = Node2D.new()
		_crowd.name = "ServantCrowd"
		parent.add_child(_crowd)
		for i in window_polygons.size():
			var clip := Polygon2D.new()
			clip.name = "Window%d" % i
			clip.polygon = window_polygons[i]
			clip.color = Color.WHITE
			clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
			_crowd.add_child(clip)
			_windows.append(clip)

	_bars = get_node_or_null(frame_bars_path) as CanvasLayer
	_camera = get_node_or_null(camera_path) as Camera2D
	if _camera != null:
		_camera_offset = _camera.offset
	_sfx_head = _make_player(head_sound)
	_sfx_impact = _make_player(impact_sound)
	_sfx_loop = _make_player(flicker_loop)


func _teardown() -> void:
	set_process(false)
	_flicker_on = false
	_burst_beats = 0
	_progress = 0.0
	_heads.clear()
	_windows.clear()
	if _crowd != null:
		_crowd.queue_free()
		_crowd = null
	if _layer != null:
		_layer.queue_free()
		_layer = null
		_dark = null
		_flash = null
	if _bars != null and _bars_height >= 0.0:
		_bars.set(&"gameplay_height", _bars_height)
	_bars_height = -1.0
	if _camera != null:
		_camera.offset = _camera_offset
	_restore_player_visual()
	for sfx: AudioStreamPlayer in [_sfx_head, _sfx_impact, _sfx_loop]:
		if sfx != null:
			sfx.queue_free()
	_sfx_head = null
	_sfx_impact = null
	_sfx_loop = null


func _full_rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _make_player(stream: AudioStream) -> AudioStreamPlayer:
	if stream == null:
		return null
	var sfx := AudioStreamPlayer.new()
	sfx.stream = stream
	add_child(sfx)
	return sfx


func _close_bars() -> void:
	if _bars == null or frame_height <= 0.0:
		return
	_bars_height = float(_bars.get(&"gameplay_height"))
	if frame_close_seconds <= 0.0:
		_bars.set(&"gameplay_height", frame_height)
		return
	var tween := create_tween()
	tween.tween_property(_bars, "gameplay_height", frame_height, frame_close_seconds) \
		.set_trans(Tween.TRANS_SINE)


# --- 闪烁 ------------------------------------------------------------------------

## 闪一下（一批脑袋）：第 0、2、4… 下黑，第 1、3、5… 下亮；闪完回到不闪的画面。
func _start_burst() -> void:
	_burst_beats = maxi(wave_flicker_beats, 1)
	_burst_index = 0
	_next_burst_beat()


func _update_burst(delta: float) -> void:
	_burst_left -= delta
	if _burst_left <= 0.0:
		_next_burst_beat()


func _next_burst_beat() -> void:
	while _burst_index < _burst_beats:
		var dark := _burst_index % 2 == 0
		var hold := wave_dark_seconds if dark else wave_flash_seconds
		var first := _burst_index == 0
		_burst_index += 1
		if hold <= 0.0:
			continue
		if dark:
			_set_light(dark_alpha_max if first else _rng.randf_range(dark_alpha_min, dark_alpha_max), 0.0)
		else:
			_set_light(0.0, _rng.randf_range(flash_alpha_min, maxf(flash_alpha_min, flash_alpha_max)))
		_burst_left = hold
		return
	_burst_beats = 0
	_flicker_left = 0.0
	_settle_light()


## 回到不闪的画面（底子按脑袋多少压暗）。
func _settle_light() -> void:
	_set_light(_steady_dark(), 0.0)


func _steady_dark() -> float:
	return lerpf(base_dark_start, base_dark_full, _progress)


## 旧草稿的一直乱闪（`flicker_between_waves` 打开时）。
func _update_flicker(delta: float) -> void:
	_flicker_left -= delta * lerpf(1.0, full_speedup, _progress)
	if _flicker_left > 0.0:
		return
	_flicker_left = _rng.randf_range(flicker_hold_min, maxf(flicker_hold_min, flicker_hold_max))
	var roll := _rng.randf()
	var dark_chance := lerpf(dark_chance_start, dark_chance_full, _progress)
	if roll < flash_chance:
		_set_light(0.0, _rng.randf_range(flash_alpha_min, flash_alpha_max))
		_flicker_left *= 0.5  # 闪亮只是一下
	elif roll < flash_chance + dark_chance:
		_set_light(_rng.randf_range(dark_alpha_min, dark_alpha_max), 0.0)
	else:
		_set_light(_steady_dark() * _rng.randf_range(0.6, 1.0), 0.0)


func _set_light(dark: float, flash: float) -> void:
	if _dark != null:
		_dark.color.a = clampf(dark, 0.0, 1.0)
	if _flash != null:
		_flash.color.a = clampf(flash, 0.0, 1.0)


# --- 家丁脑袋 ----------------------------------------------------------------------

## 先在每扇窗里排好落点（错开的网格 + 随机偏移，落在窗洞多边形里才算），打乱顺序，
## 取 head_count 个；不够就在已有落点上再叠。每个落点带上从哪边滑进来。
func _plan_targets() -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	var step := maxf(head_spacing, 1.0)
	for w in window_polygons.size():
		var poly := window_polygons[w]
		if poly.size() < 3:
			continue
		var rect := _poly_rect(poly)
		var row := 0
		var y := rect.position.y + step * 0.5
		while y < rect.end.y:
			var x := rect.position.x + step * (0.5 if row % 2 == 0 else 1.0)
			while x < rect.end.x:
				var p := Vector2(x, y) + Vector2(_rng.randf_range(-1.0, 1.0),
					_rng.randf_range(-1.0, 1.0)) * step * head_scatter
				if Geometry2D.is_point_in_polygon(p, poly):
					cells.append({"window": w, "pos": p, "center": rect.get_center()})
				x += step
			y += step * 0.87
			row += 1
	_shuffle(cells)
	var targets: Array[Dictionary] = []
	if cells.is_empty():
		return targets
	for i in head_count:
		var cell: Dictionary = cells[i % cells.size()].duplicate()
		if i >= cells.size():  # 叠上去的：再偏一点，别正好盖住
			cell["pos"] = (cell["pos"] as Vector2) + Vector2(_rng.randf_range(-1.0, 1.0),
				_rng.randf_range(-1.0, 1.0)) * step * 0.4
		var from_center: Vector2 = (cell["pos"] as Vector2) - (cell["center"] as Vector2)
		var dir := from_center.normalized() if from_center.length() > 1.0 \
			else Vector2.RIGHT.rotated(_rng.randf() * TAU)
		cell["dir"] = dir.rotated(deg_to_rad(_rng.randf_range(-enter_spread_degrees, enter_spread_degrees)))
		targets.append(cell)
	return targets


## 落点分成几批：`wave_count` 为 0 时一个一批；否则分成 wave_count 批，
## 第 i 批的人数按 (i+1)^wave_growth 的比例分（最大余数取整，每批至少一个）。
func _split_steps(targets: Array[Dictionary]) -> Array[Array]:
	var steps: Array[Array] = []
	if targets.is_empty():
		return steps
	if wave_count <= 0:
		for target in targets:
			steps.append([target])
		return steps
	var n := mini(wave_count, targets.size())
	var weights: Array[float] = []
	var total_weight := 0.0
	for i in n:
		var w := pow(float(i + 1), wave_growth)
		weights.append(w)
		total_weight += w
	var spare := targets.size() - n  # 每批先保底一个，剩下的按比例分
	var sizes: Array[int] = []
	var remainders: Array[float] = []
	var given := 0
	for i in n:
		var share := float(spare) * weights[i] / total_weight
		sizes.append(1 + floori(share))
		remainders.append(share - floorf(share))
		given += floori(share)
	while given < spare:  # 余下的按小数部分从大到小补
		var best := 0
		for i in n:
			if remainders[i] > remainders[best]:
				best = i
		sizes[best] += 1
		remainders[best] = -1.0
		given += 1
	var cursor := 0
	for size in sizes:
		steps.append(targets.slice(cursor, cursor + size))
		cursor += size
	return steps


## 放出一批：闪一下（先黑、趁黑把这批放好，亮起来就看见多了一批）。
## 调用前先更新 `_progress`，闪完回到的底子才是这一批之后的暗度。
func _reveal_step(batch: Array) -> void:
	var batched := wave_count > 0
	if _flicker_on:
		_start_burst()
	var slide := not batched or wave_slide_in
	for target: Dictionary in batch:
		_spawn_head(target, slide)
	if _sfx_head != null:
		_sfx_head.pitch_scale = _rng.randf_range(0.85, 1.15)
		_sfx_head.play()


## `slide` 为真：从窗沿滑进来、把旁边的往外顶；为假：直接出现在落点上。
func _spawn_head(target: Dictionary, slide: bool) -> void:
	var w: int = target["window"]
	if head_texture == null or w >= _windows.size():
		return
	var window := _windows[w]
	var head := Head.new()
	head.window = w
	head.rest = target["pos"]
	head.tilt = deg_to_rad(_rng.randf_range(-head_tilt_degrees, head_tilt_degrees))
	head.phase = _rng.randf() * TAU
	head.next_twitch = _rng.randf_range(twitch_every_min, maxf(twitch_every_min, twitch_every_max))
	var sprite := Sprite2D.new()
	sprite.name = "Head%d" % _heads.size()
	sprite.texture = head_texture
	sprite.centered = false
	sprite.offset = -head_pivot
	var s := _rng.randf_range(head_scale_min, maxf(head_scale_min, head_scale_max))
	sprite.scale = Vector2(s, s)
	sprite.flip_h = _rng.randf() < 0.5
	sprite.rotation = head.tilt
	var dir: Vector2 = target["dir"]
	var travel := enter_distance if slide else 0.0
	sprite.position = head.rest + dir * travel
	window.add_child(sprite)
	if _rng.randf() >= front_chance:
		window.move_child(sprite, 0)  # 塞到别人后面
	head.sprite = sprite
	_heads.append(head)
	if travel <= 0.0:
		head.entering = false
		return
	var seconds := _rng.randf_range(enter_seconds_min, maxf(enter_seconds_min, enter_seconds_max))
	var tween := create_tween()
	tween.tween_property(sprite, "position", head.rest, seconds) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: head.entering = false)
	_push_neighbours(head)


## 新来的把同一扇窗里挨得近的往外顶一点：越挤越紧。
func _push_neighbours(newcomer: Head) -> void:
	if crowd_push <= 0.0:
		return
	var reach := head_spacing * 1.2
	for other in _heads:
		if other == newcomer or other.window != newcomer.window or other.entering:
			continue
		var away := other.rest - newcomer.rest
		var dist := away.length()
		if dist >= reach:
			continue
		var dir := away / dist if dist > 0.5 else Vector2.RIGHT.rotated(_rng.randf() * TAU)
		other.rest += dir * crowd_push * (1.0 - dist / reach)
		var tween := create_tween()
		tween.tween_property(other.sprite, "position", other.rest, 0.12) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## 待着的脑袋：细细地抖，隔一阵猛地换个歪头角度。
func _update_heads(delta: float) -> void:
	for head in _heads:
		if not is_instance_valid(head.sprite):
			continue
		var jitter := Vector2(sin(_clock * 9.0 + head.phase), cos(_clock * 7.3 + head.phase * 1.7)) \
			* idle_jitter
		head.sprite.offset = -head_pivot + jitter / maxf(head.sprite.scale.x, 0.01)
		if twitch_degrees <= 0.0:
			continue
		head.next_twitch -= delta
		if head.next_twitch <= 0.0:
			head.next_twitch = _rng.randf_range(twitch_every_min, maxf(twitch_every_min, twitch_every_max))
			head.sprite.rotation = head.tilt + deg_to_rad(_rng.randf_range(-twitch_degrees, twitch_degrees))


func _interval_for(index: int, total: int) -> float:
	var t := clampf(float(index) / float(maxi(total - 2, 1)), 0.0, 1.0)
	return lerpf(last_interval, first_interval, pow(1.0 - t, interval_curve))


# --- 丽娘 ------------------------------------------------------------------------

func _turn_player() -> void:
	var player := _get_player()
	if player != null and player.has_method("face") and look_direction != 0:
		player.call("face", look_direction)


## 脚下一滑 → 往后倒、摔下箱子 → 落地一弹 + 震屏。
func _fall(token: int) -> void:
	var player := _get_player()
	_visual = player.get_node_or_null(^"PlayerVisual") as Node2D if player != null else null
	if _visual == null:
		fell.emit()
		return
	_sprite = _visual.get_node_or_null(^"Sprite") as AnimatedSprite2D
	_visual_saved = true
	_visual_position = _visual.position
	_visual_rotation = _visual.rotation
	if _sprite != null:
		_sprite_animation = _sprite.animation
		_sprite_flip = _sprite.flip_h
	var dir := -1.0 if fall_direction < 0 else 1.0
	if freeze_sprite_on_fall and _sprite != null:
		_sprite.pause()
	_play_sided(fall_animation, false)
	var slip := create_tween().set_parallel(true)
	slip.tween_property(_visual, "rotation", _visual_rotation + deg_to_rad(slip_degrees) * dir,
		slip_seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	slip.tween_property(_visual, "position:y", _visual_position.y - slip_rise, slip_seconds) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await slip.finished
	if not _alive(token):
		return
	var lying := _visual_rotation + deg_to_rad(fall_degrees) * dir
	var drop := create_tween().set_parallel(true)
	drop.tween_property(_visual, "position:x", _visual_position.x + fall_offset.x * dir, fall_seconds)
	drop.tween_property(_visual, "position:y", _visual_position.y + fall_offset.y, fall_seconds) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.tween_property(_visual, "rotation", lying, fall_seconds) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await drop.finished
	if not _alive(token):
		return
	# 落地：换落地帧、震屏、身子弹一下（`impact_flash` > 0 时再闪一下）。
	_play_sided(impact_animation, true)
	if impact_flash > 0.0:
		_set_light(0.0, impact_flash)
		_flicker_left = 0.06
		if not flicker_between_waves:
			create_tween().tween_callback(_settle_light).set_delay(0.06)
	if _sfx_impact != null:
		_sfx_impact.play()
	fell.emit()
	var bounce := create_tween()
	bounce.tween_property(_visual, "rotation", lying - deg_to_rad(bounce_degrees) * dir,
		bounce_seconds * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	bounce.tween_property(_visual, "rotation", lying, bounce_seconds * 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_shake()
	await bounce.finished


## 按朝向放 `<base>_left` / `<base>_right`（没有就放 base 并翻转）；`hold_first` 停在第一帧。
func _play_sided(base: StringName, hold_first: bool) -> void:
	if _sprite == null or _sprite.sprite_frames == null or base == &"":
		return
	var frames := _sprite.sprite_frames
	var left := look_direction < 0
	var sided := StringName("%s_%s" % [base, "left" if left else "right"])
	if frames.has_animation(sided):
		_sprite.flip_h = false
		_sprite.play(sided)
	elif frames.has_animation(base):
		_sprite.flip_h = left
		_sprite.play(base)
	else:
		return
	if hold_first:
		_sprite.pause()
		_sprite.frame = 0


func _shake() -> void:
	if _camera == null or impact_shake <= 0.0 or impact_shake_seconds <= 0.0:
		return
	var tween := create_tween()
	tween.tween_method(_apply_shake, 0.0, 1.0, impact_shake_seconds)
	tween.tween_callback(_apply_shake.bind(1.0))


## t 从 0 到 1：震幅越来越小，到 1 回到原位。
func _apply_shake(t: float) -> void:
	if _camera == null:
		return
	var amount := impact_shake * (1.0 - t)
	_camera.offset = _camera_offset + Vector2(_rng.randf_range(-1.0, 1.0),
		_rng.randf_range(-1.0, 1.0)) * amount


func _restore_player_visual() -> void:
	if not _visual_saved:
		return
	_visual_saved = false
	if is_instance_valid(_visual):
		_visual.position = _visual_position
		_visual.rotation = _visual_rotation
	if is_instance_valid(_sprite) and _sprite_animation != &"":
		_sprite.flip_h = _sprite_flip
		_sprite.play(_sprite_animation)
	_visual = null
	_sprite = null


# --- 黑幕 ------------------------------------------------------------------------

func _blackout() -> void:
	_flicker_on = false  # 停在当前这一下的明暗上，接着黑下去
	_burst_beats = 0
	var fade := get_node_or_null(screen_fade_path) as ScreenFade
	if fade == null:
		push_warning("ServantCrowd: 没接上 screen_fade_path，演完不会停在全黑。")
		_set_light(1.0, 0.0)
		return
	if blackout_seconds <= 0.0:
		fade.set_opaque(true)
	else:
		await fade.fade_out(blackout_seconds)


# --- 工具 ------------------------------------------------------------------------

func _alive(token: int) -> bool:
	return is_playing() and token == _token and is_inside_tree()


## 至少等一帧：保证 `crowd_filled` 之类的信号不会在 play() 里同步发出来。
func _wait(seconds: float) -> void:
	if seconds <= 0.0:
		await get_tree().process_frame
	else:
		await get_tree().create_timer(seconds).timeout


func _poly_rect(poly: PackedVector2Array) -> Rect2:
	var rect := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		rect = rect.expand(p)
	return rect


func _shuffle(items: Array) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: Variant = items[i]
		items[i] = items[j]
		items[j] = tmp
