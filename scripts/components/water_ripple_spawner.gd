extends Node2D
## 水面上的水纹，三种：
## - 受惊：鱼群里的鱼受惊时按概率（startle_chance）在它所在处荡开一圈大一点、
##   快一点的水纹（不是每次都出）；
## - 平时：每条鱼隔一阵（随机）在水面点出一圈小的；
## - 脚步：丽娘在水面上左右走，每走一步（step_distance）脚下都点出一圈又小又淡的，
##   走起来身后跟着一小串，停下就散；同时最多 step_max 圈（满了顶掉最早那圈）。
## 鱼的水纹（受惊 + 平时）同时最多 max_ripples 圈；脚步水纹另算，不占鱼的名额。
## 水纹本身由 water_ripple.gdshader 画（地图描边的铅笔笔触沿着压扁的椭圆走，
## 断续、越扩越淡）。
##
## 职责边界：只听鱼群的 `fish_startled`、读鱼和丽娘的位置 / 速度，自己管一个小对象池。
## 不碰撞、不写剧情，也不接 DreamGap（和鱼、云一样用真实时间）。
## 本节点要和鱼群在同一个坐标空间（香炉回忆里都是 MapBack 下的画布像素）。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

const RIPPLE_SHADER := preload("res://assets/shaders/water_ripple.gdshader")

## 鱼群节点（pond_fish_school.gd）。
@export var fish_school_path: NodePath
## 丽娘（CharacterBody2D）。留空则没有脚步水纹。
@export var player_path: NodePath
## 笔触条（白色 + alpha，横向可平铺）。
@export var brush_texture: Texture2D

@export_group("Startle Ripple")
## 鱼受惊时荡开水纹的概率（每条鱼每次受惊各掷一次）。1 = 每次都出。
@export_range(0.0, 1.0, 0.01) var startle_chance: float = 0.5
## 受惊水纹外圈的最终水平半径（本地 px）。
@export var startle_radius: float = 190.0
## 受惊水纹从出现到散尽的秒数。
@export var startle_seconds: float = 2.0
@export var startle_rings: int = 3

@export_group("Ambient Ripple")
## 每条鱼隔多久（随机范围，秒）点一次水。0 = 不点。运行中改它会重新排每条鱼的时间。
@export var ambient_interval: Vector2 = Vector2(5.0, 12.0):
	set(value):
		ambient_interval = value
		_ambient_timers.clear()
@export var ambient_radius: float = 110.0
@export var ambient_seconds: float = 2.8
@export var ambient_rings: int = 2

@export_group("Step Ripple")
## 丽娘每走多远（世界 px，前后随机 ±15%）点一圈脚下水纹，大约一步一圈。
@export var step_distance: float = 95.0
## 每一步出脚下水纹的概率。1 = 每步都出；0 = 不出。
@export_range(0.0, 1.0, 0.01) var step_chance: float = 1.0
## 横向速度超过这个值（世界 px/s）才算在走。跳在半空不算。
@export var step_min_speed: float = 40.0
## 脚下水纹同时最多几圈（身后那一小串的长度）；满了顶掉最早那圈。也是脚步水纹的池大小。
@export_range(0, 8) var step_max: int = 5
@export var step_radius: float = 80.0
## 一圈从出现到散尽的秒数；≈ step_max × 一步的时间，串的长度才稳定。
@export var step_seconds: float = 1.5
@export var step_rings: int = 1
## 脚下水纹的笔触粗细（本地 px），比鱼的细。
@export var step_line_px: float = 6.0
## 脚下水纹的浓淡（乘在 ink_alpha / sheen_alpha 上）。
@export_range(0.0, 1.0, 0.01) var step_alpha_scale: float = 0.7
## 落点左右随机偏多少（世界 px）。
@export var step_jitter: float = 6.0

@export_group("Look")
## 椭圆 高/宽（水面透视压扁）。
@export_range(0.1, 1.0, 0.01) var aspect: float = 0.3
## 笔触粗细（本地 px）。
@export var line_px: float = 11.0
@export var ink_color: Color = Color(0.13, 0.23, 0.25, 1.0)
@export_range(0.0, 1.0, 0.01) var ink_alpha: float = 0.6
@export_range(0.0, 1.0, 0.01) var sheen_alpha: float = 0.35
@export_range(0.0, 1.0, 0.01) var gap_amount: float = 0.38
## 鱼的水纹（受惊 + 平时）同时最多几圈。脚步水纹另算（step_max）。
## 满了以后平时的不再出；鱼受惊时顶掉最早的一圈平时水纹，都是受惊的就不再加。
@export_range(1, 10) var max_ripples: int = 3
## 随机种子；0 = 每次不同。
@export var random_seed: int = 0

