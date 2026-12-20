extends AnimatedSprite2D
## 实时水中倒影：每帧照抄目标 AnimatedSprite2D 的动画、帧和朝向，再把它的
## 全局变换镜像过来——所以人物走、停、转身，倒影都同步。
##
## 贴脚：人站在水面上时，镜面不是一条固定的水平线，而是人物自己的下沿。裙摆下沿是
## 一道弧（中间低两边高），所以每一帧都扫一遍每一列最低的不透明像素，整体按最高那列
## 下沿镜像，再把每列比它低多少（contact profile）交给 shader 逐列错开——整条裙边
## 都和倒影接上。扫描结果按帧贴图缓存；常用动画在 _ready 先扫好。
## 人离水面太远（跳起来）时退回按水面线镜像。
##
## 扭曲、拖长、断纹、淡出在材质（water_reflection.gdshader）里做，脚边几行保持不动。
## 不改玩家场景：倒影是关卡里的一个独立节点，指向玩家的 Sprite 即可。
## 放在场景树里水面图层之后、玩家之前，画面顺序就对了；父节点的缩放不影响它，
## 因为位置是按全局变换算的。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

## 要映出来的 AnimatedSprite2D（玩家的 PlayerVisual/Sprite）。
@export var source_path: NodePath
## 水面线（世界 y）。人物脚底站在这条线上；离得太远时以它为镜面。
@export var water_line_y: float = 483.0
## 人物下沿离水面线多近（世界 px）算“站在水面上”，镜面贴人物下沿；再远就按水面线。
@export var contact_snap_px: float = 24.0
## 下沿判定：alpha 至少多少算不透明。
@export_range(0.01, 1.0, 0.01) var contact_alpha: float = 0.5
## 只把下沿离最低点这么多行（贴图 px）以内、并且和左右相邻列高度连续的列当成贴着
## 水面的裙边；其余列（手、袖子、裙子侧面竖直的那几列）沿用最近那列裙边的高度。
@export var contact_band_rows: int = 40
## “高度连续”：和左右隔 2 列的下沿最多差几行。
@export var contact_max_slope_rows: int = 6
## 每列往上最多扫多少行找下沿（贴图 px）。
@export var contact_scan_rows: int = 220
## 下沿曲线左右平滑的半径（列）。
@export var contact_smooth_columns: int = 3
## 进场时先扫好的动画（之后第一次播到别的帧时再扫，会稍卡一下）。
@export var prewarm_animations: PackedStringArray = PackedStringArray(["idle", "walk"])
## 整个倒影的缓慢位移幅度（世界 px）。贴脚以后整体位移会让脚边脱开，默认不动，
## 水面晃动交给 shader（离脚越远越晃）。
@export var drift_pixels: Vector2 = Vector2.ZERO
## 位移一个来回的秒数。
@export var drift_period_seconds: float = 3.7

var _source: AnimatedSprite2D = null
var _time: float = 0.0
var _region_uv: Vector4 = Vector4(0.0, 0.0, 1.0, 1.0)
var _contact_cache: Dictionary = {}   # Texture2D -> Dictionary（见 _measure_contact）
var _image_cache: Dictionary = {}     # Texture2D（图集或整图） -> Image
var _contact: Dictionary = {}         # 当前帧用到的那份
var _mirror_y: float = 483.0
var _profile_bound: Texture2D = null


func _ready() -> void:
	# 在玩家（和它的动画脚本）更新完之后再抄，避免倒影慢一帧。
	process_priority = 100
	_mirror_y = water_line_y
	_source = get_node_or_null(source_path) as AnimatedSprite2D
	if _source == null:
		push_warning("WaterReflection: 找不到要映出的 AnimatedSprite2D '%s'。" % source_path)
	else:
		_prewarm(_source.sprite_frames)
	_sync()


func _process(delta: float) -> void:
	_time += delta
	_sync()


## 映出的源节点。
func get_source() -> AnimatedSprite2D:
	return _source


## 改映另一个 AnimatedSprite2D（比如演出时临时换上的背影），立刻同步一次。
func set_source(source: AnimatedSprite2D) -> void:
	_source = source
	_sync()


## 当前镜面的世界 y（贴脚时 = 最高那列裙边的下边缘；离水面远时 = 水面线）。
func get_mirror_line_y() -> float:
	return _mirror_y


