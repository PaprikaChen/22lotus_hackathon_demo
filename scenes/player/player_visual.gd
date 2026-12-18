class_name PlayerVisual
extends Node2D
## 玩家表现层：把 Player 的状态和朝向映射到动画与左右翻转。
##
## 单向依赖：只监听 player 的 `state_changed` / `direction_changed`，
## **绝不**反向驱动移动。AGENTS.md 硬规则——移动逻辑不得依赖动画资源名，
## 所以这份「状态 → 动画名」的映射只存在于本文件。
##
## 素材还没交付时自动退化为现有的灰盒 Polygon2D：`sprite_path` 指向的
## AnimatedSprite2D 没有 SpriteFrames 就走灰盒，所以这个组件可以先落地，
## 等 liniang_idle.png / liniang_walk.png 到位再填帧。
##
## 朝向：idle / walk 只画朝右一套，向左由 `flip_h` 镜像（见 2D 人物 Sprite 交付规范）。
## 跳跃左右不对称（辫子在一侧），所以画了两套：SpriteFrames 里只要有
## `<动画名>_right` / `<动画名>_left`，就按朝向挑那一套且不翻转；没有才退回镜像。

@export var player_path: NodePath = ^".."
## AnimatedSprite2D。没有 SpriteFrames 时本组件自动隐藏它并显示灰盒。
@export var sprite_path: NodePath
## 现有的灰盒 Polygon2D。接上真素材后自动隐藏。
@export var graybox_path: NodePath

@export_group("Animation Names")
@export var anim_idle: StringName = &"idle"
@export var anim_walk: StringName = &"walk"
@export var anim_interact: StringName = &"interact"
@export var anim_jump: StringName = &"jump"
@export var anim_fall: StringName = &"fall"
## 跳起后落地的收势（只在真正跳过之后播；出生时从空中掉下来不播）。
@export var anim_land: StringName = &"land"
## 追逐模式（Player.set_chase_mode）下替换 idle / walk 的那两套。
@export var chase_anim_idle: StringName = &"chase_idle"
@export var chase_anim_walk: StringName = &"run"
## 不在追逐模式也用 chase_idle 待机（走路照旧）。由关卡打开：游廊追逐关整关
## 都是侧身待机（2026-12-17 用户定）。
@export var always_chase_idle: bool = false

@export_group("Ground Tilt")
## 站在斜面上时，画面绕脚底转到和地面垂直（只转画面，碰撞盒保持竖直，
## 走跳判定不变）。由关卡打开：游廊追逐关先试（2026-12-18 用户定）。
@export var ground_tilt_enabled: bool = false
## 最多歪这么多度，再陡也不继续歪。
@export_range(0.0, 45.0) var ground_tilt_max_degrees: float = 20.0
## 角度跟随的快慢（每秒指数逼近）。碰撞按画稿描的，法线一帧一个方向，
## 不平滑会一直抖。
@export var ground_tilt_follow: float = 10.0
## 离地后回正的快慢。
@export var ground_tilt_air_return: float = 6.0
## 这些 x 范围（世界坐标，x = 左，y = 右）里不歪、保持直立，进出时平滑过渡。
## 追逐关用它把牌匾附近排除掉（2026-12-18 用户定）。
@export var ground_tilt_upright_zones: Array[Vector2] = []

var _player: Player = null
var _sprite: AnimatedSprite2D = null
var _graybox: CanvasItem = null
## 有真素材可播。false = 灰盒模式，本组件只做翻转不碰动画。
var _has_frames: bool = false
## 当前想播的动画（不带 _left/_right 后缀）。
var _base_anim: StringName = &""
var _facing: int = 1
## 这次离地是起跳（而不是踩空 / 出生下落）→ 落地时播收势。
var _jumped: bool = false
var _chase: bool = false
## 当前画面倾斜（弧度，正 = 顺时针）。
var _tilt: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path) as Player
	_sprite = get_node_or_null(sprite_path) as AnimatedSprite2D
	_graybox = get_node_or_null(graybox_path) as CanvasItem
	_has_frames = _sprite != null and _sprite.sprite_frames != null \
		and not _sprite.sprite_frames.get_animation_names().is_empty()

	if _sprite != null:
		_sprite.visible = _has_frames
	if _graybox != null:
		_graybox.visible = not _has_frames

	if _player == null:
		push_warning("PlayerVisual: 没找到 Player，表现层不会更新。")
		return
	_player.state_changed.connect(_on_state_changed)
	_player.direction_changed.connect(_on_direction_changed)
	_player.chase_mode_changed.connect(_on_chase_mode_changed)
	_chase = _player.is_chase_mode()
	if _has_frames:
		_sprite.animation_finished.connect(_on_animation_finished)
	# 进场先对齐一次，别等第一次状态变化才正确。
	_apply_state(_player.get_state())
	_apply_facing(_player.get_facing())


# --- 信号回调 -------------------------------------------------------------------

func _on_state_changed(previous: Player.State, current: Player.State) -> void:
	if current == Player.State.JUMP:
		_jumped = true
	var airborne_before: bool = previous == Player.State.JUMP or previous == Player.State.FALL
	if current == Player.State.IDLE and airborne_before and _jumped:
		_jumped = false
		_play(anim_land)
		return
	if current == Player.State.RUN or current == Player.State.IDLE:
		_jumped = false
	_apply_state(current)


