extends "res://scripts/ui/fragment_inset_view.gd"
## 游廊那块金光碎片的画中画：还是「画中画 3」（箱盖）那张，盖子缺了一角，
## 旁边悬着的金色碎片正好是缺的那一角，断口对着断口——一眼看出它是那只箱子上的。
## 没有单独的画，碎片用箱盖画里的木纹拼出来（占位，等美术）。
##
## 只画在缺口旁边、不拼回去：缺口被金光填上留给主屋（`lid_gap_view.gd`）。
## 打开、确认收下、收起都沿用 `fragment_inset_view.gd`；坐标都是贴图像素（inset_03.png，830×652）。

## 碎片离缺口多远（贴图像素），和上下浮动的幅度、周期。
@export var shard_offset: Vector2 = Vector2(52.0, -46.0)
@export var float_pixels: float = 5.0
@export var float_seconds: float = 3.2
@export var glow_color: Color = Color(1.0, 0.76, 0.36, 1.0)
## 碎片上盖的金色有多浓；太浓就看不见木纹，认不出是箱板。
@export_range(0.0, 1.0, 0.05) var gold_amount: float = 0.42

## 盖子那半边（折痕以上）和底边那半边（折痕以下），断口照着画里缺口的边描。
const SHARD_UPPER := [
	Vector2(526, 172), Vector2(548, 220), Vector2(566, 260), Vector2(511, 281),
	Vector2(505, 258), Vector2(519, 238), Vector2(521, 214)]
const SHARD_LOWER := [
	Vector2(511, 281), Vector2(566, 260), Vector2(600, 249), Vector2(641, 290),
	Vector2(626, 286), Vector2(600, 292), Vector2(590, 285), Vector2(562, 296), Vector2(538, 293)]
const SHARD_OUTLINE := [
	Vector2(526, 172), Vector2(548, 220), Vector2(566, 260), Vector2(600, 249), Vector2(641, 290),
	Vector2(626, 286), Vector2(600, 292), Vector2(590, 285), Vector2(562, 296), Vector2(538, 293),
	Vector2(511, 281), Vector2(505, 258), Vector2(519, 238), Vector2(521, 214)]
const SHARD_CREASE := [Vector2(511, 281), Vector2(566, 260), Vector2(600, 249)]
## 板边的压条线，接着画里盖子和底边的那两条。
const SHARD_RAILS := [
	[Vector2(522, 206), Vector2(549, 266)],
	[Vector2(578, 257), Vector2(612, 289)]]
const SHARD_CENTER := Vector2(562, 252)
## 木纹从画里哪儿借：同一块板上挪过去的距离。
const UPPER_GRAIN_SHIFT := Vector2(-92, -24)
const LOWER_GRAIN_SHIFT := Vector2(-20, 52)
const INK := Color(0.05, 0.04, 0.05)
const GOLD := Color(0.98, 0.7, 0.2)

var _shard: Node2D = null
var _glow: Sprite2D = null
var _float_t: float = 0.0


func is_shard_showing() -> bool:
	return is_open() and _shard != null and _shard.is_visible_in_tree()


func _process(delta: float) -> void:
	super._process(delta)
	if _shard == null:
		return
	_float_t += delta
	var wave := sin(_float_t * TAU / maxf(float_seconds, 0.1))
	_shard.position = (shard_offset + Vector2(0.0, wave * float_pixels)) * source_scale
	_glow.modulate.a = 0.75 + 0.2 * wave


func _layout() -> void:
	super._layout()
	if _shard == null:
		_build_shard()
	_float_t = 0.0
	_shard.position = shard_offset * source_scale


func _build_shard() -> void:
	_shard = Node2D.new()
	_shard.name = "Shard"
	_shard.scale = Vector2.ONE * source_scale
	_inset.add_child(_shard)
	_glow = _make_glow()
	_shard.add_child(_glow)
	_add_board(SHARD_UPPER, UPPER_GRAIN_SHIFT)
	_add_board(SHARD_LOWER, LOWER_GRAIN_SHIFT)
	for rail: Array in SHARD_RAILS:
		_add_ink(rail, 3.0, 0.75)
	_add_ink(SHARD_CREASE, 5.5, 1.0)
	_add_ink(SHARD_OUTLINE + [SHARD_OUTLINE[0]], 6.0, 1.0)


func _add_board(points: Array, grain_shift: Vector2) -> void:
	var shape := PackedVector2Array(points)
	var wood := Polygon2D.new()
	wood.polygon = shape
	wood.texture = _inset.texture
	wood.texture_offset = grain_shift
	_shard.add_child(wood)
	var gold := Polygon2D.new()
	gold.polygon = shape
	gold.color = Color(GOLD, gold_amount)
	_shard.add_child(gold)


## 炭笔线：切成短段，每个点抖一点、粗细一直在变，和画里的勾线靠近。
func _add_ink(points: Array, width: float, alpha: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 22
	var rough := PackedVector2Array()
	for i in points.size() - 1:
		var from: Vector2 = points[i]
		var to: Vector2 = points[i + 1]
		var steps := maxi(int(from.distance_to(to) / 3.0), 1)
		for k in steps:
			rough.append(from.lerp(to, float(k) / steps)
				+ Vector2(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.9, 0.9)))
	rough.append(points[points.size() - 1])
	for i in rough.size() - 1:
		var stroke := Line2D.new()
		stroke.points = PackedVector2Array([rough[i], rough[i + 1]])
		stroke.width = width * rng.randf_range(0.6, 1.15)
		stroke.default_color = Color(INK, alpha * rng.randf_range(0.75, 1.0))
		stroke.begin_cap_mode = Line2D.LINE_CAP_ROUND
		stroke.end_cap_mode = Line2D.LINE_CAP_ROUND
		_shard.add_child(stroke)


func _make_glow() -> Sprite2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.4), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 256
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var glow := Sprite2D.new()
	glow.name = "Glow"
	glow.texture = texture
	glow.position = SHARD_CENTER
	glow.scale = Vector2.ONE * 1.15
	glow.modulate = glow_color
	return glow
