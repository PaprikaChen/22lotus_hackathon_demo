extends Node2D
## 池塘小鱼：子节点里的每个 Sprite2D 是一条鱼。松散成群地游，带随机性；
## 丽娘走动时离她很近的鱼会受惊，掉头往远离她的方向冲一下，再慢下来。
##
## 职责边界：只动子节点的位置 / 转角 / 横向缩放。不碰撞、不写剧情，也不接
## DreamGap（纯氛围表现，和 FloatingVisual、FlowerRig 一样用真实时间）。
##
## 坐标都在本节点的本地空间（香炉回忆地图里就是 PSD 画布像素）；只有受惊范围
## （左右 startle_radius、往下 startle_depth 的方框）按世界像素算，和丽娘的脚底
## 位置直接比。丽娘站在水面上，所以只有贴近水面的鱼会被惊到，深水里的鱼哪怕
## 正好在她脚下也照常游。
##
## 美术朝向：每条鱼的 metadata `art_heading_deg` 是贴图里鱼头指向的角度
## （0 = 朝右，负数偏上）。鱼是侧面画的（背鳍在上），往左游时水平翻面而不是
## 转 180°；翻面用 scale.x 从 1 经 0 过渡到 -1，看起来像鱼在掉头。
## 鱼的 Sprite2D 要 `centered = true`，转动才绕鱼身中心。
##
## 聚鱼（导演调）：`gather_at()` 让所有鱼游到一个点、绕着它打转（水面带很扁，
## 所以绕的是一个扁椭圆，侧面看就是来回穿梭）；聚着时丽娘走近不会单条受惊，
## 由导演判断时机调 `scatter_from()`，整群一起朝远离那个点的方向炸开，之后照常游。
## `glide_gather_to()` 让整个圈平移到别处（引路 / 领路）；`release()` 不惊扰地散开。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

signal fish_startled(fish: Node2D)
## 聚鱼后所有鱼第一次都游到了圈上。
signal gathered

## 丽娘（CharacterBody2D）。留空则只游不受惊。
@export var player_path: NodePath
## 鱼能游的范围（本地坐标）。
@export var swim_rect: Rect2 = Rect2(120.0, 990.0, 2700.0, 250.0)

@export_group("Cruise")
## 平时游速范围（本地 px/s）。
@export var cruise_speed: Vector2 = Vector2(22.0, 55.0)
## 平时最大转向速度（度/秒）。
@export var turn_rate_degrees: float = 70.0
## 每隔多少秒（随机范围）换一次想去的方向。
@export var wander_interval: Vector2 = Vector2(1.2, 3.5)
## 换方向时最多偏转多少度。
@export var wander_degrees: float = 65.0
## 换方向时干脆掉头的概率。
@export_range(0.0, 1.0, 0.01) var reverse_chance: float = 0.08
## 换方向时停下来歇一会儿的概率。
@export_range(0.0, 1.0, 0.01) var pause_chance: float = 0.15
## 鱼头离水平方向最多偏多少度（水面带很窄，不让鱼竖着游）。
@export var max_pitch_degrees: float = 32.0
## 向鱼群中心靠拢的力度，0 = 各游各的。
@export_range(0.0, 2.0, 0.01) var cohesion: float = 0.25
## 离鱼群中心多远才开始往回靠（本地 px）。
@export var cohesion_distance: float = 260.0
## 两条鱼小于这个距离就互相让开（本地 px）。
@export var separation_distance: float = 70.0
## 离边界多近开始往回拐（本地 px）。
@export var edge_margin: float = 90.0

@export_group("Startle")
## 丽娘脚底左右多近（世界 px）的鱼会受惊。
@export var startle_radius: float = 120.0
## 离丽娘脚底（= 水面）竖直方向多近（世界 px）的鱼才会受惊。超过这个深度的鱼
## 不管左右多近都不受惊——只有靠近水面的鱼才觉察得到岸上的脚步。
## 香炉回忆里鱼游在脚底下 12–137 px 的水带里，60 ≈ 上面四成。
@export var startle_depth: float = 60.0
## 丽娘横向速度超过这个值（世界 px/s）才算在走动。
@export var startle_min_player_speed: float = 20.0
## 受惊瞬间的冲刺速度（本地 px/s），之后慢慢回落。
@export var startle_speed: float = 320.0
@export var startle_turn_rate_degrees: float = 600.0
## 冲刺持续秒数。
@export var startle_seconds: float = 0.9
## 受惊后多久内不会再次受惊。
@export var startle_cooldown: float = 1.4

