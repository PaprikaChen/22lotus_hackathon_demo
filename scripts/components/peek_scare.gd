extends Node2D
## 突脸：玩家第一次往右走过 `trigger_x`，子节点 `Art` 依次在 `positions` 上闪现，
## 停完最后一个位置就淡掉。默认纯表现：不锁玩家、不碰交互和剧情状态，
## 只在播过之后写一个持久 Flag（`seen_flag`），读档或回到本关不再播。
##
## 「演出」组可选：`lock_player` 让玩家当场停住；`frame_bars_path` 接上关卡的 FrameBars，
## 开场先把上下黑边收进来（参数默认同追逐战击杀演出：590 高、0.22 秒收、0.2 秒放），
## 播完放开黑边、解锁玩家。
##
## 「自己快闪」组可选：`flash_count` > 0 时 `Art` 先在第一个位置快闪几下，再现身、停留、淡出
## （屏幕不闪）。填了 `blackout_seconds` 时不用这组。
##
## 「全屏闪黑」组可选：填了 `blackout_seconds` 就改走闪黑版——整个屏幕硬切纯黑几下，
## `Art` 趁其中一下黑的时候出现、趁最后一下黑的时候消失（只用 `positions` 第一个位置，
## 不用 `hold_seconds` 和淡出）。
##
## 「逐帧换人」组可选：`Art` 下面摆好几个人，`step_children` 写每一帧亮哪几个，一帧一帧硬切，
## 每帧停 `hold_seconds`，不用 `positions`。
##
## 坐标约定：关卡里把本节点的 scale 设成长卷背景的倍率（courtyard 是 0.6），
## `positions` 就直接填 PSD 里图层左上角的画布坐标（见各关卡素材目录里的 json）。
## `trigger_x` 是世界坐标，和玩家 `global_position.x` 比。
## 不挂全局类名：新 class_name 对 headless 运行不可见（见 AGENTS.md）。

signal scare_started
signal scare_finished

@export var player_path: NodePath
@export var art_path: NodePath = ^"Art"
## 玩家横坐标（世界）第一次达到这里就播。
@export var trigger_x: float = 0.0
## `Art` 依次停的位置（本节点坐标 = PSD 画布坐标）。留空就停在 `Art` 原地。
@export var positions: PackedVector2Array = PackedVector2Array()
## 每个位置（逐帧换人时 = 每帧）停多久（秒）。给得不够时，后面的沿用最后一个值。
@export var hold_seconds: PackedFloat32Array = PackedFloat32Array([0.8])
## 停完最后一个位置后的淡出用时；0 = 直接消失。
@export_range(0.0, 3.0, 0.01, "suffix:s") var fade_out_seconds: float = 0.2
## 播过就写这个持久 Flag，有了它就不再播。留空 = 每次进关都会播。
@export var seen_flag: StringName = &""
## 可选门槛：有这个 Flag 才会触发（比如只在回程才出现）。
@export var required_flag: StringName = &""
## 可选：闪现时放的音效。留空就静默。
@export var sting: AudioStream

@export_group("演出")
## 播的时候锁住玩家输入（当场停住），播完解锁。
@export var lock_player: bool = false
## 接上就在开场收上下黑边、结束放开；留空不动黑边。
@export var frame_bars_path: NodePath
## 黑边收进来后的画面高度（FrameBars.gameplay_height）。
@export var frame_height: float = 590.0
@export_range(0.0, 2.0, 0.01, "suffix:s") var frame_close_seconds: float = 0.22
@export_range(0.0, 2.0, 0.01, "suffix:s") var frame_open_seconds: float = 0.2

@export_group("自己快闪")
## 现身之前 `Art` 自己快闪几下（亮 → 灭算一下）；0 = 不闪，直接现身。
@export_range(0, 10) var flash_count: int = 0
@export_range(0.01, 1.0, 0.01, "suffix:s") var flash_on_seconds: float = 0.07
@export_range(0.01, 1.0, 0.01, "suffix:s") var flash_off_seconds: float = 0.12

@export_group("逐帧换人")
## 每一帧亮 `Art` 的第几个子节点（从 1 数，一帧可以写好几个，空着 = 这一帧没人）；
## 整个留空 = `Art` 自己在 `positions` 上换位置。
@export var step_children: Array[PackedInt32Array] = []

@export_group("全屏闪黑")
## 每一下黑多久（秒），有几个数就黑几下；留空 = 不闪黑，按上面的 hold / 淡出播。
@export var blackout_seconds: PackedFloat32Array = PackedFloat32Array()
## 每一下黑之后画面正常多久（秒），比黑的次数少一个（最后一下黑完就结束）。
@export var blackout_gaps: PackedFloat32Array = PackedFloat32Array()
## `Art` 趁第几下黑的时候出现（从 1 数）；总在最后一下黑的时候消失。
@export_range(1, 10) var appear_on_blackout: int = 1
## 黑幕层（FrameBars 50、对白框 60，要比它们低）。
@export var blackout_layer: int = 40

const LOCK_SOURCE := &"peek_scare"

