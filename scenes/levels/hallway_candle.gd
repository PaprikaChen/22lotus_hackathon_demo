extends Node2D
## 游廊持烛表现。按原画图集坐标跟踪已画好的火焰，向角色、实景和墙影送同一束光。
## 只读角色姿势，终击时切换到镜头中的替身。烛火独立于母亲影子的消散和重置。

const SURFACE := preload("res://assets/shaders/hallway_candle_surface.gdshader")
const ACTOR := preload("res://assets/shaders/hallway_candle_actor.gdshader")
const HALO := preload("res://assets/shaders/hallway_candle_halo.gdshader")
const CAST := preload("res://assets/shaders/hallway_candle_cast.gdshader")
# 右向 512 方格内的亮焰重心。起跳、下落、收势在同一图集，不能拿动画帧号直接索引。
const RUN := [
	Vector2(370, 171), Vector2(369, 172), Vector2(364, 177), Vector2(363, 171),
	Vector2(367, 176), Vector2(370, 177), Vector2(367, 176), Vector2(363, 171),
	Vector2(364, 177), Vector2(369, 172),
]
const JUMP := [
	Vector2(360, 167), Vector2(362, 189), Vector2(353, 225), Vector2(377, 164),
	Vector2(334, 217), Vector2(340, 227), Vector2(336, 196), Vector2(355, 226),
	Vector2(362, 189), Vector2(360, 167),
]

var _source: AnimatedSprite2D
var _actor: ShaderMaterial = ShaderMaterial.new()
var _halo: ShaderMaterial = ShaderMaterial.new()
var _receivers: Array[ShaderMaterial] = []
var _casters: Array[Sprite2D] = []
var _shadows: Array[Sprite2D] = []
var _wall: Sprite2D
var _cast: ShaderMaterial = ShaderMaterial.new()
var _clock: float = 0.0
var _flutter_left: float = 0.0
var _bounce: Vector2
var _frame: AtlasTexture
var _flame: Vector2 = Vector2.INF


func prepare(art: Node2D, sprite: AnimatedSprite2D) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 21
	_actor.shader = ACTOR
	_halo.shader = HALO
	material = _halo
	follow(sprite)
	for path: String in ["Mid/MidWall01", "Mid/MidWall02"]:
		_receive(art.get_node(path), 1.0)
	for i: int in range(1, 5):
		_receive(art.get_node("Main/MainGround%02d" % i), 0.65)
	for child: Node in art.get_node("Lanterns").get_children():
		if child is Sprite2D:
			_casters.append(child)
	for path: String in ["Mid/MidBrokenWood01", "Mid/MidBrokenWood02"]:
		_casters.append(art.get_node(path))
	for prop: Sprite2D in _casters:
		_receive(prop, 0.76)


func _receive(item: Sprite2D, gain: float) -> void:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SURFACE
	look.set_shader_parameter(&"gain", gain)
	item.material = look
	_receivers.append(look)


func attach_shadows(mother: Node2D, wall: Sprite2D) -> void:
	_wall = wall
	_receivers.append(mother.material)
	_cast.shader = CAST
	_cast.set_shader_parameter(&"receiver", mother.material.get_shader_parameter(&"wall_a"))
	_receivers.append(_cast)
	_set_nightmare(0.0)
	# 灯笼与断木都在西墙。放在线稿绑定之后，投影不占用第二份地图贴图。
	var layer: Node2D = Node2D.new()
	layer.name = "PropShadows"
	wall.add_sibling(layer)
	for prop: Sprite2D in _casters:
		var shade: Sprite2D = Sprite2D.new()
		shade.name = prop.name
		shade.texture = prop.texture
		shade.centered = prop.centered
		shade.material = _cast
		layer.add_child(shade)
		_shadows.append(shade)
	_process(0.0)


## 首次见到家丁后，整束烛光先于天色转成妖粉。重试和替身接手时沿用同一套材质。
func enter_nightmare() -> void:
	var change: Tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	change.tween_method(_set_nightmare, 0.0, 1.0, 0.55)


func _set_nightmare(amount: float) -> void:
	_actor.set_shader_parameter(&"nightmare", amount)
	_halo.set_shader_parameter(&"nightmare", amount)
	for mat: ShaderMaterial in _receivers:
		mat.set_shader_parameter(&"nightmare", amount)


