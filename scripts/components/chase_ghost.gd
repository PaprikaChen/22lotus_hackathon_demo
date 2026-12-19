class_name ChaseGhost
extends Area2D
## 追击鬼魂（白盒验证阶段的家丁）：只做"朝目标直线追击 + 受陷阱命中 + 抓到玩家"。
##
## 职责边界：
##  - 它不知道"哪些命中算数"（去重归编排方：白盒房脚本 / 将来的 StoryDirector），
##    只管 HP、硬直与死亡；
##  - 它不知道被抓之后发生什么：抓到只发 `caught_player`，后果由编排方决定；
##  - 做成 Area2D 而不是 CharacterBody2D：鬼魂穿墙漂浮、不需要物理滑动，
##    也从根上避开 `body is CharacterBody2D` 把它误判成玩家的问题。
##
## 速度是**相对玩家 move_speed 的比例**（speed_ratio），不是绝对值——
## 当前 player.tscn 的 move_speed 是临时 5 倍测试值，绝对值一调回去就失衡。
## 时间接入：子节点 `DreamAffected`（DreamAffectedComponent，TIME_SCALE），
## 追击、冒出、硬直的计时都吃 scaled delta——玩家开神之力时鬼魂同步变慢。
## 自动加入 group `&"chase_ghost"`，陷阱靠这个 group 识别它。
##
## 表现子节点 `Visual` 可选地提供（鸭子类型，家丁 boss 骨骼就有）：
##  - `get_hand_hit_points()` + `hand_hit_radius`：每帧在这些世界坐标放圆形碰撞，
##    手部命中跟着骨骼动画走；身体碰撞仍由场景里的 CollisionShape/Polygon 子节点定。
##  - `get_surge()`（0..1）：`crawl_sync` > 0 时追击速度跟着它一涌一停，平均速度不变。
## 原画朝左（-x）；往右追时 Visual 和身体碰撞一起水平镜像。

signal emerged ## 冒出前摇结束，进入追击
signal caught_player(player: Player)
signal hit_taken(remaining_hp: int) ## 被陷阱打伤但未死
signal died

enum GhostState { DORMANT, EMERGING, CHASING, STUNNED, DEAD }

## 直线速度 = speed_ratio × 目标玩家的 move_speed。>1 表示纯跑必被追上。
@export_range(0.5, 2.0, 0.01) var speed_ratio: float = 1.08
## 激活到开始追击的前摇秒数（玩家的起跑头程）。
@export_range(0.0, 3.0, 0.05) var emerge_duration: float = 0.8
## 被陷阱命中后的硬直秒数（硬直计时也吃减速，实际可被神之力拉长）。
@export_range(0.2, 5.0, 0.05) var stun_duration: float = 1.2
@export_range(1, 5) var max_hp: int = 2
## 追击速度跟 Visual 涌动同步的程度：0 = 匀速，1 = 停顿时完全停住。
## 速度乘以 lerp(1, 2×surge, crawl_sync)，surge 是余弦起伏，平均速度不变。
@export_range(0.0, 1.0) var crawl_sync: float = 0.0
## 掉头的死区（px）：目标在身后这么远以内不转身，免得贴身时来回翻。
@export var turn_deadzone: float = 40.0

const STUN_TINT := Color(1.0, 0.55, 0.55, 1.0)
const DEATH_FADE_SECONDS: float = 0.6

var _player: Player = null
var _state: GhostState = GhostState.DORMANT
var _hp: int = 2
var _state_timer: float = 0.0
var _already_visible: bool = false
var _home_position: Vector2 = Vector2.ZERO
var _fade_tween: Tween = null
## 可选：地面高度函数 (x: float) -> float。设了就让鬼魂贴着起伏的地面飘，
## 没设就保持原来的固定 y。由关卡下发（地形归关卡，不归鬼魂）。
var _ground_y: Callable = Callable()
## 手部碰撞（Visual 提供 get_hand_hit_points 时才有）。
var _hand_shapes: Array[CollisionShape2D] = []
## 1 = 原画朝向（朝左），-1 = 镜像朝右。
var _facing: float = 1.0

@onready var _dream: DreamAffectedComponent = get_node_or_null("DreamAffected")
## 表现子节点可选：没有也不影响逻辑（组件保持通用）。
@onready var _visual: Node2D = get_node_or_null("Visual")


func _ready() -> void:
	add_to_group(&"chase_ghost")
	_home_position = global_position
	_hp = max_hp
	visible = false
	_build_hand_shapes()


func _physics_process(delta: float) -> void:
	var scaled := _dream.get_scaled_delta(delta) if _dream != null else delta
	match _state:
		GhostState.EMERGING:
			_state_timer -= scaled
			if _visual != null and not _already_visible:
				# 前摇期间渐显 + 轻抖（计时吃减速，开神之力会拉长这段）。
				_visual.modulate.a = clampf(
					1.0 - _state_timer / maxf(emerge_duration, 0.001), 0.15, 1.0)
				_visual.position.x = randf_range(-2.0, 2.0)
			if _state_timer <= 0.0:
				_state = GhostState.CHASING
				_restore_visual()
				emerged.emit()
		GhostState.STUNNED:
			_state_timer -= scaled
			if _visual != null:
				# 硬直抽搐 + 泛红。
				_visual.position = Vector2(randf_range(-4.0, 4.0), randf_range(-3.0, 3.0))
				_visual.modulate = STUN_TINT
			if _state_timer <= 0.0:
				_state = GhostState.CHASING
				_restore_visual()
		GhostState.CHASING:
			_chase(scaled)
		_:
			pass
	# 位移和转向都更新完再读骨骼。转身那一帧手掌不会留在旧的一边。
	_update_hand_shapes()


