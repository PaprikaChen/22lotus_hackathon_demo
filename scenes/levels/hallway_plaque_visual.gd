extends Node2D
## 游廊陷阱 A 的匾额灰盒画面（HALLWAY_CHASE_DESIGN §12）。挂在 PeriodicHazard
## 下面，取代它自带的方块闸门（GateVisual 由关卡隐藏）。
##
## 只读陷阱的相位来画，不改任何判定：危险相位里匾额（或它的碎块）始终在地上，
## 碎块只在匾额原宽度附近散开，所见即判定。
## 一个周期（默认 2 秒，安全 0.5、预告 0.25）里的样子：
##   [0, 安全-预告)        完整的匾额沿砸下的曲线倒着升上去，拼缝渐渐合上
##   [安全-预告, 安全)      挂着，抖动 + 边框变橙（预告）
##   [安全, 安全+砸下)      砸下（越落越快）
##   落地                  碎成 PIECES 块弹开、翻滚、滑停；尘土扬起散开
##   周期最后 REWIND_TAIL 秒  倒带：碎块沿原轨迹飞回、拼成完整的匾额，尘土收回
##   （正放慢、倒带快：和环境循环 hallway_rewind_ambience 用同一条时间轴）
## 神之力把相位钉住时，画面也钉住、不抖。家丁死后（is_stopped）停在碎了一地、
## 尘土落定，其中 GLOW_PIECE 那块就是收尾要捡的发光碎片（2026-12-15 用户定）：
## 它的亮度由 glow_source 给（关卡接到 DreamExit 的浮现淡入上），捡起时
## take_glow_piece() 让它消失。匾上的字归用户，这里只画三块金色占位。

## 砸下用的秒数（只是画面，判定在相位切到危险的那一刻就生效）。
const FALL_SECONDS: float = 0.12
## 尘土扬起到散开用的秒数（正放）。
const DUST_SECONDS: float = 0.55
## 周期末尾倒带的秒数：碎块拼回、尘土收回；环境循环也在这时开始倒带。
const REWIND_TAIL: float = 0.25
## 碎块从弹开到滑停的秒数（正放）。
const SHATTER_SECONDS: float = 0.45
const PLAQUE_HEIGHT: float = 96.0
const G: float = 2400.0
const WOOD := Color(0.42, 0.22, 0.14)
const GOLD := Color(0.82, 0.64, 0.3)
const WARN := Color(0.95, 0.55, 0.2)
const DUST := Color(0.82, 0.78, 0.7)
const INK := Color(0.12, 0.08, 0.06)
const TELEGRAPH_JITTER: float = 3.0
const DUST_PUFFS: int = 9
## 拼缝的位置（占匾额宽度的比例）：上沿、中段折点、下沿，不是直线，像真的断口。
const CUTS: Array = [
	[0.2, 0.16, 0.23], [0.4, 0.45, 0.38], [0.6, 0.57, 0.63], [0.79, 0.83, 0.77]]
## 每块碎片：弹起速度（px/s）、水平速度、落定的转角。
const PIECE_MOTION: Array = [
	[230.0, -240.0, -0.32], [300.0, -100.0, 0.22], [190.0, 20.0, -0.12],
	[280.0, 125.0, 0.28], [220.0, 245.0, -0.36]]

## 收尾时发光、被捡走的那块（从左数，0 起）。
const GLOW_PIECE: int = 2
const GLOW_COLOR := Color(0.95, 0.75, 0.3)

## 返回 0..1：GLOW_PIECE 发光的程度。关卡设置。
var glow_source: Callable
var _glow_taken: bool = false
var _trap: Node = null
var _last_t: float = -1.0
var _jitter: float = 0.0
var _built_width: float = -1.0
## 每块：{poly 以重心为原点的轮廓, center 拼好时的重心, gold 金色块裁剪后的轮廓}
var _pieces: Array[Dictionary] = []
var _seams: Array[PackedVector2Array] = []


func _ready() -> void:
	_trap = get_parent()


func _process(_delta: float) -> void:
	var t: float = _trap.get_cycle_time()
	var moving := not is_equal_approx(t, _last_t)
	_last_t = t
	_jitter = randf_range(-TELEGRAPH_JITTER, TELEGRAPH_JITTER) \
		if moving and _trap.is_telegraphing() else 0.0
	queue_redraw()


