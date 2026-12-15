extends Node2D
## 游廊的倒放循环环境（HALLWAY_CHASE_DESIGN §12，灰盒）。只是画面，不碰判定。
##
## 怎么让人一眼看出“这是倒放”（2026-12-15 调研后用户选 A+B）：
##  A. 正放慢、倒带快：时间轴跟着匾额走。匾额砸下那一刻正放开始，正放约
##     1.25 秒；周期最后 rewind_tail 秒加下一周期匾额升回的那段一起倒带，约
##     0.5 秒（2.5 倍速）；匾额挂着预告时停在起点。不改匾额任何判定。
##  B. 只放“不可逆”的事，倒过来才显眼：花瓣从枝头落地、茶盏摔碎、水滴溅起
##     水花、灯笼冒烟散开。倒带时花瓣从地上飞回枝头、碎片拼回茶盏跳回桌上、
##     水花收回水滴飞回檐下、烟缩回灯笼。全部按物理正放算，倒带就是把同一
##     条轨迹倒着读，自然“先有果后有因”。
##
## · 神之力：时间轴读匾额的周期时间，匾额渐渐定住，这里也跟着渐渐停住。
## · stop_loop()（家丁死后）：匾额停了，这里改用自己的时钟把正放走完，然后
##   停在终点：花瓣、碎片都落在地上，烟散尽，水面平静。
## · 只画镜头附近的东西。花瓣、茶盏、灯笼等终稿都是美术的静态图，这里色块代替；
##   放哪些物件、意象是什么归用户定。

## 周期末尾倒带的秒数（关卡设成和匾额画面的尘土收回一致）。
var rewind_tail: float = 0.25
## 家丁死后（时间轴不再读匾额）神之力让循环渐停的秒数。
var pause_ramp_seconds: float = 0.6

const G: float = 2400.0 # 画面用的重力（px/s²）
const TWIG_SPACING: float = 380.0
const TWIG_ABOVE_FLOOR: float = 430.0
const PETALS_PER_TWIG: int = 4
const LANTERN_SPACING: float = 760.0
const LANTERN_HANG_ABOVE_FLOOR: float = 330.0
const LANTERN_CORD: float = 56.0
const CUP_SPACING: float = 1400.0
const TABLE_H: float = 46.0
const SHARDS: int = 7
const SPLASH_DROPLETS: int = 8
const DRIP_HEIGHT: float = 430.0
const PETAL_COLOR := Color(0.93, 0.6, 0.66)
const TWIG_COLOR := Color(0.24, 0.17, 0.13)
const LANTERN_COLOR := Color(0.78, 0.22, 0.16)
const SMOKE_COLOR := Color(0.86, 0.85, 0.83)
const CUP_COLOR := Color(0.72, 0.85, 0.8) # 青白瓷占位
const TABLE_COLOR := Color(0.3, 0.2, 0.14)
const WATER_COLOR := Color(0.82, 0.9, 0.95)
## 只画镜头中心左右这么远的东西（px）。
const DRAW_MARGIN: float = 1100.0

var _trap: Node = null
var _floor: Callable
var _river_left: float = 0.0
var _river_right: float = 0.0
var _surface_y: float = 0.0
var _twigs: Array[Vector2] = []
var _petals: Array[Dictionary] = []
var _lanterns: Array[Vector2] = []
var _cups: Array[Dictionary] = []
var _splashes: Array[Dictionary] = []

var _stopping: bool = false
var _stopped_f: float = 0.0
var _paused: bool = false
var _pause_started_msec: int = 0


func _ready() -> void:
	WorldTimeManager.slow_time_started.connect(_on_slow_started)
	WorldTimeManager.slow_time_ended.connect(_on_slow_ended)


## 时间轴跟这个 PeriodicHazard（匾额）走。
func bind_trap(trap: Node) -> void:
	_trap = trap


