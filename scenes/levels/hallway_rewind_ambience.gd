extends Node2D
## 游廊的倒放循环环境（HALLWAY_CHASE_DESIGN §12，灰盒）：花瓣、灯笼、水纹按
## 同一个时钟正放一遍、再原路倒放回去，周而复始。只是画面，不碰判定。
##
## · 神之力让整个循环暂停（2026-12-15 用户定）：开招后 pause_ramp_seconds 内
##   逐渐慢下直到停住（和匾额、家丁同步），收招立即恢复。
## · stop_loop()：家丁死后循环停止，时间重新往前走——花瓣继续往下落到地上
##   停住，灯笼慢慢停摆，水纹平息。
## · 画在墙前、人后；只画镜头附近的花瓣。终稿的花瓣、灯笼都是美术的静态图，
##   这里用色块代替。

## 正放半程的秒数（正放 + 倒放 = 两倍）。关卡按匾额周期下发。
var half_period: float = 2.0

const PETAL_SPACING: float = 110.0
const LANTERN_SPACING: float = 760.0
const LANTERN_HANG_ABOVE_FLOOR: float = 330.0
const LANTERN_CORD: float = 56.0
const LANTERN_SWING_DEG: float = 16.0
const PETAL_COLOR := Color(0.93, 0.6, 0.66)
const LANTERN_COLOR := Color(0.78, 0.22, 0.16)
const RIPPLE_COLOR := Color(0.82, 0.9, 0.95, 0.8)
## 开神之力后多少秒内渐渐停住（关卡和匾额的渐慢设成一样）。
var pause_ramp_seconds: float = 0.6

## 只画镜头中心左右这么远的花瓣（px）。
const DRAW_MARGIN: float = 1100.0

var _clock: float = 0.0
var _stopping: bool = false
var _stopped_phase: float = 0.0
var _settle: float = 1.0 # 1 = 循环里，0 = 已平静（灯笼停摆、水纹消失）
var _petals: Array[Dictionary] = []
var _lanterns: PackedFloat32Array = PackedFloat32Array()
var _floor: Callable
var _river_left: float = 0.0
var _river_right: float = 0.0
var _river_y: float = 0.0
var _paused: bool = false
var _pause_started_msec: int = 0


func _ready() -> void:
	WorldTimeManager.slow_time_started.connect(_on_slow_started)
	WorldTimeManager.slow_time_ended.connect(_on_slow_ended)
	if WorldTimeManager.is_slow_time_active():
		_on_slow_started()
		_pause_started_msec -= int(pause_ramp_seconds * 1000.0) # 已经在神之力里：直接停住


func _on_slow_started() -> void:
	_paused = true
	_pause_started_msec = Time.get_ticks_msec()


func _on_slow_ended() -> void:
	_paused = false


## 1 = 正常走，0 = 停住。开神之力后按先快后慢的曲线从 1 降到 0。
func get_speed() -> float:
	if not _paused:
		return 1.0
	if pause_ramp_seconds <= 0.0:
		return 0.0
	var t := clampf((Time.get_ticks_msec() - _pause_started_msec) / 1000.0 / pause_ramp_seconds, 0.0, 1.0)
	return (1.0 - t) * (1.0 - t)