## 当前帧的下沿数据：{ top_row, bottom_row, shifts }；空字典 = 没扫到（按水面线镜像）。
## shifts[列] = 这一列下沿比最高那列低多少行（贴图 px），列按贴图坐标（不管 flip_h）。
func get_contact_info() -> Dictionary:
	return _contact


## 不带位移时，倒影应有的全局变换：源的全局变换沿镜面线镜像。
func get_mirrored_transform() -> Transform2D:
	if _source == null:
		return global_transform
	var mirror := Transform2D(Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(0.0, 2.0 * _mirror_y))
	return mirror * _source.global_transform


func _sync() -> void:
	if _source == null or not is_instance_valid(_source):
		visible = false
		return
	visible = _source.is_visible_in_tree()
	if sprite_frames != _source.sprite_frames:
		sprite_frames = _source.sprite_frames
	if animation != _source.animation:
		animation = _source.animation
	frame = _source.frame
	_push_region()
	flip_h = _source.flip_h
	flip_v = _source.flip_v
	offset = _source.offset
	centered = _source.centered
	_update_contact()
	var w := TAU / maxf(drift_period_seconds, 0.1)
	var drift := Vector2(sin(_time * w) * drift_pixels.x, sin(_time * w * 0.71 + 1.3) * drift_pixels.y)
	global_transform = Transform2D(0.0, drift) * get_mirrored_transform()


## 当前帧是图集里的一块时，把它的 UV 范围交给 shader，扭曲和毛边就不会采到隔壁帧。
func _push_region() -> void:
	var mat := material as ShaderMaterial
	if mat == null or sprite_frames == null or not sprite_frames.has_animation(animation):
		return
	var region := Vector4(0.0, 0.0, 1.0, 1.0)
	var atlas_tex := sprite_frames.get_frame_texture(animation, frame) as AtlasTexture
	if atlas_tex != null and atlas_tex.atlas != null:
		var size := atlas_tex.atlas.get_size()
		var r := atlas_tex.region
		region = Vector4(r.position.x / size.x, r.position.y / size.y, r.end.x / size.x, r.end.y / size.y)
	if region != _region_uv:
		_region_uv = region
		mat.set_shader_parameter(&"region_uv", region)


# --- 贴脚 ---------------------------------------------------------------------------

func _update_contact() -> void:
	var mat := material as ShaderMaterial
	var tex: Texture2D = null
	if sprite_frames != null and sprite_frames.has_animation(animation):
		tex = sprite_frames.get_frame_texture(animation, frame)
	var info: Dictionary = _contact_for(tex) if tex != null else {}
	var frame_h := float(tex.get_height()) if tex != null else 0.0
	var use := false
	if not info.is_empty():
		var edge_row: float = float(info["top_row"]) + 1.0
		var feet_y := _row_to_global_y(float(info["bottom_row"]) + 1.0, frame_h)
		if absf(feet_y - water_line_y) <= contact_snap_px:
			use = true
			_mirror_y = _row_to_global_y(edge_row, frame_h)
			if mat != null:
				mat.set_shader_parameter(&"contact_row", edge_row)
	if not use:
		_mirror_y = water_line_y
		if mat != null and frame_h > 0.0:
			mat.set_shader_parameter(&"contact_row", _global_y_to_row(water_line_y, frame_h))
	_contact = info if use else {}
	if mat == null:
		return
	mat.set_shader_parameter(&"use_profile", use)
	mat.set_shader_parameter(&"texel_world", absf(_source.global_transform.get_scale().y))
	var profile: Texture2D = info.get("profile") if use else null
	if profile != _profile_bound:
		_profile_bound = profile
		mat.set_shader_parameter(&"contact_profile", profile)


## 源贴图里的行（贴图 px，可带小数）→ 世界 y。
func _row_to_global_y(row: float, frame_h: float) -> float:
	var local_y := row + _source.offset.y - (frame_h * 0.5 if _source.centered else 0.0)
	return _source.to_global(Vector2(0.0, local_y)).y


func _global_y_to_row(y: float, frame_h: float) -> float:
	var local_y := _source.to_local(Vector2(_source.global_position.x, y)).y
	return local_y - _source.offset.y + (frame_h * 0.5 if _source.centered else 0.0)


