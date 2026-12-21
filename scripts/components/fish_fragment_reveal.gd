extends Node2D
## 鱼群引出箱子碎片（香炉回忆 v2）。导演调 `start()` 之后：
##   （鱼群已经聚在离这里远的地方时，原地再绕一会儿；没聚、丽娘又离得远时，先游到她
##   脚边绕一会儿）再整群领着游回本节点的位置 →
##   所有鱼在本节点的位置绕圈 → 丽娘走近（在走动、左右 `approach_radius` 以内）→
##   鱼群受惊、朝远离她的方向散开，荡开一圈大水纹 → 木板从水下慢慢浮上来 →
##   浮稳后可以按 E 调查（拾取物自带画中画，见 `box_fragment_pickup.gd`）。
##
## 职责边界：只管“鱼、水纹、木板怎么出现”。收下后只转发 `collected`；写 Flag、
## 推进梦奁、显示提示、离开关卡都是关卡 StoryDirector 的事。
##
## 摆放：本节点放在水面上木板浮出来的地方（世界坐标，也就是鱼绕圈的圆心），可以在
## 编辑器里直接拖。拾取物是子节点，原点放在丽娘脚下那条线上（交互检测才够得着），
## 木板的画由本节点挪到圆心处的水里。拾取物和花窗重叠时靠 `interact_priority`
## 高一级先提示木板。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

signal scattered
signal revealed
signal collected(player: Node)

enum State { IDLE, LEADING, GATHERING, SCATTERED, EMERGING, READY, DONE }

@export var fish_school_path: NodePath
@export var ripples_path: NodePath
@export var player_path: NodePath
@export var pickup_path: NodePath = ^"Pickup"

@export_group("Lead")
## 丽娘离圆心比这远（世界 px）时，鱼群先到她脚边、再领她过来；近了就直接在圆心聚。
@export var lead_min_distance: float = 260.0
## 鱼都游到她脚边的圈上之后，再绕多久出发。
@export var lead_hold_seconds: float = 1.6
## 等鱼游到她脚边最多等多久（秒），超时没到齐也开始绕圈计时，免得卡住。
@export var lead_arrive_timeout: float = 5.0
## 领路时圈整体游动的速度（世界 px/s）；比丽娘走得慢，她会跟在后面或走到前面等。
@export var lead_speed: float = 170.0

@export_group("Approach")
## 丽娘左右离圆心多近（世界 px）、并且在走动，鱼群就受惊。要比鱼绕的圈宽。
@export var approach_radius: float = 110.0
## 丽娘横向速度超过这个值（世界 px/s）才算在走动；站着不动不惊鱼。
@export var approach_min_speed: float = 20.0
## 鱼还没全游到圈上时，聚鱼多久之后也允许惊散。
@export var arm_timeout: float = 4.0

@export_group("Emerge")
## 鱼群散开后多久木板开始往上浮。
@export var emerge_delay: float = 0.6
## 木板从水下浮到水面的秒数。
@export var emerge_seconds: float = 2.2
## 起浮时在水下多深（世界 px）。
@export var emerge_depth: float = 18.0
## 水下时的颜色（浮上来渐变成原色，alpha 从这里的值渐到 1）。
@export var underwater_tint: Color = Color(0.55, 0.78, 0.82, 0.0)
## 浮稳后上下轻漂的幅度（世界 px）和一个来回的秒数。
@export var bob_amplitude: float = 2.5
@export var bob_seconds: float = 2.6

@onready var _school: Node2D = get_node_or_null(fish_school_path) as Node2D
@onready var _ripples: Node2D = get_node_or_null(ripples_path) as Node2D
@onready var _player: CharacterBody2D = get_node_or_null(player_path) as CharacterBody2D
@onready var _pickup: Area2D = get_node_or_null(pickup_path) as Area2D
@onready var _visual: Sprite2D = _pickup.get_node_or_null(^"Visual") as Sprite2D if _pickup != null else null

var _state: State = State.IDLE
var _gather_elapsed: float = 0.0
var _lead_elapsed: float = 0.0
var _lead_wait: float = 0.0
var _lead_gliding: bool = false
var _visual_rest: Vector2 = Vector2.ZERO
var _bob_tween: Tween = null


func _ready() -> void:
	set_process(false)
	if _pickup == null:
		push_warning("FishFragmentReveal: 找不到拾取物 '%s'。" % pickup_path)
		return
	_pickup.connect(&"collected", _on_pickup_collected)
	# 木板的画放到圆心处的水里：底边对齐 Visual 原点，所以往下挪半个高度。
	if _visual != null:
		var h := _visual.texture.get_size().y * _visual.scale.y if _visual.texture != null else 0.0
		_visual_rest = _pickup.to_local(global_position) + Vector2(0.0, h * 0.5)
		_visual.position = _visual_rest
	_set_pickup_active(false)
	_pickup.visible = false