## 每荡开一圈都发；startled 只对受惊水纹为 true，脚步水纹另外还发 step_ripple_spawned。
signal ripple_spawned(ripple: Sprite2D, startled: bool)
signal step_ripple_spawned(ripple: Sprite2D)

enum Kind { AMBIENT, STARTLE, STEP }


class Ripple:
	var sprite: Sprite2D
	var material: ShaderMaterial
	var age: float = 0.0
	var duration: float = 1.0
	var active: bool = false
	var kind: int = Kind.AMBIENT


var _school: Node = null
var _player: CharacterBody2D = null
var _pool: Array[Ripple] = []
var _ambient_timers: Dictionary = {}   # fish Node2D -> seconds left
var _step_left: float = 0.0            # 还要走多远（世界 px）才掷下一次脚下水纹
var _rng := RandomNumberGenerator.new()
var _canvas_texture: ImageTexture = null


func _ready() -> void:
	if random_seed != 0:
		_rng.seed = random_seed
	else:
		_rng.randomize()
	_school = get_node_or_null(fish_school_path)
	if _school != null and _school.has_signal(&"fish_startled"):
		_school.connect(&"fish_startled", _on_fish_startled)
	if not player_path.is_empty():
		_player = get_node_or_null(player_path) as CharacterBody2D
	_step_left = step_distance * _rng.randf_range(0.2, 0.6)
	_build_pool()


func _process(delta: float) -> void:
	for r in _pool:
		if not r.active:
			continue
		r.age += delta
		var p := r.age / maxf(r.duration, 0.01)
		if p >= 1.0:
			r.active = false
			r.sprite.visible = false
			continue
		r.material.set_shader_parameter(&"progress", p)
	_tick_ambient(delta)
	_tick_steps(delta)


# --- Public (tests / directors) -----------------------------------------------

## 在本地坐标 pos 荡开一圈鱼的水纹（受惊 / 平时），返回用到的精灵（池满时返回 null）。
func spawn_ripple(pos: Vector2, startled: bool) -> Sprite2D:
	return _spawn(pos, Kind.STARTLE if startled else Kind.AMBIENT)


## 在本地坐标 pos 荡开一圈脚下水纹。已有 step_max 圈时顶掉最早那圈；step_max = 0 返回 null。
func spawn_step_ripple(pos: Vector2) -> Sprite2D:
	return _spawn(pos, Kind.STEP)


## 掷一次“这一步出不出脚下水纹”（按 step_chance）。
func roll_step_ripple() -> bool:
	return step_chance >= 1.0 or (step_chance > 0.0 and _rng.randf() < step_chance)


## 掷一次“这次受惊出不出水纹”（按 startle_chance）。
func roll_startle_ripple() -> bool:
	return startle_chance >= 1.0 or _rng.randf() < startle_chance


## 正在荡开的水纹精灵。
func get_active_ripples() -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	for r in _pool:
		if r.active:
			out.append(r.sprite)
	return out


## 正在荡开的鱼的水纹（受惊 + 平时）有几圈。
func get_active_fish_count() -> int:
	return _active_count(Kind.AMBIENT) + _active_count(Kind.STARTLE)


## 正在荡开的受惊水纹有几圈。
func get_active_startle_count() -> int:
	return _active_count(Kind.STARTLE)


## 正在荡开的脚下水纹有几圈。
func get_active_step_count() -> int:
	return _active_count(Kind.STEP)


## 某个水纹精灵当前的进度（0~1；没在播返回 -1）。
func get_progress(sprite: Sprite2D) -> float:
	for r in _pool:
		if r.sprite == sprite:
			return r.age / maxf(r.duration, 0.01) if r.active else -1.0
	return -1.0


# --- Internal -------------------------------------------------------------------

func _build_pool() -> void:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_canvas_texture = ImageTexture.create_from_image(img)
	for i in max_ripples + step_max:
		var r := Ripple.new()
		r.sprite = Sprite2D.new()
		r.sprite.name = "Ripple%02d" % i
		r.sprite.texture = _canvas_texture
		r.sprite.visible = false
		r.material = ShaderMaterial.new()
		r.material.shader = RIPPLE_SHADER
		if brush_texture != null:
			r.material.set_shader_parameter(&"brush", brush_texture)
			r.material.set_shader_parameter(&"brush_length", float(brush_texture.get_width()))
		_apply_look(r.material, line_px, 1.0)
		r.sprite.material = r.material
		add_child(r.sprite)
		_pool.append(r)