## floor_y_at(x) -> float 给地面高度；river_* 是水面范围（世界坐标）。
## avoid 是不放灯笼的 x 区间列表（Vector2(左, 右)），例如匾额那段。
func setup(length: float, floor_y_at: Callable, river_left: float, river_right: float,
		river_y: float, avoid: Array[Vector2]) -> void:
	_floor = floor_y_at
	_river_left = river_left
	_river_right = river_right
	_river_y = river_y
	var rng := RandomNumberGenerator.new()
	rng.seed = 2212 # 每次进关都一样：倒放的画面要可复现
	_petals.clear()
	var x := 80.0
	while x < length - 80.0:
		var x0 := x + rng.randf_range(-40.0, 40.0)
		var drift := rng.randf_range(60.0, 180.0)
		_petals.append({
			"x0": x0, "drift": drift,
			"y0": rng.randf_range(-140.0, -20.0),
			"y1": float(floor_y_at.call(x0 + drift)) - 6.0,
			"sway": rng.randf_range(10.0, 26.0),
			"waves": rng.randf_range(1.0, 2.5),
			"ph": rng.randf_range(0.0, TAU),
			"spin": rng.randf_range(-6.0, 6.0),
			"delay": rng.randf_range(0.0, 0.25),
		})
		x += PETAL_SPACING
	_lanterns.clear()
	var lx := 420.0
	while lx < length - 200.0:
		var blocked := false
		for r: Vector2 in avoid:
			if lx > r.x - 120.0 and lx < r.y + 120.0:
				blocked = true
		if not blocked:
			_lanterns.append(lx)
		lx += LANTERN_SPACING
	reset()


func reset() -> void:
	_clock = 0.0
	_stopping = false
	_settle = 1.0


## 家丁死后：循环停止，往后只正放、不再倒回去。
func stop_loop() -> void:
	if _stopping:
		return
	_stopping = true
	_stopped_phase = get_phase()


func is_looping() -> bool:
	return not _stopping


## 0..1：0 = 正放起点，1 = 正放终点（倒放时从 1 退回 0）。
func get_phase() -> float:
	if _stopping:
		return _stopped_phase
	return pingpong(_clock, half_period) / half_period


func _process(real_delta: float) -> void:
	var delta := real_delta * get_speed()
	if _stopping:
		_stopped_phase = minf(1.0, _stopped_phase + delta / half_period)
		_settle = maxf(0.0, _settle - delta / 1.5)
	else:
		_clock += delta
	queue_redraw()


func _draw() -> void:
	if not _floor.is_valid():
		return
	var phase := get_phase()
	var cam := get_viewport().get_camera_2d()
	var cx := cam.get_screen_center_position().x if cam != null else 0.0
	_draw_ripples(phase)
	_draw_lanterns(phase)
	_draw_petals(phase, cx)


func _draw_petals(phase: float, cam_x: float) -> void:
	for p: Dictionary in _petals:
		if absf(p.x0 - cam_x) > DRAW_MARGIN:
			continue
		var u := clampf((phase - p.delay) / (1.0 - p.delay), 0.0, 1.0)
		var pos := Vector2(
			p.x0 + p.drift * u + p.sway * sin(u * TAU * p.waves + p.ph),
			lerpf(p.y0, p.y1, u))
		draw_set_transform(pos, p.spin * u + p.ph, Vector2(1.0, 0.55))
		draw_circle(Vector2.ZERO, 7.0, PETAL_COLOR)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_lanterns(phase: float) -> void:
	var s := smoothstep(0.0, 1.0, phase)
	var ang := deg_to_rad(LANTERN_SWING_DEG) * (2.0 * s - 1.0) * _settle
	for lx in _lanterns:
		var top := Vector2(lx, float(_floor.call(lx)) - LANTERN_HANG_ABOVE_FLOOR)
		var end := top + Vector2(sin(ang), cos(ang)) * LANTERN_CORD
		draw_line(top, end, Color(0.15, 0.1, 0.08), 2.0)
		draw_set_transform(end + Vector2(sin(ang), cos(ang)) * 24.0, -ang, Vector2(1.0, 1.3))
		draw_circle(Vector2.ZERO, 20.0, LANTERN_COLOR)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ripples(phase: float) -> void:
	if _settle <= 0.01 or _river_right <= _river_left:
		return
	var col := Color(RIPPLE_COLOR, RIPPLE_COLOR.a * _settle)
	var span := _river_right - _river_left
	for row in 2:
		var y := _river_y + 22.0 + row * 18.0
		var shift := phase * 120.0 + row * 40.0
		var x := _river_left + fposmod(shift, 80.0)
		while x < _river_left + span - 30.0:
			draw_arc(Vector2(x, y), 14.0, PI * 1.15, PI * 1.85, 6, col, 2.0)
			x += 80.0