## floor_y_at(x) -> float 给地面高度；river_* 是水面范围（世界坐标）。
## avoid 是不放茶盏、灯笼的 x 区间（Vector2(左, 右)），例如匾额、花窗那段。
func setup(length: float, floor_y_at: Callable, river_left: float, river_right: float,
		river_y: float, avoid: Array[Vector2]) -> void:
	_floor = floor_y_at
	_river_left = river_left
	_river_right = river_right
	_surface_y = river_y + 20.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 2212 # 每次进关都一样：倒放的画面要可复现

	_twigs.clear()
	_petals.clear()
	var x := 200.0
	while x < length - 150.0:
		var tw := Vector2(x + rng.randf_range(-60.0, 60.0), float(floor_y_at.call(x)) - TWIG_ABOVE_FLOOR)
		_twigs.append(tw)
		for k in PETALS_PER_TWIG:
			var src := tw + Vector2(rng.randf_range(-34.0, 34.0), rng.randf_range(4.0, 22.0))
			var drift := rng.randf_range(40.0, 150.0)
			var land_x := src.x + drift
			var land_y: float = _surface_y if _in_river(land_x) else float(floor_y_at.call(land_x)) - 5.0
			_petals.append({
				"src": src, "land": Vector2(land_x, land_y),
				"t0": rng.randf_range(0.0, 0.35), "dur": rng.randf_range(0.55, 0.75),
				"sway": rng.randf_range(10.0, 24.0), "waves": rng.randf_range(1.0, 2.2),
				"ph": rng.randf_range(0.0, TAU), "spin": rng.randf_range(-7.0, 7.0),
			})
		x += TWIG_SPACING

	_lanterns.clear()
	var lx := 420.0
	while lx < length - 200.0:
		if not _blocked(avoid, lx, 120.0):
			_lanterns.append(Vector2(lx, float(floor_y_at.call(lx)) - LANTERN_HANG_ABOVE_FLOOR))
		lx += LANTERN_SPACING

	_cups.clear()
	var cx := 650.0 # 出生点和匾额之间放第一只，玩家一进关就能看到
	while cx < length - 300.0:
		if not _blocked(avoid, cx, 160.0) and not _in_river(cx):
			_cups.append(_make_cup(cx, float(floor_y_at.call(cx)), rng))
		cx += CUP_SPACING

	_splashes.clear()
	if river_right > river_left:
		var starts := [0.0, 0.1, 0.25]
		for k in starts.size():
			var sx := lerpf(river_left, river_right, (float(k) + 0.5) / float(starts.size()))
			var drops: Array[Vector2] = []
			for j in SPLASH_DROPLETS:
				drops.append(Vector2(rng.randf_range(-130.0, 130.0), rng.randf_range(240.0, 360.0)))
			_splashes.append({"x": sx, "t0": float(starts[k]), "drops": drops})
	reset()


func _in_river(x: float) -> bool:
	return _river_right > _river_left and x > _river_left - 40.0 and x < _river_right + 40.0


func _blocked(avoid: Array[Vector2], x: float, pad: float) -> bool:
	for r: Vector2 in avoid:
		if x > r.x - pad and x < r.y + pad:
			return true
	return false


func _make_cup(x: float, floor_y: float, rng: RandomNumberGenerator) -> Dictionary:
	var shards: Array[Dictionary] = []
	for j in SHARDS:
		var vy := rng.randf_range(180.0, 420.0)
		shards.append({"vx": rng.randf_range(-230.0, 230.0), "vy": vy, "fly": 2.0 * vy / G,
			"spin": rng.randf_range(-14.0, 14.0), "size": rng.randf_range(6.0, 11.0)})
	return {"x": x, "floor": floor_y, "shards": shards}


func reset() -> void:
	_stopping = false
	_stopped_f = 0.0


## 家丁死后：不再倒带，正放走完后停住。
func stop_loop() -> void:
	if _stopping:
		return
	_stopped_f = get_phase()
	_stopping = true


func is_looping() -> bool:
	return not _stopping


## 正放一遍有几秒（周期里从匾额砸下到开始倒带）。
func get_forward_seconds() -> float:
	if _trap == null:
		return 1.25
	return maxf(0.05, _trap.cycle_period - rewind_tail - _trap.safe_duration)


## 正在倒带（周期末尾 + 匾额升回那段）。
func is_rewinding() -> bool:
	if _stopping or _trap == null:
		return false
	var t: float = _trap.get_cycle_time()
	return t >= _trap.cycle_period - rewind_tail or t < _trap.safe_duration - _trap.telegraph_duration


