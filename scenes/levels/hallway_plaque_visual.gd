extends Node2D
## 游廊陷阱 A 的匾额灰盒画面（HALLWAY_CHASE_DESIGN §12）。挂在 PeriodicHazard
## 下面，取代它自带的方块闸门（GateVisual 由关卡隐藏）。
##
## 只读陷阱的相位来画，不改任何判定：危险相位里匾额始终在地上，所见即判定。
## 一个周期（默认 2 秒，安全 0.5、预告 0.25）里的样子：
##   [0, 安全-预告)        倒放升回：沿砸下的曲线倒着升上去，裂纹合上
##   [安全-预告, 安全)      挂着，抖动 + 边框变橙（预告）
##   [安全, 安全+砸下)      砸下（越落越快）
##   落地后                尘土扬起散开 → 停一下 → 尘土倒着收回（倒放）
## 神之力把相位钉住时，画面也钉住、不抖。家丁死后（is_stopped）停在落地、
## 有裂纹、尘土落定。匾上的字归用户，这里只画三块金色占位。

## 砸下用的秒数（只是画面，判定在相位切到危险的那一刻就生效）。
const FALL_SECONDS: float = 0.12
## 尘土扬起到散尽、以及倒着收回各用的秒数。
const DUST_SECONDS: float = 0.55
const PLAQUE_HEIGHT: float = 96.0
const WOOD := Color(0.42, 0.22, 0.14)
const GOLD := Color(0.82, 0.64, 0.3)
const WARN := Color(0.95, 0.55, 0.2)
const DUST := Color(0.82, 0.78, 0.7)
const INK := Color(0.12, 0.08, 0.06)
const TELEGRAPH_JITTER: float = 3.0
const DUST_PUFFS: int = 9

var _trap: Node = null
var _last_t: float = -1.0
var _jitter: float = 0.0


func _ready() -> void:
	_trap = get_parent()


func _process(_delta: float) -> void:
	var t: float = _trap.get_cycle_time()
	var moving := not is_equal_approx(t, _last_t)
	_last_t = t
	_jitter = randf_range(-TELEGRAPH_JITTER, TELEGRAPH_JITTER) \
		if moving and _trap.is_telegraphing() else 0.0
	queue_redraw()


func _draw() -> void:
	var period: float = _trap.cycle_period
	var safe: float = _trap.safe_duration
	var tele: float = _trap.telegraph_duration
	var raise: float = _trap.gate_raise_height
	var width: float = _trap.get_zone_width() * 0.96
	var t: float = _trap.get_cycle_time()

	var lift := 0.0 # 0 = 在地上，1 = 挂在最高处
	var crack := 0.0
	var dust := 0.0 # 0 = 没有，1 = 散到最开
	var warn := false
	if _trap.is_stopped():
		crack = 1.0
	elif t < safe - tele:
		var u := 1.0 - t / maxf(safe - tele, 0.001) # 倒放：u 从 1 走到 0
		lift = 1.0 - u * u
		crack = u
	elif t < safe:
		lift = 1.0
		warn = true
	elif t < safe + FALL_SECONDS:
		var u := (t - safe) / FALL_SECONDS
		lift = 1.0 - u * u
	else:
		crack = 1.0
		var since := t - safe - FALL_SECONDS
		var until_end := period - t
		dust = minf(clampf(since / DUST_SECONDS, 0.0, 1.0), clampf(until_end / DUST_SECONDS, 0.0, 1.0))

	var bottom := -lift * raise
	var rect := Rect2(Vector2(-width * 0.5 + _jitter, bottom - PLAQUE_HEIGHT), Vector2(width, PLAQUE_HEIGHT))
	draw_rect(rect, WOOD)
	draw_rect(rect, WARN if warn else GOLD, false, 6.0)
	for k in 3:
		var cw := PLAQUE_HEIGHT * 0.42
		var cx := rect.position.x + width * (0.28 + 0.22 * k) - cw * 0.5
		draw_rect(Rect2(Vector2(cx, rect.position.y + PLAQUE_HEIGHT * 0.29), Vector2(cw, cw)), GOLD)
	if crack > 0.01:
		var c := Color(INK, crack)
		var x0 := rect.position.x + width * 0.4
		var y0 := rect.position.y
		draw_polyline(PackedVector2Array([Vector2(x0, y0), Vector2(x0 + 14, y0 + 30),
			Vector2(x0 - 6, y0 + 58), Vector2(x0 + 10, y0 + PLAQUE_HEIGHT)]), c, 4.0)
		draw_line(Vector2(x0 + 14, y0 + 30), Vector2(x0 + 44, y0 + 44), c, 3.0)
	if dust > 0.01:
		var r := 18.0 * (1.0 - 0.5 * dust)
		var col := Color(DUST, 0.85 * (1.0 - 0.6 * dust))
		for j in DUST_PUFFS:
			var a := PI * float(j) / float(DUST_PUFFS - 1)
			var reach := (0.25 + 0.75 * dust)
			var p := Vector2(cos(a) * (width * 0.5 + 60.0) * reach, -sin(a) * 70.0 * reach - 8.0)
			draw_circle(p, r, col)