func _chase(scaled_delta: float) -> void:
	if _player == null:
		return
	var dx := _player.global_position.x - global_position.x
	if absf(dx) > turn_deadzone:
		_set_facing(-signf(dx))
	var step := signf(dx) * speed_ratio * _player.move_speed * scaled_delta
	if crawl_sync > 0.0 and _visual != null and _visual.has_method(&"get_surge"):
		step *= lerpf(1.0, 2.0 * float(_visual.call(&"get_surge")), crawl_sync)
	if absf(step) >= absf(dx):
		global_position.x = _player.global_position.x
	else:
		global_position.x += step
	_follow_ground()
	# 每帧扫 overlap 而不是只靠 body_entered：被编排方瞬移到玩家身上也要能抓到。
	for body in get_overlapping_bodies():
		if body is Player:
			caught_player.emit(body)
			return


# --- 编排方 API ----------------------------------------------------------------

func set_player(player: Player) -> void:
	_player = player


## 让鬼魂沿 x 移动时 y 跟着地面走。传空 Callable 恢复固定 y。
func set_ground_height_provider(provider: Callable) -> void:
	_ground_y = provider
	_follow_ground()


## 设定"家"（复位回去的位置），并立刻站过去。布局由房间脚本在运行时计算，
## 所以不能依赖 _ready 时记下的场景初始坐标。
func set_home_position(position_in: Vector2) -> void:
	_home_position = position_in
	if _state == GhostState.DORMANT:
		global_position = position_in


## DORMANT → EMERGING →（emerge_duration 后）→ CHASING。非蛰伏状态下无效。
## 已在过场里现身时仍保留起跑时间，不再重复从透明渐显。
func activate(already_visible: bool = false) -> void:
	if _state != GhostState.DORMANT:
		return
	_state = GhostState.EMERGING
	_state_timer = emerge_duration
	_already_visible = already_visible
	if _visual != null and not already_visible:
		_visual.modulate.a = 0.15
	visible = true


## 被陷阱命中一次：扣 1 HP。>0 → 硬直；=0 → 死亡。
## 调用方（编排）负责"同一陷阱只计一次"的去重，这里来一次扣一次。
## stun_seconds < 0 用 stun_duration；陷阱可以给自己的硬直时长（如河里更久）。
func take_trap_hit(stun_seconds: float = -1.0) -> void:
	if _state == GhostState.DEAD or _state == GhostState.DORMANT:
		return
	_hp -= 1
	if _hp <= 0:
		_state = GhostState.DEAD
		died.emit()
		# 消散淡出（真实时间）。状态与 died 时机不变，纯表现延后。
		_fade_tween = create_tween()
		_fade_tween.tween_property(self, "modulate:a", 0.0, DEATH_FADE_SECONDS)
		_fade_tween.tween_callback(func() -> void: visible = false)
	else:
		_state = GhostState.STUNNED
		_state_timer = stun_seconds if stun_seconds >= 0.0 else stun_duration
		hit_taken.emit(_hp)


## 回"家"、回蛰伏、回满血。黑幕全复位时由编排方调用。
func reset_ghost() -> void:
	if _fade_tween != null:
		_fade_tween.kill()
		_fade_tween = null
	global_position = _home_position
	_follow_ground()
	_state = GhostState.DORMANT
	_hp = max_hp
	_state_timer = 0.0
	modulate.a = 1.0
	_set_facing(1.0)
	_restore_visual()
	visible = false


func _build_hand_shapes() -> void:
	if _visual == null or not _visual.has_method(&"get_hand_hit_points"):
		return
	var points: PackedVector2Array = _visual.call(&"get_hand_hit_points")
	var radius: float = float(_visual.get(&"hand_hit_radius")) if &"hand_hit_radius" in _visual else 14.0
	for i in points.size():
		var circle := CircleShape2D.new()
		circle.radius = radius
		var shape := CollisionShape2D.new()
		shape.name = "HandShape%02d" % i
		shape.shape = circle
		add_child(shape, false, Node.INTERNAL_MODE_BACK)
		_hand_shapes.append(shape)
	_update_hand_shapes()


func _update_hand_shapes() -> void:
	if _hand_shapes.is_empty():
		return
	var points: PackedVector2Array = _visual.call(&"get_hand_hit_points")
	for i in mini(points.size(), _hand_shapes.size()):
		_hand_shapes[i].global_position = points[i]


## 朝向：1 = 原画（朝左），-1 = 镜像。Visual 和身体碰撞一起翻；手部点是世界坐标，自动跟上。
func _set_facing(dir: float) -> void:
	if dir == 0.0 or dir == _facing:
		return
	_facing = dir
	if _visual != null:
		_visual.scale.x = absf(_visual.scale.x) * dir
	for child in get_children():
		if child is CollisionPolygon2D or child is CollisionShape2D:
			(child as Node2D).scale.x = absf((child as Node2D).scale.x) * dir


func get_facing() -> float:
	return _facing


func _follow_ground() -> void:
	if _ground_y.is_valid():
		global_position.y = float(_ground_y.call(global_position.x))


func _restore_visual() -> void:
	if _visual == null:
		return
	_visual.position = Vector2.ZERO
	_visual.modulate = Color.WHITE


# --- 状态查询（HUD / 测试用；不暴露枚举，避开 headless 全局类名扫描问题）-----------

func get_hp() -> int:
	return _hp


func get_state_name() -> String:
	return GhostState.keys()[_state]


func is_dormant() -> bool:
	return _state == GhostState.DORMANT


func is_chasing() -> bool:
	return _state == GhostState.CHASING


func is_stunned() -> bool:
	return _state == GhostState.STUNNED


func is_dead() -> bool:
	return _state == GhostState.DEAD
