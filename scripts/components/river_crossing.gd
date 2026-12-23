class_name RiverCrossing
extends Node2D
## 断桥渡河（游廊追逐关的陷阱 B，“看破虚妄”面）：廊下一段水面，桥断了。
##
## 规则（用户设定，2026-11-10 修订）：
##   · 平时只看得见水，什么提示都没有；两岸边缘有挡板，玩家走到岸边就停住，
##     不会掉下去；
##   · 神之力激活时：水面上出现可踩的石头，挡板撤掉；神之力一结束这些石头
##     沉下去，站在上面 = 落水 = player_hit；
##   · 歇脚石（中间那块）是固定的石墩，不会因神之力失效而消失：第一次被照见后
##     留下来（`rest_stone_persists`），两侧也有挡板，在它上面收力是安全的；
##   · 只有歇脚石上方的墙上有记号：母亲用木头刻下的印子，神之力下才看得见，
##     告诉玩家“这里可以停”。其余石头上方没有任何记号；
##   · 家丁（group `&"chase_ghost"`）进入河面即 ghost_hit，与显形无关；
##   · settle()：家丁死后河平静下来，石头全部留下、水不再致命。
##
## 节点原点 = 水面正中、两岸**地面线**高度（y = 0 是行走面）。宽度由编排方
## 按“旅行秒 × 玩家速度”下发（set_layout），子节点全部运行时生成。
## 命中后果（重置 / 扣血 / 去重）归编排方，这里只发信号；危险时**每帧**扫
## overlap（与 IllusionHazard 一致，黑幕期间的连发由编排方挡）。
##
## 灰盒视觉占位：刻痕、石头、水都是多边形 / 线段；正式样子归美术。

signal player_hit(player: Player)
signal ghost_hit(ghost: Area2D)
signal revealed_changed(revealed: bool)

## 家丁在河里被命中后的硬直秒数（普通陷阱用 ChaseGhost.stun_duration）。
## 要比普通硬直长：追逐时玩家得在歇脚石上停约 3 秒回能量。
@export_range(0.2, 6.0, 0.1) var ghost_stun_seconds: float = 2.0
## 歇脚石第一次被神之力照见后是否留下。false = 只在神之力下存在
## （那样就没有安全的歇脚处，仅供对比试玩）。
@export var rest_stone_persists: bool = true
@export var show_carving: bool = true
## 墙上刻痕中心的离地高度（px，正数 = 往上）。腰线在地面上方 236，
## 刻痕压在腰线下面、贴近石墩，读起来是“标的就是底下这块”。
@export var carving_height: float = 170.0
## 歇脚处一开始就是实的（不用先被神之力照见）。画在背景里、一眼看得见的歇脚处
## （例如游廊追逐关河中间那根倒下的梁）用这个。
@export var rest_stone_starts_solid: bool = false
## 自定义布局的桩子：玩家从空中落上去时往下沉多深（px），再自己浮回来。0 = 不沉。
@export_range(0.0, 40.0, 1.0, "suffix:px") var post_sink_depth: float = 14.0

const WATER_DEPTH: float = 170.0
const WATER_SURFACE_Y: float = 26.0
## 落水判定区从水面下多深开始（玩家脚底过了这条线才算落水）。
const KILL_TOP_Y: float = 60.0
const STONE_THICKNESS: float = 34.0
const GUARD_WIDTH: float = 12.0
const GUARD_HEIGHT: float = 320.0
## 自定义布局（原点在水面）：落水判定从水面下多深开始；挡板多高。
const CUSTOM_KILL_TOP_Y: float = 24.0
const CUSTOM_GUARD_HEIGHT: float = 640.0
const REVEAL_FADE_IN: float = 0.12
const REVEAL_FADE_OUT: float = 0.3
const POST_FLOAT_AMPLITUDE: float = 2.0
## 踩沉回浮是一根阻尼弹簧：约 0.14 秒沉到底，浮回时略微冒头，约 1 秒内停稳。
const POST_SPRING_FREQUENCY: float = 9.0
const POST_SPRING_DAMPING: float = 0.45
## 离地超过这么久再落上桩子才算“踩”，站着、走动不会反复触发。
const POST_LAND_MIN_AIR_SECONDS: float = 0.05
const STONE_COLOR := Color(0.36, 0.38, 0.42, 1.0)
const STONE_TOP_COLOR := Color(0.5, 0.52, 0.56, 1.0)
## 木头刻痕：比墙面亮的浅木色划痕。
const CARVING_COLOR := Color(0.8, 0.68, 0.5, 1.0)
const WATER_COLOR := Color(0.05, 0.08, 0.13, 1.0)
const WATER_LINE_COLOR := Color(0.25, 0.34, 0.45, 1.0)