func _prewarm(frames: SpriteFrames) -> void:
	if frames == null:
		return
	for anim in prewarm_animations:
		if not frames.has_animation(anim):
			continue
		for i in frames.get_frame_count(anim):
			_contact_for(frames.get_frame_texture(anim, i))


func _contact_for(tex: Texture2D) -> Dictionary:
	if _contact_cache.has(tex):
		return _contact_cache[tex]
	var info := _measure_contact(tex)
	_contact_cache[tex] = info
	return info


## 扫一帧：每列最低的不透明像素 → 裙边曲线。返回
## { top_row, bottom_row, shifts: PackedFloat32Array, profile: ImageTexture }，扫不到返回 {}。
func _measure_contact(tex: Texture2D) -> Dictionary:
	var img: Image = null
	var region := Rect2i(Vector2i.ZERO, Vector2i(tex.get_size()))
	var atlas_tex := tex as AtlasTexture
	if atlas_tex != null and atlas_tex.atlas != null:
		img = _image_of(atlas_tex.atlas)
		region = Rect2i(atlas_tex.region)
	else:
		img = _image_of(tex)
	if img == null:
		return {}
	var w := region.size.x
	var h := region.size.y
	var data := img.get_data()
	var stride := img.get_width() * 4
	var thr := int(contact_alpha * 255.0)
	var stop := maxi(-1, h - 1 - contact_scan_rows)
	var bottoms := PackedInt32Array()
	bottoms.resize(w)
	var lowest := -1
	for x in w:
		bottoms[x] = -1
		var base := region.position.y * stride + (region.position.x + x) * 4 + 3
		for y in range(h - 1, stop, -1):
			if data[base + y * stride] >= thr:
				bottoms[x] = y
				lowest = maxi(lowest, y)
				break
	if lowest < 0:
		return {}
	# 裙边列：下沿离最低点不太远、和左右连续的；其余列沿用左右最近那列裙边。
	var floor_row := lowest - contact_band_rows
	var is_hem := PackedByteArray()
	is_hem.resize(w)
	for x in w:
		var b := bottoms[x]
		var ok := b >= floor_row
		for nx in [x - 2, x + 2]:
			if ok and nx >= 0 and nx < w and absi(bottoms[nx] - b) > contact_max_slope_rows:
				ok = false
		is_hem[x] = 1 if ok else 0
	var left_val := PackedFloat32Array()
	var left_dist := PackedInt32Array()
	left_val.resize(w)
	left_dist.resize(w)
	var val := -1.0
	var dist := 0
	for x in w:
		if is_hem[x] == 1:
			val = float(bottoms[x])
			dist = 0
		else:
			dist += 1
		left_val[x] = val
		left_dist[x] = dist
	var rows := PackedFloat32Array()
	rows.resize(w)
	val = -1.0
	dist = 0
	for x in range(w - 1, -1, -1):
		if is_hem[x] == 1:
			val = float(bottoms[x])
			dist = 0
		else:
			dist += 1
		if left_val[x] < 0.0 or (val >= 0.0 and dist < left_dist[x]):
			rows[x] = val
		else:
			rows[x] = left_val[x]
	var smoothed := PackedFloat32Array()
	smoothed.resize(w)
	var top := float(lowest)
	for x in w:
		var sum := 0.0
		var n := 0
		for k in range(-contact_smooth_columns, contact_smooth_columns + 1):
			var xx := clampi(x + k, 0, w - 1)
			sum += rows[xx]
			n += 1
		smoothed[x] = sum / float(n)
		top = minf(top, smoothed[x])
	var shifts := PackedFloat32Array()
	shifts.resize(w)
	var profile_img := Image.create(w, 1, false, Image.FORMAT_RF)
	for x in w:
		shifts[x] = smoothed[x] - top
		profile_img.set_pixel(x, 0, Color(shifts[x], 0.0, 0.0))
	return {
		"top_row": top,
		"bottom_row": float(lowest),
		"shifts": shifts,
		"profile": ImageTexture.create_from_image(profile_img),
	}


func _image_of(tex: Texture2D) -> Image:
	if _image_cache.has(tex):
		return _image_cache[tex]
	var img := tex.get_image()
	if img != null:
		if img.is_compressed():
			img.decompress()
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
	_image_cache[tex] = img
	return img