@export_group("Gather")
## 绕圈的扁椭圆半径（本地 px：横、竖）。
@export var gather_radius: Vector2 = Vector2(110.0, 30.0)
## 绕圈角速度（弧度/秒）。
@export var gather_orbit_speed: float = 0.9
## 往聚点赶路时的最高游速（本地 px/s）。
@export var gather_speed: float = 170.0
## 离得远的鱼最多花几秒赶到圈上（按开始聚时的距离给每条鱼提速；近的照常游）。
@export var gather_max_seconds: float = 5.0
## 聚鱼时的最大转向速度（度/秒），比平时快，才跟得上圈。
@export var gather_turn_rate_degrees: float = 260.0
## 离自己在圈上的位置多近算“到了”（本地 px）。
@export var gather_arrive_distance: float = 45.0

@export_group("Look")
## 摆尾幅度（度）。
@export var tail_wiggle_degrees: float = 4.0
## 掉头翻面的快慢（每秒 scale.x 变化量）。
@export var flip_speed: float = 7.0
## 翻面过程中最窄压到原宽的多少。
@export_range(0.05, 1.0, 0.01) var min_flip_width: float = 0.3
## 随机种子；0 = 每次不同。
@export var random_seed: int = 0


class Fish:
	var node: Node2D
	var art_heading: float = 0.0
	var base_scale: Vector2 = Vector2.ONE
	var heading: float = 0.0
	var target_heading: float = 0.0
	var speed: float = 0.0
	var target_speed: float = 0.0
	var wander_timer: float = 0.0
	var startle_timer: float = 0.0
	var cooldown: float = 0.0
	var facing: float = 1.0
	var face_value: float = 1.0
	var wiggle_time: float = 0.0
	## 聚鱼时在圈上的相位和绕行方向（±1）。
	var orbit_phase: float = 0.0
	var orbit_dir: float = 1.0
	var orbit_scale: Vector2 = Vector2.ONE
	var gather_speed_cap: float = 0.0


var _fish: Array[Fish] = []
var _player: CharacterBody2D = null
var _rng := RandomNumberGenerator.new()
var _gathering: bool = false
var _gather_point: Vector2 = Vector2.ZERO
var _gather_time: float = 0.0
var _gathered_emitted: bool = false
## 整个圈平移（领路）：从哪到哪、用多久、走了多久、平均速度（本地 px/s）。
var _glide_from: Vector2 = Vector2.ZERO
var _glide_to: Vector2 = Vector2.ZERO
var _glide_seconds: float = 0.0
var _glide_elapsed: float = 0.0
var _glide_speed: float = 0.0


func _ready() -> void:
	if random_seed != 0:
		_rng.seed = random_seed
	else:
		_rng.randomize()
	_player = get_node_or_null(player_path) as CharacterBody2D
	for child in get_children():
		var sprite := child as Node2D
		if sprite == null:
			continue
		var f := Fish.new()
		f.node = sprite
		f.art_heading = deg_to_rad(float(sprite.get_meta(&"art_heading_deg", 0.0)))
		f.base_scale = Vector2(absf(sprite.scale.x), sprite.scale.y)
		# 开场和 PSD 一模一样：沿画好的朝向游。
		f.heading = f.art_heading
		f.target_heading = f.art_heading
		f.speed = _rng.randf_range(cruise_speed.x, cruise_speed.y)
		f.target_speed = f.speed
		f.wander_timer = _rng.randf_range(wander_interval.x, wander_interval.y)
		f.wiggle_time = _rng.randf() * 10.0
		_fish.append(f)


func _process(delta: float) -> void:
	if _fish.is_empty() or delta <= 0.0:
		return
	if _gathering:
		_gather_time += delta
		var gliding := is_gliding()
		if gliding:
			_glide_elapsed += delta
			_gather_point = _glide_from.lerp(_glide_to,
				smoothstep(0.0, 1.0, clampf(_glide_elapsed / _glide_seconds, 0.0, 1.0)))
		var all_arrived := true
		for f in _fish:
			if not _update_gather_fish(f, delta):
				all_arrived = false
		if all_arrived and not gliding and not _gathered_emitted:
			_gathered_emitted = true
			gathered.emit()
		return
	var centroid := Vector2.ZERO
	for f in _fish:
		centroid += f.node.position
	centroid /= float(_fish.size())
	var player_moving := _player != null and absf(_player.velocity.x) >= startle_min_player_speed
	for f in _fish:
		_update_fish(f, delta, centroid, player_moving)