var _player: Node2D = null
var _art: CanvasItem = null
var _bars: CanvasLayer = null
var _sting_player: AudioStreamPlayer = null
var _played: bool = false
var _playing: bool = false


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node2D
	_art = get_node_or_null(art_path) as CanvasItem
	if not frame_bars_path.is_empty():
		_bars = get_node_or_null(frame_bars_path) as CanvasLayer
		if _bars == null:
			push_warning("PeekScare %s: 没接上 FrameBars，黑边不会收。" % name)
	if _art != null:
		_art.visible = false
	if sting != null:
		_sting_player = AudioStreamPlayer.new()
		_sting_player.stream = sting
		add_child(_sting_player)
	if seen_flag != &"" and StoryFlagManager.has_flag(seen_flag):
		_played = true
	if _player == null or _art == null:
		push_warning("PeekScare %s: 没接上 player 或 Art，不会触发。" % name)
		_played = true
	set_process(not _played)


func _process(_delta: float) -> void:
	if required_flag != &"" and not StoryFlagManager.has_flag(required_flag):
		return
	if _player.global_position.x >= trigger_x:
		play()


## 已经播过（或因为 Flag 不会再播）。
func has_played() -> bool:
	return _played


func is_playing() -> bool:
	return _playing


## 立即播一次（触发线之外也可以手动调）。播过就不再播。
func play() -> void:
	if _played or _art == null:
		return
	_played = true
	_playing = true
	set_process(false)
	if seen_flag != &"":
		StoryFlagManager.set_flag(seen_flag)
	scare_started.emit()
	if lock_player:
		_hold_player()
	var old_height := 0.0
	if _bars != null:
		old_height = _bars.get(&"gameplay_height")
		await _tween_bars(frame_height, frame_close_seconds)
	if not is_inside_tree():
		return
	_art.modulate.a = 1.0
	_show_step(0)
	if blackout_seconds.is_empty():
		await _show_and_fade()
	else:
		await _show_between_blackouts()
	if not is_inside_tree():
		return
	if _bars != null:
		await _tween_bars(old_height, frame_open_seconds)
	if lock_player and is_instance_valid(_player) and _player.has_method(&"end_interaction"):
		_player.call(&"end_interaction", LOCK_SOURCE)
	_playing = false
	scare_finished.emit()


## 普通版：（可选）自己快闪几下，依次停在各个位置（或换过每一帧）上，再淡出。
func _show_and_fade() -> void:
	_reveal_art()
	for i in flash_count:
		await get_tree().create_timer(flash_on_seconds, false).timeout
		if not is_inside_tree():
			return
		_art.visible = false
		await get_tree().create_timer(flash_off_seconds, false).timeout
		if not is_inside_tree():
			return
		_art.visible = true
	var count: int = positions.size() if step_children.is_empty() else step_children.size()
	for i in maxi(count, 1):
		_show_step(i)
		await get_tree().create_timer(_hold_for(i), false).timeout
		if not is_inside_tree():
			return
	if fade_out_seconds > 0.0:
		var tween := create_tween()
		tween.tween_property(_art, "modulate:a", 0.0, fade_out_seconds)
		await tween.finished
	_art.visible = false


## 闪黑版：纯黑和正常画面硬切，`Art` 的出现和消失都藏在黑里。
func _show_between_blackouts() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ScreenBlackout"
	layer.layer = blackout_layer
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(black)
	add_child(layer)
	var last := blackout_seconds.size() - 1
	for i in blackout_seconds.size():
		black.visible = true
		if i == last:
			_art.visible = false
		elif i == appear_on_blackout - 1:
			_reveal_art()
		await get_tree().create_timer(blackout_seconds[i], false).timeout
		if not is_inside_tree():
			return
		black.visible = false
		if i < last and i < blackout_gaps.size():
			await get_tree().create_timer(blackout_gaps[i], false).timeout
			if not is_inside_tree():
				return
	layer.queue_free()


## 换到第几步：逐帧换人时只亮这一帧写的那几个子节点，否则把 `Art` 挪到第几个位置。
func _show_step(index: int) -> void:
	if not step_children.is_empty():
		for i in _art.get_child_count():
			var child := _art.get_child(i) as CanvasItem
			if child != null:
				child.visible = step_children[index].has(i + 1)
	elif index < positions.size() and _art is Node2D:
		(_art as Node2D).position = positions[index]


func _reveal_art() -> void:
	_art.visible = true
	if _sting_player != null:
		_sting_player.play()


## 锁输入并把水平速度清零：落在地上就当场停住，不滑一步（空中照常落地）。
## 用 begin_interaction 而不是裸 lock_input：裸锁是 DISABLED 状态，表现层会保持
## 当前动画，走着触发就会在原地一直迈腿；INTERACT 状态才会换成待机站着。
func _hold_player() -> void:
	if not _player.has_method(&"begin_interaction"):
		return
	_player.call(&"begin_interaction", LOCK_SOURCE)
	var body := _player as CharacterBody2D
	if body != null and body.is_on_floor():
		body.velocity.x = 0.0


func _tween_bars(height: float, seconds: float) -> void:
	if seconds <= 0.0:
		_bars.set(&"gameplay_height", height)
		return
	var tween := create_tween()
	tween.tween_property(_bars, "gameplay_height", height, seconds).set_trans(Tween.TRANS_SINE)
	await tween.finished


func _hold_for(index: int) -> float:
	if hold_seconds.is_empty():
		return 0.8
	return maxf(hold_seconds[mini(index, hold_seconds.size() - 1)], 0.0)