## 0..1 的正放进度：0 = 起点（匾额挂着），1 = 正放终点。倒带时从 1 退回 0。
func get_phase() -> float:
	if _stopping or _trap == null:
		return _stopped_f
	var t: float = _trap.get_cycle_time()
	var period: float = _trap.cycle_period
	var safe: float = _trap.safe_duration
	var rise: float = maxf(0.0, safe - _trap.telegraph_duration)
	var fwd_end := period - rewind_tail
	if t >= safe and t < fwd_end:
		return (t - safe) / maxf(fwd_end - safe, 0.001)
	var rewind_len := rewind_tail + rise
	if t >= fwd_end:
		return 1.0 - (t - fwd_end) / maxf(rewind_len, 0.001)
	if t < rise:
		return 1.0 - (rewind_tail + t) / maxf(rewind_len, 0.001)
	return 0.0 # 匾额挂着、预告：停在起点


func _on_slow_started() -> void:
	_paused = true
	_pause_started_msec = Time.get_ticks_msec()


func _on_slow_ended() -> void:
	_paused = false


func _own_speed() -> float:
	if not _paused:
		return 1.0
	if pause_ramp_seconds <= 0.0:
		return 0.0
	var t := clampf((Time.get_ticks_msec() - _pause_started_msec) / 1000.0 / pause_ramp_seconds, 0.0, 1.0)
	return (1.0 - t) * (1.0 - t)


func _process(delta: float) -> void:
	if _stopping and _stopped_f < 1.0:
		_stopped_f = minf(1.0, _stopped_f + delta * _own_speed() / get_forward_seconds())
	queue_redraw()


# --- 画 --------------------------------------------------------------------------

func _draw() -> void:
	if not _floor.is_valid():
		return
	var s := get_phase() * get_forward_seconds() # 正放时间轴上的秒数
	var cam := get_viewport().get_camera_2d()
	var cx := cam.get_screen_center_position().x if cam != null else 0.0
	_draw_twigs(cx)
	_draw_splashes(s, cx)
	_draw_lanterns(s, cx)
	_draw_cups(s, cx)
	_draw_petals(s, cx)


func _near(x: float, cam_x: float) -> bool:
	return absf(x - cam_x) < DRAW_MARGIN


func _draw_twigs(cam_x: float) -> void:
	for tw in _twigs:
		if not _near(tw.x, cam_x):
			continue
		draw_line(tw + Vector2(-48, -26), tw + Vector2(40, 10), TWIG_COLOR, 4.0)
		draw_line(tw + Vector2(-6, -8), tw + Vector2(-20, 18), TWIG_COLOR, 3.0)
		draw_line(tw + Vector2(18, 1), tw + Vector2(30, 22), TWIG_COLOR, 3.0)


## 花瓣：挂在枝头 → 脱落、越落越快、左右飘 → 落地停住。
func _draw_petals(s: float, cam_x: float) -> void:
	for p: Dictionary in _petals:
		var src: Vector2 = p.src
		if not _near(src.x, cam_x):
			continue
		var u := clampf((s - p.t0) / p.dur, 0.0, 1.0)
		var land: Vector2 = p.land
		var pos := Vector2(
			lerpf(src.x, land.x, u) + p.sway * sin(u * TAU * p.waves + p.ph) * 4.0 * u * (1.0 - u),
			lerpf(src.y, land.y, pow(u, 1.6)))
		draw_set_transform(pos, p.ph + p.spin * u, Vector2(1.0, 0.55))
		draw_circle(Vector2.ZERO, 7.0, PETAL_COLOR)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 灯笼不摆了（摆动正反看都一样）。冒出的烟往上飘、变大、散淡；倒带时缩回去。
func _draw_lanterns(s: float, cam_x: float) -> void:
	for top in _lanterns:
		if not _near(top.x, cam_x):
			continue
		var body := top + Vector2(0, LANTERN_CORD + 24.0)
		for k in 6:
			var a := (s - 0.08 * float(k)) / 0.7
			if a <= 0.0 or a >= 1.0:
				continue
			var pos := body + Vector2(sin(a * 3.0 + float(k)) * 10.0 * a, -30.0 - a * 120.0)
			var alpha := 0.75 * (1.0 - a) * minf(1.0, a * 6.0)
			draw_circle(pos, 5.0 + 22.0 * a, Color(SMOKE_COLOR, alpha))
		draw_line(top, top + Vector2(0, LANTERN_CORD), Color(0.15, 0.1, 0.08), 2.0)
		draw_set_transform(body, 0.0, Vector2(1.0, 1.3))
		draw_circle(Vector2.ZERO, 20.0, LANTERN_COLOR)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 茶盏：匾额砸下震一下 → 倾倒、滑出桌沿、落地 → 摔成碎片四散、滑停。