func follow(sprite: AnimatedSprite2D) -> void:
	_source = sprite
	_source.material = _actor
	_frame = null
	_flame = Vector2.INF
	if _wall != null:
		_process(0.0)


func _draw() -> void:
	draw_rect(Rect2(-65, -75, 130, 150), Color.WHITE)


static func flame_point(frame: AtlasTexture) -> Vector2:
	var sheet: String = frame.atlas.resource_path.get_file().get_basename()
	var index: int = int(frame.region.position.x / frame.region.size.x)
	var point: Vector2
	match sheet:
		"liniang_chase_idle_left", "liniang_chase_idle_right":
			point = Vector2(360, 167)
		"liniang_run_left", "liniang_run_right":
			point = RUN[index]
		"liniang_jump_left", "liniang_jump_right":
			point = JUMP[index]
		_:
			return Vector2.INF
	if sheet.ends_with("_left"):
		point.x = frame.region.size.x - point.x + 1.0
	return point - frame.region.size * 0.5


func flutter() -> void:
	_flutter_left = .48


func _process(delta: float) -> void:
	var frame: AtlasTexture = _source.sprite_frames.get_frame_texture(
		_source.animation, _source.frame) as AtlasTexture
	if frame != _frame:
		_frame = frame
		_flame = flame_point(frame) if frame != null else Vector2.INF
		if _flame.is_finite():
			_actor.set_shader_parameter(&"flame_pixel", frame.region.get_center() + _flame)
	var lit: bool = _source.is_visible_in_tree() and _flame.is_finite()
	if not lit and not visible:
		return
	_clock = fmod(_clock + delta, TAU * 10.0)
	var draft: float = sin(_clock * 4.3) * 0.55 + sin(_clock * 9.7) * 0.30 + sin(_clock * 19.1) * 0.15
	var power: float = 1.0 + draft * 0.085 + sin(_clock * 14.7) * 0.024 if lit else 0.0
	if _flutter_left > 0.0:
		_flutter_left = maxf(0.0, _flutter_left - delta)
		var t: float = 1.0 - _flutter_left / .48
		draft += 1.25 * sin(t * TAU * 2.0) * sin(PI * t)
		power *= 1.0 - .23 * sin(t * PI)
	if lit:
		var point: Vector2 = _flame
		if _source.flip_h:
			point.x = -point.x
		global_position = _source.to_global(_source.offset + point)
		# 焰心逐帧对齐。漫反射只缓和换手、挥臂的局部位移，镜头切换时立即落位。
		var local: Vector2 = global_position - _source.global_position
		_bounce = _bounce.lerp(local, 1.0 - exp(-delta * 15.0)) if visible and delta > 0.0 else local
	visible = lit
	var wick: Vector4 = Vector4(global_position.x, global_position.y, power, draft)
	_actor.set_shader_parameter(&"candle", wick)
	_halo.set_shader_parameter(&"candle", wick)
	var center: Vector2 = _source.global_position + _bounce
	var light: Vector4 = Vector4(center.x, center.y, power, draft)
	for mat: ShaderMaterial in _receivers:
		mat.set_shader_parameter(&"candle", light)
	var wall_rect: Rect2 = _wall.get_rect()
	var origin: Vector2 = _wall.to_global(wall_rect.position)
	var size: Vector2 = _wall.to_global(wall_rect.end) - origin
	_cast.set_shader_parameter(&"wall_rect", Vector4(origin.x, origin.y, size.x, size.y))
	# 跟墙面共用实际波前，收招中途再施法或切到终击镜头时也同步。
	var wave: Vector4 = _wall.material.get_shader_parameter(&"dream_wave")
	_actor.set_shader_parameter(&"dream_wave", wave)
	_halo.set_shader_parameter(&"dream_wave", wave)
	_cast.set_shader_parameter(&"dream_wave", wave)
	for i: int in _casters.size():
		var prop: Sprite2D = _casters[i]
		var shade: Sprite2D = _shadows[i]
		shade.visible = lit and prop.is_visible_in_tree() and absf(
			prop.to_global(prop.get_rect().get_center()).x - center.x) < 425.0
		if shade.visible:
			var projection: Transform2D = prop.global_transform.scaled(Vector2.ONE * 1.14)
			projection.origin -= center * 0.14
			shade.global_transform = projection