var _seg1_w: float = 660.0
var _rest_w: float = 300.0
var _seg2_w: float = 660.0
var _revealed: bool = false
var _rest_solid: bool = false
var _settled: bool = false

var _dream: DreamAffectedComponent = null
var _kill_zone: Area2D = null
var _ghost_zone: Area2D = null
## 0 = 画石一，1 = 歇脚石，2 = 画石二。
var _stones: Array[Node2D] = []
var _floating_posts: Array[AnimatableBody2D] = []
var _post_float_time: float = 0.0
## 每根桩子踩沉的偏移（px，向下为正）和速度，叠加在平时的浮动上。
var _post_sink: PackedFloat32Array = PackedFloat32Array()
var _post_sink_velocity: PackedFloat32Array = PackedFloat32Array()
var _player: Player = null
var _player_air_time: float = 0.0
## 0 = 左岸，1 = 歇脚石左，2 = 歇脚石右，3 = 右岸。
var _guards: Array[StaticBody2D] = []
var _carving: Node2D = null
var _water: Node2D = null
var _fade_tween: Tween = null
## 自定义布局（set_custom_layout）：桩子 / 斜梁由编排方按美术位置下发，
## 不再是三段平石头；画面由编排方挂上来（attach_visual），这里不画灰盒。
var _custom: bool = false
var _custom_left: float = 0.0
var _custom_right: float = 0.0
var _custom_seg1: Array[PackedVector2Array] = []
var _custom_seg2: Array[PackedVector2Array] = []
var _custom_rest: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	_dream = DreamAffectedComponent.new()
	_dream.name = "DreamAffected"
	_dream.effect_type = DreamAffectedComponent.DreamEffectType.VISUAL_REVEAL
	_dream.auto_apply_reveal = false
	add_child(_dream)
	_dream.reveal_changed.connect(_on_reveal_changed)
	_build()
	# 组件的初始 reveal 事件先于这里的 connect，初始状态直接查。
	_revealed = WorldTimeManager.is_slow_time_active()
	if _revealed or rest_stone_starts_solid:
		_rest_solid = true
	_apply_state(false)


func _physics_process(delta: float) -> void:
	_post_float_time += delta
	_detect_post_landing(delta)
	for i: int in _floating_posts.size():
		var phase: float = _post_float_time * TAU / (3.4 + 0.31 * i) + 1.7 * i
		_step_post_sink(i, delta)
		_floating_posts[i].position.y = sin(phase) * POST_FLOAT_AMPLITUDE + _post_sink[i]
	if _settled:
		return
	for body in _kill_zone.get_overlapping_bodies():
		if body is Player:
			player_hit.emit(body)
	for area in _ghost_zone.get_overlapping_areas():
		if area.is_in_group(&"chase_ghost"):
			ghost_hit.emit(area)


# --- 桩子踩沉 -------------------------------------------------------------------

## 要感应谁踩桩子，由编排方下发。
func set_player(player: Player) -> void:
	_player = player
	_player_air_time = 0.0


func _detect_post_landing(delta: float) -> void:
	if _player == null or _floating_posts.is_empty():
		return
	if not _player.is_on_floor():
		_player_air_time += delta
		return
	var landed := _player_air_time >= POST_LAND_MIN_AIR_SECONDS
	_player_air_time = 0.0
	if not landed:
		return
	for i in _player.get_slide_collision_count():
		var hit := _player.get_slide_collision(i)
		var index := _floating_posts.find(hit.get_collider() as AnimatableBody2D)
		if index >= 0 and hit.get_normal().y < -0.5:
			_press_post(index)
			return


