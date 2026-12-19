extends Polygon2D
## 将浮游花原图沿裂隙弯曲，受惊时从根部向上伸展并扭动。只负责画面。

const BLOOM_SECONDS: float = 0.42
const STEM_HEIGHT: float = 295.0
const ROW_STEP: float = 6.0
## 原图 y、纹理左缘相对根部的 x、横向缩放。花冠保留原来的宽度，
## 主茎在窄口偏左，过了窄口缓缓回弯。侧枝沿原图的笔触收细。
const PROFILE: Array[Vector3] = [
	Vector3(0, -15, 0.58),
	Vector3(60, -15, 0.58),
	Vector3(108, -5, 0.50),
	Vector3(155, -15.3, 0.45),
	Vector3(194, -15.5, 0.44),
	Vector3(228, -14.7, 0.43),
	Vector3(250, -6.9, 0.26),
	Vector3(280, -8.1, 0.37),
	Vector3(318, -12.2, 0.34),
	Vector3(354, -11.6, 0.42),
	Vector3(402, -15.2, 0.49),
]

## 家丁死后花淡出的秒数（2026-12-20 用户要求家丁死了浮游花就消失）。
const VANISH_SECONDS: float = 1.0

var _rest_vertices: PackedVector2Array
var _vanish_tween: Tween


func _ready() -> void:
	var texture_width: float = texture.get_width()
	var texture_height: float = texture.get_height()
	var texture_uv := PackedVector2Array()
	var strips: Array[PackedInt32Array] = []
	for i: int in range(PROFILE.size() - 1):
		var start: Vector3 = PROFILE[i]
		var end: Vector3 = PROFILE[i + 1]
		var before: Vector3 = PROFILE[maxi(i - 1, 0)]
		var after: Vector3 = PROFILE[mini(i + 2, PROFILE.size() - 1)]
		var steps: int = ceili((end.x - start.x) / ROW_STEP)
		for step: int in range(steps):
			var weight: float = float(step) / steps
			var source_y: float = lerpf(start.x, end.x, weight)
			var left: float = cubic_interpolate_in_time(start.y, end.y,
				before.y, after.y, weight, end.x - start.x, before.x - start.x, after.x - start.x)
			var width_scale: float = cubic_interpolate_in_time(start.z, end.z,
				before.z, after.z, weight, end.x - start.x, before.x - start.x, after.x - start.x)
			_append_row(texture_uv, source_y, left, width_scale, texture_width, texture_height)
	var root: Vector3 = PROFILE[-1]
	_append_row(texture_uv, root.x, root.y, root.z, texture_width, texture_height)
	for i: int in range(0, _rest_vertices.size() - 2, 2):
		strips.append(PackedInt32Array([i, i + 1, i + 3, i + 2]))
	polygon = _rest_vertices
	uv = texture_uv
	polygons = strips


func _append_row(texture_uv: PackedVector2Array, source_y: float, left: float,
		width_scale: float, texture_width: float, texture_height: float) -> void:
	var y: float = STEM_HEIGHT * (source_y / texture_height - 1.0)
	_rest_vertices.append(Vector2(left, y))
	_rest_vertices.append(Vector2(left + texture_width * width_scale, y))
	texture_uv.append(Vector2(0.0, source_y))
	texture_uv.append(Vector2(texture_width, source_y))


func play_bloom() -> void:
	var tween := create_tween()
	tween.tween_method(_apply_bloom, 0.0, 1.0, BLOOM_SECONDS)
	await tween.finished


func reset_bloom() -> void:
	polygon = _rest_vertices


## 淡出后隐藏（线稿世界的花挂在同一个节点上，一起消失）。seconds <= 0 立刻隐藏。
func vanish(seconds: float = VANISH_SECONDS) -> void:
	if _vanish_tween != null:
		_vanish_tween.kill()
	if seconds <= 0.0:
		modulate.a = 0.0
		hide()
		return
	_vanish_tween = create_tween()
	_vanish_tween.tween_property(self, "modulate:a", 0.0, seconds)
	_vanish_tween.tween_callback(hide)


func is_vanished() -> bool:
	return not visible


## 整轮复位时把花放回来。
func restore() -> void:
	if _vanish_tween != null:
		_vanish_tween.kill()
		_vanish_tween = null
	modulate.a = 1.0
	show()
	reset_bloom()


func _apply_bloom(progress: float) -> void:
	var growth: float = smoothstep(0.0, 1.0, progress)
	var points := PackedVector2Array()
	for point: Vector2 in _rest_vertices:
		var height: float = -point.y / STEM_HEIGHT
		var crown_weight: float = smoothstep(0.45, 1.0, height)
		var twist: float = sin(progress * TAU * 1.25 - height * 4.0) \
			* sin(progress * PI) * 13.0 * crown_weight
		points.append(Vector2(
			point.x * (1.0 + 0.50 * growth * crown_weight) + twist,
			point.y * (1.0 + 0.52 * growth)))
	polygon = points