func _draw_cups(s: float, cam_x: float) -> void:
	const TIP_START := 0.04
	const TIP_END := 0.14
	var fall_t := sqrt(2.0 * TABLE_H / G)
	var hit := TIP_END + fall_t
	for c: Dictionary in _cups:
		var x: float = c.x
		if not _near(x, cam_x):
			continue
		var fy: float = c.floor
		var top_y := fy - TABLE_H
		draw_rect(Rect2(x - 34, top_y, 68, 7), TABLE_COLOR)
		draw_rect(Rect2(x - 28, top_y + 7, 5, TABLE_H - 7), TABLE_COLOR)
		draw_rect(Rect2(x + 23, top_y + 7, 5, TABLE_H - 7), TABLE_COLOR)
		var edge := x + 30.0
		if s < hit:
			var pos := Vector2(x + 12.0, top_y)
			var rot := 0.0
			if s < TIP_START:
				pos.x += sin(s * 260.0) * 2.0 # 匾额砸下时一震
			elif s < TIP_END:
				var u := (s - TIP_START) / (TIP_END - TIP_START)
				pos.x = lerpf(x + 12.0, edge, u * u)
				rot = 0.5 * u
			else:
				var ft := s - TIP_END
				pos = Vector2(edge + 140.0 * ft, top_y + 0.5 * G * ft * ft)
				rot = 0.5 + 9.0 * ft
			_draw_cup(pos, rot)
			continue
		var tt := s - hit
		var origin := Vector2(edge + 140.0 * fall_t, fy)
		for sh: Dictionary in c.shards:
			var fly: float = sh.fly
			var vx: float = sh.vx
			var p: Vector2
			if tt < fly:
				p = origin + Vector2(vx * tt, -float(sh.vy) * tt + 0.5 * G * tt * tt)
			else:
				var slide := minf(tt - fly, 0.15)
				p = origin + Vector2(vx * fly + vx * 0.4 * (slide - slide * slide / 0.3), 0.0)
			var sz: float = sh.size
			draw_set_transform(p + Vector2(0, -sz * 0.4), float(sh.spin) * minf(tt, fly), Vector2.ONE)
			draw_colored_polygon(PackedVector2Array([Vector2(-sz, sz * 0.5), Vector2(sz, sz * 0.6),
				Vector2(sz * 0.2, -sz)]), CUP_COLOR)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 盏底中点在 pos，绕盏底转 rot。
func _draw_cup(pos: Vector2, rot: float) -> void:
	draw_set_transform(pos, rot, Vector2.ONE)
	draw_colored_polygon(PackedVector2Array([Vector2(-18, -24), Vector2(18, -24),
		Vector2(9, 0), Vector2(-9, 0)]), CUP_COLOR)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 水滴：从檐下落进河里 → 溅起一圈水珠落回 → 涟漪扩开、变淡。
func _draw_splashes(s: float, cam_x: float) -> void:
	var drop_t := sqrt(2.0 * DRIP_HEIGHT / G)
	for sp: Dictionary in _splashes:
		var x: float = sp.x
		if not _near(x, cam_x):
			continue
		var t := s - float(sp.t0)
		if t <= 0.0:
			continue
		if t < drop_t:
			draw_set_transform(Vector2(x, _surface_y - DRIP_HEIGHT + 0.5 * G * t * t), 0.0, Vector2(0.7, 1.3))
			draw_circle(Vector2.ZERO, 5.0, WATER_COLOR)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			continue
		var tt := t - drop_t
		for d: Vector2 in sp.drops:
			if tt < 2.0 * d.y / G:
				draw_circle(Vector2(x + d.x * tt, _surface_y - d.y * tt + 0.5 * G * tt * tt), 3.0, WATER_COLOR)
		for ring in 2:
			var a := (tt - 0.06 * float(ring)) / 0.32
			if a <= 0.0 or a >= 1.0:
				continue
			draw_set_transform(Vector2(x, _surface_y), 0.0, Vector2(1.0, 0.3))
			draw_arc(Vector2.ZERO, 8.0 + 70.0 * a, 0.0, TAU, 32, Color(WATER_COLOR, 0.85 * (1.0 - a)), 3.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