## 给弹簧一个向下的初速度，大小正好让它从静止沉到 post_sink_depth。
func _press_post(index: int) -> void:
	var root := sqrt(1.0 - POST_SPRING_DAMPING * POST_SPRING_DAMPING)
	var peak := exp(-POST_SPRING_DAMPING / root * acos(POST_SPRING_DAMPING))
	_post_sink_velocity[index] = post_sink_depth * POST_SPRING_FREQUENCY / peak


func _step_post_sink(index: int, delta: float) -> void:
	var acceleration := (-POST_SPRING_FREQUENCY * POST_SPRING_FREQUENCY * _post_sink[index]
		- 2.0 * POST_SPRING_DAMPING * POST_SPRING_FREQUENCY * _post_sink_velocity[index])
	_post_sink_velocity[index] += acceleration * delta
	_post_sink[index] += _post_sink_velocity[index] * delta


func _reset_post_sink() -> void:
	_post_sink.resize(_floating_posts.size())
	_post_sink.fill(0.0)
	_post_sink_velocity.resize(_floating_posts.size())
	_post_sink_velocity.fill(0.0)
	_player_air_time = 0.0


# --- 编排方 API ----------------------------------------------------------------

## 三段宽度（px）：画石一、歇脚石、画石二。水面总宽 = 三者之和。
func set_layout(seg1_width: float, rest_width: float, seg2_width: float) -> void:
	_seg1_w = maxf(seg1_width, 20.0)
	_rest_w = maxf(rest_width, 20.0)
	_seg2_w = maxf(seg2_width, 20.0)
	if is_node_ready():
		_build()
		_apply_state(false)


## 自定义布局（本地坐标，原点 = 水面高度）：left / right 是两岸边缘；
## seg1 / seg2 是两组只在神之力下浮出的桩子，每根给上沿折线（左 → 右），
## 碰撞从上沿一直到水下（桩身也挡人）；
## rest_top 是歇脚处行走面的折线（左 → 右）。桩子之间留缝，要跳。
func set_custom_layout(left: float, right: float, seg1: Array[PackedVector2Array],
		rest_top: PackedVector2Array, seg2: Array[PackedVector2Array]) -> void:
	_custom = true
	_custom_left = left
	_custom_right = right
	_custom_seg1 = seg1
	_custom_seg2 = seg2
	_custom_rest = rest_top
	if is_node_ready():
		_build()
		_rest_solid = _revealed or rest_stone_starts_solid or _rest_solid
		_apply_state(false)


## 把美术挂到某组桩子上（0 = 第一组，1 = 歇脚处，2 = 第二组），跟着它一起
## 浮出 / 沉下（淡入淡出）。
func attach_visual(group: int, visual: CanvasItem, post_index: int = -1) -> void:
	var parent: Node2D = _stones[group]
	if post_index >= 0:
		parent = parent.get_child(post_index) as AnimatableBody2D
	parent.add_child(visual)


func get_span() -> float:
	if _custom:
		return _custom_right - _custom_left
	return _seg1_w + _rest_w + _seg2_w


## 歇脚石在本地 x 上的范围（x = 左缘，y = 右缘）。
func get_rest_range() -> Vector2:
	if _custom:
		return Vector2(_custom_rest[0].x, _custom_rest[_custom_rest.size() - 1].x)
	var left := -get_span() * 0.5 + _seg1_w
	return Vector2(left, left + _rest_w)


## 黑幕全复位：回到“没人来过”的样子（歇脚石沉回去、河重新致命）。
## 复位前编排方应已调 WorldTimeManager.reset_state()，此时必然未显形。
func reset_trap() -> void:
	_settled = false
	_reset_post_sink()
	_revealed = WorldTimeManager.is_slow_time_active()
	_rest_solid = _revealed or rest_stone_starts_solid
	_apply_state(false)