## 0 = 拼好，SHATTER_SECONDS = 散落停住。不在碎开阶段时返回 -1。
func get_shatter_seconds() -> float:
	if _trap.is_stopped():
		return SHATTER_SECONDS
	var t: float = _trap.get_cycle_time()
	var period: float = _trap.cycle_period
	var impact: float = _trap.safe_duration + FALL_SECONDS
	if t < impact:
		return -1.0
	if t >= period - REWIND_TAIL:
		return SHATTER_SECONDS * (period - t) / REWIND_TAIL # 倒带：碎块飞回
	return minf(t - impact, SHATTER_SECONDS)


## GLOW_PIECE 落定后贴地的那个点（世界坐标），收尾碎片和触发区放这里。
func get_glow_piece_ground_point() -> Vector2:
	if _pieces.is_empty():
		_build_pieces(_trap.get_zone_width() * 0.96)
	var pose: Array = _piece_pose(GLOW_PIECE, SHATTER_SECONDS)
	return to_global(Vector2((pose[0] as Vector2).x, 0.0))


## 玩家捡起了发光碎片：这一块从地上消失。
func take_glow_piece() -> void:
	_glow_taken = true


func is_glow_piece_taken() -> bool:
	return _glow_taken


func reset_glow_piece() -> void:
	_glow_taken = false


func is_shattered() -> bool:
	return get_shatter_seconds() > 0.0


func _build_pieces(width: float) -> void:
	_built_width = width
	_pieces.clear()
	_seams.clear()
	var h := PLAQUE_HEIGHT
	var top := -h
	var cut_lines: Array[PackedVector2Array] = []
	cut_lines.append(PackedVector2Array([Vector2(-width * 0.5, top), Vector2(-width * 0.5, top + h * 0.5), Vector2(-width * 0.5, 0)]))
	for c: Array in CUTS:
		var line := PackedVector2Array([
			Vector2(width * (float(c[0]) - 0.5), top),
			Vector2(width * (float(c[1]) - 0.5), top + h * 0.5),
			Vector2(width * (float(c[2]) - 0.5), 0)])
		cut_lines.append(line)
		_seams.append(line)
	cut_lines.append(PackedVector2Array([Vector2(width * 0.5, top), Vector2(width * 0.5, top + h * 0.5), Vector2(width * 0.5, 0)]))
	var golds: Array[PackedVector2Array] = []
	for k in 3:
		var cw := h * 0.42
		var gx := -width * 0.5 + width * (0.28 + 0.22 * k) - cw * 0.5
		var gy := top + h * 0.29
		golds.append(PackedVector2Array([Vector2(gx, gy), Vector2(gx + cw, gy), Vector2(gx + cw, gy + cw), Vector2(gx, gy + cw)]))
	for i in cut_lines.size() - 1:
		var left: PackedVector2Array = cut_lines[i]
		var right: PackedVector2Array = cut_lines[i + 1]
		var poly := PackedVector2Array([left[0], right[0], right[1], right[2], left[2], left[1]])
		var center := Vector2.ZERO
		for p in poly:
			center += p
		center /= float(poly.size())
		var local := PackedVector2Array()
		for p in poly:
			local.append(p - center)
		var gold_parts: Array[PackedVector2Array] = []
		for g in golds:
			for part in Geometry2D.intersect_polygons(poly, g):
				var lp := PackedVector2Array()
				for p in part:
					lp.append(p - center)
				gold_parts.append(lp)
		_pieces.append({"poly": local, "center": center, "gold": gold_parts})