# --- Public (tests / directors) -----------------------------------------------

func get_fish_nodes() -> Array[Node2D]:
	var out: Array[Node2D] = []
	for f in _fish:
		out.append(f.node)
	return out


## 这条鱼当前的游动方向（弧度，本地空间）。
func get_heading(fish: Node2D) -> float:
	for f in _fish:
		if f.node == fish:
			return f.heading
	return 0.0


func is_startled(fish: Node2D) -> bool:
	for f in _fish:
		if f.node == fish:
			return f.startle_timer > 0.0
	return false


## 所有鱼游到 `local_point`（本地坐标）绕圈。聚着时不会单条受惊。
func gather_at(local_point: Vector2) -> void:
	_gather_point = local_point
	_gather_time = 0.0
	_gathered_emitted = false
	_gathering = true
	_glide_seconds = 0.0
	_glide_elapsed = 0.0
	_glide_speed = 0.0
	var n := float(maxi(_fish.size(), 1))
	var dir := 1.0 if _rng.randf() < 0.5 else -1.0
	for i in _fish.size():
		var f := _fish[i]
		# 均匀排在圈上，带一点随机，免得像钟表刻度。
		f.orbit_phase = TAU * float(i) / n + _rng.randf_range(-0.25, 0.25)
		f.orbit_dir = dir
		f.orbit_scale = Vector2(_rng.randf_range(0.8, 1.15), _rng.randf_range(0.7, 1.3))
		f.startle_timer = 0.0
		var far := f.node.position.distance_to(local_point) + gather_radius.x
		f.gather_speed_cap = maxf(gather_speed, far / maxf(gather_max_seconds, 0.1))


## 聚着的圈整体游到 `local_point`（本地坐标），用 `seconds` 秒；鱼跟着圈游（领路用）。
## 到了以后重新算一次“到齐”，再发 `gathered`。没在聚时等于 gather_at()。
func glide_gather_to(local_point: Vector2, seconds: float) -> void:
	if not _gathering:
		gather_at(local_point)
		return
	_glide_from = _gather_point
	_glide_to = local_point
	_glide_seconds = maxf(seconds, 0.01)
	_glide_elapsed = 0.0
	_glide_speed = _glide_from.distance_to(_glide_to) / _glide_seconds
	_gathered_emitted = false


func is_gliding() -> bool:
	return _gathering and _glide_elapsed < _glide_seconds


## 整群一起受惊：朝远离 `from_global`（世界坐标，一般是丽娘的位置）的方向冲开，
## 结束聚鱼，之后照常游。
func scatter_from(from_global: Vector2) -> void:
	_gathering = false
	for f in _fish:
		var dir_x := signf(_gather_point.x - to_local(from_global).x)
		_startle_away(f, from_global, dir_x)


## 不惊扰地结束聚鱼：鱼从圈上各自散开照常游（测试 / 导演收回引路用）。
func release() -> void:
	_gathering = false
	_gathered_emitted = false
	_glide_seconds = 0.0
	_glide_elapsed = 0.0
	_glide_speed = 0.0


func is_gathering() -> bool:
	return _gathering


## 聚鱼以来所有鱼是否都已经游到过圈上。
func is_gathered() -> bool:
	return _gathering and _gathered_emitted


## 聚点（本地坐标）。
func get_gather_point() -> Vector2:
	return _gather_point


## 这条鱼此刻在圈上该在的位置（本地坐标，测试用）。
func get_gather_slot(fish: Node2D) -> Vector2:
	for f in _fish:
		if f.node == fish:
			return _gather_slot(f, 0.0)
	return _gather_point


# --- Internal -------------------------------------------------------------------