## 家丁死后：河平静下来，石头全部留下、挡板撤掉、水不再致命，玩家不会被困。
func settle() -> void:
	_settled = true
	_rest_solid = true
	_apply_state(true)


func is_revealed() -> bool:
	return _revealed


func is_settled() -> bool:
	return _settled


## 现在能不能踩着画石过河（神之力激活中，或河已平静）。
func is_crossable() -> bool:
	return _revealed or _settled


func is_rest_stone_solid() -> bool:
	return _rest_solid


func is_lethal_to_player() -> bool:
	return not _settled


## 歇脚石上方的刻痕现在看不看得见（神之力下，或河已平静时淡淡留着）。
func is_carving_visible() -> bool:
	return _carving != null and _carving.modulate.a > 0.01


## 刻痕在本地坐标里的中心（测试 / 摆放美术用）。
func get_carving_position() -> Vector2:
	var rest := get_rest_range()
	if _custom:
		var mid := (_custom_rest[0] + _custom_rest[_custom_rest.size() - 1]) * 0.5
		return Vector2(mid.x, mid.y - carving_height)
	return Vector2((rest.x + rest.y) * 0.5, -carving_height)


# --- 内部 ---------------------------------------------------------------------

func _on_reveal_changed(revealed: bool) -> void:
	if _settled:
		return
	_revealed = revealed
	if revealed:
		_rest_solid = true
	elif not rest_stone_persists:
		_rest_solid = false
	_apply_state(true)
	revealed_changed.emit(revealed)


## 碰撞立刻切换（所见即判定）；视觉做一个很短的淡入/沉下。
func _apply_state(animate: bool) -> void:
	var crossable := is_crossable()
	_set_post_group_enabled(_stones[0], crossable)
	_set_post_group_enabled(_stones[2], crossable)
	_set_body_enabled(_stones[1], _rest_solid)
	# 岸边挡板：过不去的时候挡住；歇脚石两侧只在它立着、画石不在时挡。
	_set_body_enabled(_guards[0], not crossable)
	_set_body_enabled(_guards[3], not crossable)
	_set_body_enabled(_guards[1], _rest_solid and not crossable)
	_set_body_enabled(_guards[2], _rest_solid and not crossable)
	_kill_zone.monitoring = not _settled
	_ghost_zone.monitoring = not _settled

	var stone_alpha := 1.0 if crossable else 0.0
	var rest_alpha := 1.0 if _rest_solid else 0.0
	var carving_alpha := 1.0 if _revealed else (0.35 if _settled else 0.0)
	if _fade_tween != null:
		_fade_tween.kill()
		_fade_tween = null
	if not animate:
		_stones[0].modulate.a = stone_alpha
		_stones[2].modulate.a = stone_alpha
		_stones[1].modulate.a = rest_alpha
		if _carving != null:
			_carving.modulate.a = carving_alpha
		return
	var seconds := REVEAL_FADE_IN if crossable else REVEAL_FADE_OUT
	_fade_tween = create_tween().set_parallel(true)
	_fade_tween.tween_property(_stones[0], "modulate:a", stone_alpha, seconds)
	_fade_tween.tween_property(_stones[2], "modulate:a", stone_alpha, seconds)
	_fade_tween.tween_property(_stones[1], "modulate:a", rest_alpha, seconds)
	if _carving != null:
		_fade_tween.tween_property(_carving, "modulate:a", carving_alpha, seconds)


func _set_post_group_enabled(group: Node2D, enabled: bool) -> void:
	if not _custom:
		_set_body_enabled(group, enabled)
		return
	for post: Node in group.get_children():
		if post is AnimatableBody2D:
			_set_body_enabled(post, enabled)


func _set_body_enabled(body: Node2D, enabled: bool) -> void:
	for child in body.get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred("disabled", not enabled)