## 开始聚鱼。只认第一次。
func start() -> void:
	if _state != State.IDLE:
		return
	_gather_elapsed = 0.0
	_lead_elapsed = 0.0
	_lead_wait = 0.0
	_lead_gliding = false
	# 鱼群已经聚着（导演让它围在最后看的那扇窗下引路）：就从那里领过来，不重新聚。
	var already := _school != null and _school.has_method(&"is_gathering") \
		and bool(_school.call(&"is_gathering"))
	var from_x := INF
	if already:
		from_x = _school.to_global(_school.call(&"get_gather_point")).x
	elif _player != null:
		from_x = _player.global_position.x
	var lead := _school != null and _school.has_method(&"glide_gather_to") and from_x != INF \
		and absf(from_x - global_position.x) > lead_min_distance
	if lead:
		_state = State.LEADING
		if not already:
			_school.call(&"gather_at", _school.to_local(Vector2(_player.global_position.x, global_position.y)))
	else:
		_state = State.GATHERING
		if _school != null and _school.has_method(&"gather_at"):
			_school.call(&"gather_at", _school.to_local(global_position))
	set_process(true)


func get_state() -> State:
	return _state


## 木板浮稳、可以调查了。
func is_ready_to_collect() -> bool:
	return _state == State.READY


func get_pickup() -> Area2D:
	return _pickup


## 鱼群是不是正在领路（先到丽娘脚边、再游回圆心的那一段）。
func is_leading() -> bool:
	return _state == State.LEADING


func _process(delta: float) -> void:
	if _state == State.LEADING:
		_update_lead(delta)
		return
	if _state != State.GATHERING:
		set_process(false)
		return
	_gather_elapsed += delta
	var gathered := _school != null and bool(_school.call(&"is_gathered"))
	if (gathered or _gather_elapsed >= arm_timeout) and _player_approaching():
		_scatter()


func _update_lead(delta: float) -> void:
	if not _lead_gliding:
		# 先等鱼游到她脚边（或超时），到齐了才开始算绕圈的时间。
		_lead_wait += delta
		if bool(_school.call(&"is_gathered")) or _lead_wait >= lead_arrive_timeout:
			_lead_elapsed += delta
		if _lead_elapsed < lead_hold_seconds:
			return
		_lead_gliding = true
		var from := _school.to_global(_school.call(&"get_gather_point"))
		var seconds := from.distance_to(global_position) / maxf(lead_speed, 1.0)
		_school.call(&"glide_gather_to", _school.to_local(global_position), seconds)
		return
	if not bool(_school.call(&"is_gliding")):
		_state = State.GATHERING
		_gather_elapsed = 0.0


func _player_approaching() -> bool:
	if _player == null:
		return false
	return absf(_player.global_position.x - global_position.x) <= approach_radius \
		and absf(_player.velocity.x) >= approach_min_speed


func _scatter() -> void:
	_state = State.SCATTERED
	set_process(false)
	# 先在圆心荡开一圈大的，再让鱼散开（鱼受惊各自也会出水纹，晚了会被挤掉名额）。
	_spawn_ripple(true)
	if _school != null and _school.has_method(&"scatter_from"):
		_school.call(&"scatter_from", _player.global_position)
	scattered.emit()
	if emerge_delay > 0.0:
		await get_tree().create_timer(emerge_delay).timeout
	_emerge()


func _emerge() -> void:
	_state = State.EMERGING
	_pickup.visible = true
	if _visual != null:
		_visual.modulate = underwater_tint
		_visual.position = _visual_rest + Vector2(0.0, emerge_depth)
		var tween := create_tween().set_parallel()
		tween.tween_property(_visual, "modulate", Color.WHITE, emerge_seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(_visual, "position", _visual_rest, emerge_seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		# 快浮出水面时再荡开一圈小的。
		get_tree().create_timer(emerge_seconds * 0.6).timeout.connect(_spawn_ripple.bind(false))
		await tween.finished
	_state = State.READY
	_set_pickup_active(true)
	_start_bob()
	revealed.emit()
	# 丽娘多半已经站在旁边（刚走过来惊散了鱼），碰撞打开时不一定补发 area_entered。
	await get_tree().physics_frame
	await get_tree().physics_frame
	var detector := _player.get_node_or_null(^"InteractionDetector") if _player != null else null
	if detector != null and detector.has_method(&"refresh_overlaps"):
		detector.call(&"refresh_overlaps")


func _on_pickup_collected(player: Node) -> void:
	_stop_bob()
	_state = State.DONE
	collected.emit(player)


func _set_pickup_active(active: bool) -> void:
	_pickup.set_deferred(&"monitoring", active)
	_pickup.set_deferred(&"monitorable", active)
	var shape := _pickup.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if shape != null:
		shape.set_deferred(&"disabled", not active)


func _start_bob() -> void:
	if _visual == null or bob_amplitude <= 0.0 or bob_seconds <= 0.0:
		return
	_stop_bob()
	var half := bob_seconds * 0.5
	_bob_tween = create_tween().set_loops()
	_bob_tween.tween_property(_visual, "position:y", _visual_rest.y - bob_amplitude, half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bob_tween.tween_property(_visual, "position:y", _visual_rest.y + bob_amplitude, half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_bob() -> void:
	if _bob_tween != null and _bob_tween.is_valid():
		_bob_tween.kill()
	_bob_tween = null


func _spawn_ripple(big: bool) -> void:
	if _ripples != null and _ripples.has_method(&"spawn_ripple"):
		_ripples.call(&"spawn_ripple", _ripples.to_local(global_position), big)