func _update_fish(f: Fish, delta: float, centroid: Vector2, player_moving: bool) -> void:
	f.startle_timer = maxf(0.0, f.startle_timer - delta)
	f.cooldown = maxf(0.0, f.cooldown - delta)
	var turn_rate := deg_to_rad(turn_rate_degrees)

	if player_moving and f.cooldown <= 0.0 and _near_player(f):
		_startle(f)
	if f.startle_timer > 0.0:
		turn_rate = deg_to_rad(startle_turn_rate_degrees)
	else:
		f.wander_timer -= delta
		if f.wander_timer <= 0.0:
			_pick_wander(f)

	var desired := _steer(f, centroid)
	f.heading = wrapf(rotate_toward(f.heading, desired, turn_rate * delta), -PI, PI)
	var speed_follow := 2.5 if f.startle_timer <= 0.0 and f.speed > cruise_speed.y else 1.5
	if f.startle_timer <= 0.0:
		f.speed = lerpf(f.speed, f.target_speed, 1.0 - exp(-delta * speed_follow))

	var pos := f.node.position + Vector2.from_angle(f.heading) * f.speed * delta
	pos.x = clampf(pos.x, swim_rect.position.x, swim_rect.end.x)
	pos.y = clampf(pos.y, swim_rect.position.y, swim_rect.end.y)
	f.node.position = pos
	_apply_look(f, delta)


func _near_player(f: Fish) -> bool:
	var d := f.node.global_position - _player.global_position
	return absf(d.y) <= startle_depth and absf(d.x) <= startle_radius


func _startle(f: Fish) -> void:
	_startle_away(f, _player.global_position, signf(_player.velocity.x))


## 朝远离 `from_global` 的方向冲一下；正好在正上方 / 正下方时按 `fallback_dir_x` 走。
func _startle_away(f: Fish, from_global: Vector2, fallback_dir_x: float) -> void:
	var away := f.node.global_position - from_global
	var dir_x := signf(away.x)
	if absf(away.x) < 4.0:
		dir_x = fallback_dir_x
	if dir_x == 0.0:
		dir_x = 1.0
	f.target_heading = _clamp_pitch(atan2(away.y * 0.5, dir_x * maxf(absf(away.x), 8.0)))
	f.speed = startle_speed
	f.target_speed = _rng.randf_range(cruise_speed.x, cruise_speed.y)
	f.startle_timer = startle_seconds
	f.cooldown = startle_seconds + startle_cooldown
	f.wander_timer = startle_seconds + _rng.randf_range(wander_interval.x, wander_interval.y)
	fish_startled.emit(f.node)


## 聚鱼时的一帧：限速游向自己在圈上的位置。圈上的位置走得比鱼慢，所以一追上就
## 一直贴着圈走；鱼头朝向按实际游动方向慢慢转（到椭圆两头自然翻面掉头）。
## 返回这条鱼是否已经在圈上。
func _update_gather_fish(f: Fish, delta: float) -> bool:
	f.startle_timer = maxf(0.0, f.startle_timer - delta)
	f.cooldown = maxf(0.0, f.cooldown - delta)
	var slot := _gather_slot(f, 0.0)
	var prev := f.node.position
	var dist := prev.distance_to(slot)
	var max_speed := maxf(gather_speed, f.gather_speed_cap)
	if dist <= gather_arrive_distance:
		# 已经在圈上：最快也只比圈本身快一点，免得一下子扑过去。
		max_speed = maxf(gather_orbit_speed * gather_radius.x * 1.6, cruise_speed.y)
	if is_gliding():
		# 圈在整体平移（smoothstep 中段最快约 1.5 倍平均速度）：鱼要跟得上。
		max_speed += _glide_speed * 1.6
	var pos := prev.move_toward(slot, max_speed * delta)
	pos.x = clampf(pos.x, swim_rect.position.x, swim_rect.end.x)
	pos.y = clampf(pos.y, swim_rect.position.y, swim_rect.end.y)
	var step := pos - prev
	if step.length() > 0.01:
		var desired := _clamp_pitch(step.angle())
		f.heading = wrapf(rotate_toward(f.heading, desired, deg_to_rad(gather_turn_rate_degrees) * delta), -PI, PI)
	f.speed = step.length() / delta
	f.target_heading = f.heading
	f.target_speed = clampf(f.speed, cruise_speed.x, cruise_speed.y)
	f.node.position = pos
	_apply_look(f, delta)
	return pos.distance_to(slot) <= gather_arrive_distance