func _build() -> void:
	for child in get_children():
		if child != _dream:
			child.free()
	_stones.clear()
	_floating_posts.clear()
	_guards.clear()
	if _custom:
		_build_custom()
		return
	var span := get_span()
	var left := -span * 0.5
	var rest := get_rest_range()

	_water = Node2D.new()
	_water.name = "Water"
	add_child(_water)
	_water.add_child(_poly(PackedVector2Array([
		Vector2(left, WATER_SURFACE_Y), Vector2(-left, WATER_SURFACE_Y),
		Vector2(-left, WATER_SURFACE_Y + WATER_DEPTH), Vector2(left, WATER_SURFACE_Y + WATER_DEPTH),
	]), WATER_COLOR))
	_water.add_child(_poly(PackedVector2Array([
		Vector2(left, WATER_SURFACE_Y), Vector2(-left, WATER_SURFACE_Y),
		Vector2(-left, WATER_SURFACE_Y + 4.0), Vector2(left, WATER_SURFACE_Y + 4.0),
	]), WATER_LINE_COLOR))

	_kill_zone = _area("KillZone", Rect2(left, KILL_TOP_Y, span, 260.0))
	_ghost_zone = _area("GhostZone", Rect2(left, -220.0, span, 220.0))

	_stones.append(_stone("FleetingStones1", left, left + _seg1_w))
	_stones.append(_stone("RestStone", rest.x, rest.y))
	_stones.append(_stone("FleetingStones2", rest.y, -left))

	# 挡板都立在水面一侧，紧贴岸 / 歇脚石边缘。
	_guards.append(_guard("GuardLeftBank", left + GUARD_WIDTH * 0.5))
	_guards.append(_guard("GuardRestLeft", rest.x - GUARD_WIDTH * 0.5))
	_guards.append(_guard("GuardRestRight", rest.y + GUARD_WIDTH * 0.5))
	_guards.append(_guard("GuardRightBank", -left - GUARD_WIDTH * 0.5))

	_build_carving()


func _build_custom() -> void:
	var left := _custom_left
	var right := _custom_right
	var span := right - left
	_water = Node2D.new() # 水面是美术（近景层），这里不画
	_water.name = "Water"
	add_child(_water)
	_kill_zone = _area("KillZone", Rect2(left, CUSTOM_KILL_TOP_Y, span, 260.0))
	_ghost_zone = _area("GhostZone", Rect2(left, -220.0, span, 220.0))
	_stones.append(_posts("FleetingPosts1", _custom_seg1))
	_stones.append(_rest_beam("RestBeam", _custom_rest))
	_stones.append(_posts("FleetingPosts2", _custom_seg2))
	_reset_post_sink()
	var rest := get_rest_range()
	_guards.append(_tall_guard("GuardLeftBank", left + GUARD_WIDTH * 0.5))
	_guards.append(_tall_guard("GuardRestLeft", rest.x - GUARD_WIDTH * 0.5))
	_guards.append(_tall_guard("GuardRestRight", rest.y + GUARD_WIDTH * 0.5))
	_guards.append(_tall_guard("GuardRightBank", right - GUARD_WIDTH * 0.5))
	_build_carving()


## 一组桩子共用淡入淡出；每根桩子的美术和碰撞一起浮动。
func _posts(node_name: String, tops: Array[PackedVector2Array]) -> Node2D:
	var group := Node2D.new()
	group.name = node_name
	for top in tops:
		var body := AnimatableBody2D.new()
		var shape := CollisionPolygon2D.new()
		var poly := PackedVector2Array(top)
		poly.append(Vector2(top[top.size() - 1].x, CUSTOM_KILL_TOP_Y))
		poly.append(Vector2(top[0].x, CUSTOM_KILL_TOP_Y))
		shape.polygon = poly
		body.add_child(shape)
		group.add_child(body)
		_floating_posts.append(body)
	add_child(group)
	return group


## 歇脚的斜梁：沿行走面折线往下一条薄带。
func _rest_beam(node_name: String, top: PackedVector2Array) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = node_name
	var shape := CollisionPolygon2D.new()
	var poly := PackedVector2Array(top)
	for i in range(top.size() - 1, -1, -1):
		poly.append(top[i] + Vector2(0.0, STONE_THICKNESS))
	shape.polygon = poly
	body.add_child(shape)
	add_child(body)
	return body