func _on_direction_changed(facing: int) -> void:
	_apply_facing(facing)


func _on_chase_mode_changed(enabled: bool) -> void:
	_chase = enabled
	# 正在跳 / 收势就让它播完，落地时自然换到对应的一套。
	if _base_anim != anim_jump and _base_anim != anim_fall and _base_anim != anim_land:
		_apply_state(_player.get_state())


## 收势播完回 idle（中途起跑 / 再跳已经换走了就不管）。
func _on_animation_finished() -> void:
	if _base_anim == anim_land:
		_apply_state(_player.get_state())


# --- 表现 ----------------------------------------------------------------------

## 状态 → 动画。DISABLED 刻意不换动画：过场 / 区域切换期间保持原样，
## 免得镜头里的人突然抽一下。
func _apply_state(state: Player.State) -> void:
	var anim := _animation_for(state)
	if anim != &"":
		_play(anim)


func _animation_for(state: Player.State) -> StringName:
	match state:
		Player.State.RUN:
			return chase_anim_walk if _chase else anim_walk
		Player.State.INTERACT:
			return _idle_anim() if always_chase_idle else anim_interact
		Player.State.IDLE:
			return _idle_anim()
		Player.State.JUMP:
			return anim_jump
		Player.State.FALL:
			# 只有起跳后的下落才用下落帧；出生下落 / 禁跳关卡踩空的一两帧
			# 仍回落 idle，免得人物突然抽一下。
			return anim_fall if _jumped else _idle_anim()
		_:
			return &""          # DISABLED：保持当前动画


func _idle_anim() -> StringName:
	return chase_anim_idle if _chase or always_chase_idle else anim_idle


## 关卡切换贴地倾斜；关掉时立刻回正。
func set_ground_tilt(enabled: bool) -> void:
	ground_tilt_enabled = enabled
	if not enabled:
		_tilt = 0.0
		_apply_tilt()


func get_ground_tilt() -> float:
	return _tilt


func _physics_process(delta: float) -> void:
	if not ground_tilt_enabled or _player == null:
		return
	var target := 0.0
	var rate := ground_tilt_air_return
	if _player.is_on_floor() and _in_upright_zone(_player.global_position.x):
		rate = ground_tilt_follow
	elif _player.is_on_floor():
		var n := _player.get_floor_normal()
		var limit := deg_to_rad(ground_tilt_max_degrees)
		# 法线 (0,-1) 是平地；往右下倾的坡法线偏右 → 顺时针转。
		target = clampf(atan2(n.x, -n.y), -limit, limit)
		rate = ground_tilt_follow
	_tilt = lerpf(_tilt, target, 1.0 - exp(-rate * delta))
	_apply_tilt()


func _in_upright_zone(x: float) -> bool:
	for zone in ground_tilt_upright_zones:
		if x >= zone.x and x <= zone.y:
			return true
	return false


## 绕脚底中心转。碰撞盒是竖直的方块，在斜面上只有上坡那只角着地，
## 底边中心会悬空 半宽×tan(角)，把画面往下压同样多，脚才贴在坡面上。
func _apply_tilt() -> void:
	rotation = _tilt
	var half_width := 30.5
	position.y = half_width * absf(tan(_tilt)) if ground_tilt_enabled else 0.0


## 关卡切换“整关侧身待机”；正在待机就立刻换过去。
func set_always_chase_idle(enabled: bool) -> void:
	always_chase_idle = enabled
	if _player != null and _base_anim != anim_jump and _base_anim != anim_fall \
			and _base_anim != anim_land:
		_apply_state(_player.get_state())


func _play(base: StringName) -> void:
	if not _has_frames:
		return
	_base_anim = base
	_refresh_sprite()


## 按 _base_anim + 朝向选出真正播放的动画和翻转。
func _refresh_sprite() -> void:
	var frames := _sprite.sprite_frames
	var sided := StringName("%s_%s" % [_base_anim, "left" if _facing < 0 else "right"])
	var anim: StringName
	var flip: bool
	if frames.has_animation(sided):
		anim = sided
		flip = false
	elif frames.has_animation(_base_anim):
		anim = _base_anim
		flip = _facing < 0
	elif _base_anim != anim_idle and frames.has_animation(anim_idle):
		push_warning("PlayerVisual: SpriteFrames 里没有动画 '%s'，退回 idle。" % _base_anim)
		_base_anim = anim_idle
		anim = anim_idle
		flip = _facing < 0
	else:
		return
	_sprite.flip_h = flip
	if _sprite.animation == anim:
		return
	# 半空中转身：同一个动作换左右两套，接着当前帧播，不从头来。
	var same_move := String(_sprite.animation).begins_with(String(_base_anim) + "_")
	var frame := _sprite.frame
	var progress := _sprite.frame_progress
	_sprite.play(anim)
	if same_move and frame < frames.get_frame_count(anim):
		_sprite.set_frame_and_progress(frame, progress)


func _apply_facing(facing: int) -> void:
	_facing = facing
	if _has_frames and _base_anim != &"":
		_refresh_sprite()
	elif _sprite != null:
		_sprite.flip_h = facing < 0
	# 灰盒模式下也翻一下，方便没素材时肉眼确认朝向判定是对的。
	if _graybox is Node2D:
		(_graybox as Node2D).scale.x = -1.0 if facing < 0 else 1.0