## 圈上的位置：相位随时间转；每条鱼的圈大小略有不同，看起来不像齐步走。
## `lead` 是往绕行方向多看的弧度。
func _gather_slot(f: Fish, lead: float) -> Vector2:
	var angle := f.orbit_phase + f.orbit_dir * (gather_orbit_speed * _gather_time + lead)
	var r := gather_radius * f.orbit_scale
	return _gather_point + Vector2(cos(angle) * r.x, sin(angle) * r.y)


func _pick_wander(f: Fish) -> void:
	f.wander_timer = _rng.randf_range(wander_interval.x, wander_interval.y)
	var turn := deg_to_rad(_rng.randf_range(-wander_degrees, wander_degrees))
	if _rng.randf() < reverse_chance:
		turn += PI
	f.target_heading = _clamp_pitch(f.heading + turn)
	if _rng.randf() < pause_chance:
		f.target_speed = cruise_speed.x * 0.25
	else:
		f.target_speed = _rng.randf_range(cruise_speed.x, cruise_speed.y)


## 想去的方向 + 靠拢 + 让开 + 边界回拐，合成一个目标朝向。
func _steer(f: Fish, centroid: Vector2) -> float:
	var v := Vector2.from_angle(f.target_heading)
	var pos := f.node.position
	if f.startle_timer <= 0.0:
		var to_center := centroid - pos
		var d := to_center.length()
		if d > cohesion_distance:
			v += to_center / d * cohesion * minf((d - cohesion_distance) / cohesion_distance, 1.0)
		for other in _fish:
			if other == f:
				continue
			var away := pos - other.node.position
			var dist := away.length()
			if dist > 0.01 and dist < separation_distance:
				v += away / dist * (1.0 - dist / separation_distance) * 0.8
	var push := Vector2.ZERO
	if pos.x < swim_rect.position.x + edge_margin:
		push.x += 1.0 - (pos.x - swim_rect.position.x) / edge_margin
	elif pos.x > swim_rect.end.x - edge_margin:
		push.x -= 1.0 - (swim_rect.end.x - pos.x) / edge_margin
	if pos.y < swim_rect.position.y + edge_margin * 0.5:
		push.y += 1.0 - (pos.y - swim_rect.position.y) / (edge_margin * 0.5)
	elif pos.y > swim_rect.end.y - edge_margin * 0.5:
		push.y -= 1.0 - (swim_rect.end.y - pos.y) / (edge_margin * 0.5)
	v += push * 2.0
	if push.x != 0.0 and signf(push.x) != signf(cos(f.target_heading)):
		# 撞到左右边界：把“想去的方向”也翻过来，否则一离开边界又会拐回去。
		f.target_heading = _clamp_pitch(PI - f.target_heading)
	return _clamp_pitch(v.angle())


## 把方向压到离水平方向 max_pitch_degrees 以内（朝左朝右都行）。
func _clamp_pitch(angle: float) -> float:
	var limit := deg_to_rad(max_pitch_degrees)
	var a := wrapf(angle, -PI, PI)
	if absf(a) <= PI * 0.5:
		return clampf(a, -limit, limit)
	var mirrored := wrapf(PI - a, -PI, PI)
	return wrapf(PI - clampf(mirrored, -limit, limit), -PI, PI)


func _apply_look(f: Fish, delta: float) -> void:
	# 朝向带一点迟滞，免得接近竖直时来回翻面。
	var c := cos(f.heading)
	if c * f.facing < -0.15:
		f.facing = -f.facing
	f.face_value = move_toward(f.face_value, f.facing, flip_speed * delta)
	# 翻面时最窄压到 min_flip_width，不压成一条线（侧面薄成一道竖线很难看）。
	var shown := f.face_value
	if absf(shown) < min_flip_width:
		shown = min_flip_width * f.facing
	f.node.scale = Vector2(f.base_scale.x * shown, f.base_scale.y)

	var art := f.art_heading if f.facing > 0.0 else PI - f.art_heading
	var speed_ratio := clampf(f.speed / maxf(cruise_speed.y, 1.0), 0.2, 3.0)
	f.wiggle_time += delta * (2.0 + speed_ratio * 3.0)
	var wiggle := sin(f.wiggle_time * TAU * 0.5) * deg_to_rad(tail_wiggle_degrees) * (0.5 + 0.5 * minf(speed_ratio, 2.0))
	var target_rot := wrapf(f.heading - art, -PI, PI) + wiggle
	f.node.rotation = lerp_angle(f.node.rotation, target_rot, 1.0 - exp(-delta * 12.0))