## 自定义布局的挡板：岸和斜梁高低不一，挡板从水面下一直立到很高。
func _tall_guard(node_name: String, x: float) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = node_name
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(GUARD_WIDTH, CUSTOM_GUARD_HEIGHT)
	shape.shape = box
	shape.position = Vector2(x, CUSTOM_KILL_TOP_Y - CUSTOM_GUARD_HEIGHT * 0.5)
	body.add_child(shape)
	add_child(body)
	return body


func _poly(points: PackedVector2Array, color: Color) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = points
	p.color = color
	return p


func _area(node_name: String, rect: Rect2) -> Area2D:
	var area := Area2D.new()
	area.name = node_name
	area.monitorable = false
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	shape.position = rect.get_center()
	area.add_child(shape)
	add_child(area)
	return area


## 一段可踩的石头：碰撞是一整条（不能跳，石缝会卡脚），视觉是一排卵石。
func _stone(node_name: String, from_x: float, to_x: float) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = node_name
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(to_x - from_x, STONE_THICKNESS)
	shape.shape = box
	shape.position = Vector2((from_x + to_x) * 0.5, STONE_THICKNESS * 0.5)
	body.add_child(shape)
	var count := maxi(1, roundi((to_x - from_x) / 110.0))
	var step := (to_x - from_x) / float(count)
	for i in count:
		var cx := from_x + step * (float(i) + 0.5)
		var rx := step * 0.56
		body.add_child(_poly(_ellipse(Vector2(cx, 14.0), rx, 20.0, 14), STONE_COLOR))
		body.add_child(_poly(_ellipse(Vector2(cx, 4.0), rx * 0.82, 7.0, 12), STONE_TOP_COLOR))
	add_child(body)
	return body


func _guard(node_name: String, x: float) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = node_name
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(GUARD_WIDTH, GUARD_HEIGHT)
	shape.shape = box
	shape.position = Vector2(x, -GUARD_HEIGHT * 0.5)
	body.add_child(shape)
	add_child(body)
	return body


## 歇脚石上方墙上的刻痕：母亲用木头刻下的一块石头的轮廓，外加几道
## 横划。轮廓由一段段带抖动的短划组成（像刻出来的，不是画出来的）；
## 抖动用固定种子，每次生成都一样。
func _build_carving() -> void:
	if not show_carving:
		_carving = null
		return
	_carving = Node2D.new()
	_carving.name = "WallCarving"
	add_child(_carving)
	var c := get_carving_position()
	var rng := RandomNumberGenerator.new()
	rng.seed = 22
	const RX := 58.0
	const RY := 34.0
	const STROKES := 9
	for i in STROKES:
		var a0 := TAU * float(i) / float(STROKES) + rng.randf_range(-0.08, 0.08)
		var a1 := TAU * float(i + 1) / float(STROKES) + rng.randf_range(0.0, 0.12)
		var stroke := PackedVector2Array()
		for k in 4:
			var a := lerpf(a0, a1, float(k) / 3.0)
			var wobble := rng.randf_range(-3.0, 3.0)
			stroke.append(c + Vector2(cos(a) * (RX + wobble), sin(a) * (RY + wobble)))
		_carving.add_child(_scratch(stroke, rng.randf_range(2.0, 3.2)))
	# 石面上几道横划，表示这是“实的”。
	for k in 3:
		var y := c.y - 10.0 + 11.0 * float(k)
		var half := RX * (0.55 - 0.12 * absf(float(k) - 1.0))
		_carving.add_child(_scratch(PackedVector2Array([
			Vector2(c.x - half, y + rng.randf_range(-2.0, 2.0)),
			Vector2(c.x + half, y + rng.randf_range(-2.0, 2.0)),
		]), 2.0))


func _scratch(points: PackedVector2Array, width: float) -> Line2D:
	var line := Line2D.new()
	line.points = points
	line.width = width
	line.default_color = CARVING_COLOR
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	return line


func _ellipse(center: Vector2, rx: float, ry: float, points: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points:
		var a := TAU * float(i) / float(points)
		out.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return out