func _spawn(pos: Vector2, kind: int) -> Sprite2D:
	var r: Ripple = null
	if kind == Kind.STEP:
		if step_max <= 0:
			return null
		r = _free_ripple() if get_active_step_count() < step_max else _oldest_ripple(Kind.STEP)
	else:
		if get_active_fish_count() < max_ripples:
			r = _free_ripple()
		elif kind == Kind.STARTLE:
			r = _oldest_ripple(Kind.AMBIENT)
	if r == null:
		return null
	var radius: float = ambient_radius
	var rings: int = ambient_rings
	var line: float = line_px
	var alpha_scale := 1.0
	r.duration = ambient_seconds
	match kind:
		Kind.STARTLE:
			radius = startle_radius
			rings = startle_rings
			r.duration = startle_seconds
		Kind.STEP:
			radius = step_radius
			rings = step_rings
			line = step_line_px
			alpha_scale = step_alpha_scale
			r.duration = step_seconds
	r.age = 0.0
	r.active = true
	r.kind = kind
	var m := r.material
	m.set_shader_parameter(&"progress", 0.0)
	m.set_shader_parameter(&"end_radius", radius)
	m.set_shader_parameter(&"rings", rings)
	m.set_shader_parameter(&"seed", _rng.randf() * 10.0)
	_apply_look(m, line, alpha_scale)
	# 画布：刚好装下外圈和笔触，所有圈共用一张。
	var size := Vector2(radius + line * 2.0, (radius + line * 2.0) * aspect) * 2.0
	m.set_shader_parameter(&"quad_size", size)
	r.sprite.scale = size / Vector2(_canvas_texture.get_size())
	r.sprite.position = pos
	r.sprite.visible = true
	ripple_spawned.emit(r.sprite, kind == Kind.STARTLE)
	if kind == Kind.STEP:
		step_ripple_spawned.emit(r.sprite)
	return r.sprite


func _apply_look(m: ShaderMaterial, line: float, alpha_scale: float) -> void:
	m.set_shader_parameter(&"aspect", aspect)
	m.set_shader_parameter(&"line_px", line)
	m.set_shader_parameter(&"ink", ink_color)
	m.set_shader_parameter(&"ink_alpha", ink_alpha * alpha_scale)
	m.set_shader_parameter(&"sheen_alpha", sheen_alpha * alpha_scale)
	m.set_shader_parameter(&"gap_amount", gap_amount)


func _active_count(kind: int) -> int:
	var n := 0
	for r in _pool:
		if r.active and r.kind == kind:
			n += 1
	return n


func _free_ripple() -> Ripple:
	for r in _pool:
		if not r.active:
			return r
	return null


func _oldest_ripple(kind: int) -> Ripple:
	var oldest: Ripple = null
	for r in _pool:
		if r.active and r.kind == kind and (oldest == null or r.age > oldest.age):
			oldest = r
	return oldest


func _tick_ambient(delta: float) -> void:
	if _school == null or ambient_interval.y <= 0.0 or not _school.has_method(&"get_fish_nodes"):
		return
	var fish: Array = _school.call(&"get_fish_nodes")
	for f: Node2D in fish:
		if not _ambient_timers.has(f):
			_ambient_timers[f] = _rng.randf_range(ambient_interval.x * 0.3, ambient_interval.y)
			continue
		var left: float = _ambient_timers[f] - delta
		if left <= 0.0:
			if not bool(_school.call(&"is_startled", f)):
				spawn_ripple(to_local(f.global_position), false)
			left = _rng.randf_range(ambient_interval.x, ambient_interval.y)
		_ambient_timers[f] = left


## 丽娘在地上横着走时累计步距，够一步就掷一次（默认每步必出）。
func _tick_steps(delta: float) -> void:
	if _player == null or step_chance <= 0.0 or step_max <= 0:
		return
	var speed := absf(_player.velocity.x)
	var grounded := _player.is_on_floor() \
		or (_player.has_method(&"is_depth_mode") and bool(_player.call(&"is_depth_mode")))
	if speed < step_min_speed or not grounded:
		return
	_step_left -= speed * delta
	if _step_left > 0.0:
		return
	_step_left = step_distance * _rng.randf_range(0.85, 1.15)
	if not roll_step_ripple():
		return
	var feet := _player.global_position + Vector2(_rng.randf_range(-step_jitter, step_jitter), 0.0)
	spawn_step_ripple(to_local(feet))


func _on_fish_startled(fish: Node2D) -> void:
	if not roll_startle_ripple():
		return
	spawn_ripple(to_local(fish.global_position), true)