func _draw() -> void:
	var period: float = _trap.cycle_period
	var safe: float = _trap.safe_duration
	var tele: float = _trap.telegraph_duration
	var raise: float = _trap.gate_raise_height
	var width: float = _trap.get_zone_width() * 0.96
	if not is_equal_approx(width, _built_width):
		_build_pieces(width)
	var t: float = _trap.get_cycle_time()

	var shatter := get_shatter_seconds()
	var dust := 0.0 # 0 = 没有，1 = 散到最开
	if not _trap.is_stopped() and t >= safe + FALL_SECONDS:
		var since := t - safe - FALL_SECONDS
		dust = minf(clampf(since / DUST_SECONDS, 0.0, 1.0), clampf((period - t) / REWIND_TAIL, 0.0, 1.0))

	if shatter > 0.0:
		_draw_pieces(shatter)
	else:
		var lift := 0.0 # 0 = 在地上，1 = 挂在最高处
		var seam := 0.0
		var warn := false
		if t < safe - tele:
			var u := 1.0 - t / maxf(safe - tele, 0.001) # 倒放：u 从 1 走到 0
			lift = 1.0 - u * u
			seam = u
		elif t < safe:
			lift = 1.0
			warn = true
		elif t < safe + FALL_SECONDS:
			var u := (t - safe) / FALL_SECONDS
			lift = 1.0 - u * u
		else:
			seam = 1.0 # 刚拼回 / 刚触地那一帧
		_draw_whole(Vector2(_jitter, -lift * raise), warn, seam)

	if dust > 0.01:
		var r := 18.0 * (1.0 - 0.5 * dust)
		var col := Color(DUST, 0.85 * (1.0 - 0.6 * dust))
		for j in DUST_PUFFS:
			var a := PI * float(j) / float(DUST_PUFFS - 1)
			var reach := (0.25 + 0.75 * dust)
			var p := Vector2(cos(a) * (width * 0.5 + 60.0) * reach, -sin(a) * 70.0 * reach - 8.0)
			draw_circle(p, r, col)


func _draw_whole(offset: Vector2, warn: bool, seam: float) -> void:
	for pc: Dictionary in _pieces:
		_draw_piece(pc, offset + (pc.center as Vector2), 0.0, false)
	var w := _built_width
	var rect := Rect2(offset + Vector2(-w * 0.5, -PLAQUE_HEIGHT), Vector2(w, PLAQUE_HEIGHT))
	draw_rect(rect, WARN if warn else GOLD, false, 6.0)
	if seam > 0.01:
		for line in _seams:
			var moved := PackedVector2Array()
			for p in line:
				moved.append(p + offset)
			draw_polyline(moved, Color(INK, seam), 3.0)


## 第 i 块在碎开 s 秒后的 [重心位置, 转角]（匾额本地坐标）。
func _piece_pose(i: int, s: float) -> Array:
	var pc: Dictionary = _pieces[i]
	var m: Array = PIECE_MOTION[i % PIECE_MOTION.size()]
	var vy: float = m[0]
	var vx: float = m[1]
	var rot_end: float = m[2]
	var fly := 2.0 * vy / G
	var center: Vector2 = pc.center
	# 落定时转了 rot_end，让最低的角刚好贴地。
	var lowest := -INF
	for v: Vector2 in pc.poly:
		lowest = maxf(lowest, v.rotated(rot_end).y)
	var rest_drop := -lowest - center.y
	if s < fly:
		var u := s / fly
		return [center + Vector2(vx * s, -vy * s + 0.5 * G * s * s + rest_drop * u), rot_end * u]
	var slide := minf(s - fly, 0.12)
	return [center + Vector2(vx * fly + vx * 0.35 * (slide - slide * slide / 0.24), rest_drop), rot_end]


## s：碎开后的秒数（0 = 刚拼好，SHATTER_SECONDS = 停住）。
func _draw_pieces(s: float) -> void:
	var glow := 0.0
	if _trap.is_stopped() and glow_source.is_valid():
		glow = clampf(float(glow_source.call()), 0.0, 1.0)
	for i in _pieces.size():
		var is_glow: bool = i == GLOW_PIECE and _trap.is_stopped()
		if is_glow and _glow_taken:
			continue
		var pose: Array = _piece_pose(i, s)
		_draw_piece(_pieces[i], pose[0], pose[1], true, glow if is_glow else 0.0)


func _draw_piece(pc: Dictionary, pos: Vector2, rot: float, outlined: bool, glow: float = 0.0) -> void:
	draw_set_transform(pos, rot, Vector2.ONE)
	var poly: PackedVector2Array = pc.poly
	draw_colored_polygon(poly, WOOD.lerp(GLOW_COLOR, glow * 0.75))
	for g: PackedVector2Array in pc.gold:
		draw_colored_polygon(g, GOLD.lerp(Color(1.0, 0.95, 0.75), glow))
	if outlined:
		var closed := poly.duplicate()
		closed.append(poly[0])
		draw_polyline(closed, GOLD.lerp(Color(1.0, 0.92, 0.6), glow), 3.0 + 2.0 * glow)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
