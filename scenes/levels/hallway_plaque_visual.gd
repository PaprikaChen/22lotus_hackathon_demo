extends Node2D
## 游廊陷阱 A 的匾额画面（HALLWAY_CHASE_DESIGN §12）。挂在 PeriodicHazard
## 下面，取代它自带的方块闸门（GateVisual 由关卡隐藏）。画的是美术给的
## plaque.png（两根红绳吊着的「家范」匾）。
##
## 只读陷阱的相位来画，不改任何判定：危险相位里匾额始终压在地上。
## 一个周期（默认 2 秒，安全 0.5、预告 0.25）里的样子（2026-12-17 用户定：
## 不碎、不倒带，就是一遍一遍往下砸）：
##   [0, 安全-预告)        从地上升起，越升越慢
##   [安全-预告, 安全)      挂着抖动 + 偏橙（预告）
##   [安全, 安全+砸下)      砸下（越落越快），落地扬一下尘土
##   其余时间              压在地上
## 神之力把相位钉住时，画面也钉住、不抖。家丁死后（is_stopped）匾额落在地上，
## 匾身中间那一块就是收尾要捡的发光碎片（2026-12-15 用户定）：
## 它的亮度由 glow_source 给（关卡接到 DreamExit 的浮现淡入上），捡起时
## take_glow_piece() 让那一块从匾上缺掉。

const PLAQUE_TEX: Texture2D = preload("res://assets/art/sprites/interactables/hallway_chase/plaque.png")
## 贴图里匾身的轮廓（贴图像素坐标），碎块从它切出来。
const BOARD_OUTLINE: Array = [
	Vector2(6, 372), Vector2(62, 372), Vector2(102, 376), Vector2(142, 385),
	Vector2(182, 395), Vector2(222, 408), Vector2(262, 423), Vector2(302, 442),
	Vector2(342, 468), Vector2(362, 489), Vector2(362, 652), Vector2(355, 667),
	Vector2(322, 651), Vector2(302, 627), Vector2(262, 606), Vector2(222, 587),
	Vector2(182, 574), Vector2(142, 563), Vector2(102, 557), Vector2(62, 550),
	Vector2(22, 541), Vector2(4, 540)]
## 匾身左右范围、上沿和下沿之间的折点高度（贴图像素），碎片切缝按这个比例落。
const BOARD_X0: float = 4.0
const BOARD_X1: float = 362.0
const BOARD_MID_Y: float = 520.0
## 贴图在本地坐标里的偏移：匾身横向居中在陷阱中线，最低点（右下角）贴地。
const TEX_OFFSET := Vector2(-183.0, -667.0)
## 绳子只到匾身上沿为止（家丁死后匾身分块画时，绳子单独画这一截）。
const ROPE_BOTTOM: float = 372.0
## 挂起时离地的高度（只是画面）。陷阱自带的 gate_raise_height（360）会让匾身顶到画面外，看不清预告。
const HANG_HEIGHT: float = 240.0

## 砸下用的秒数（只是画面，判定在相位切到危险的那一刻就生效）。
const FALL_SECONDS: float = 0.12
## 落地尘土扬起到散尽的秒数。
const DUST_SECONDS: float = 0.55
## 旧的倒带时长，只给环境循环 hallway_rewind_ambience 用（目前关卡里隐藏着）。
const REWIND_TAIL: float = 0.25
const WARN_TINT := Color(1.0, 0.78, 0.6)
const DUST := Color(0.82, 0.78, 0.7)
const TELEGRAPH_JITTER: float = 3.0
const DUST_PUFFS: int = 9
## 收尾碎片的切缝（占匾身宽度的比例）：上沿、中段折点、下沿，像真的断口。
const GLOW_CUT_LEFT: Array = [0.4, 0.45, 0.38]
const GLOW_CUT_RIGHT: Array = [0.6, 0.57, 0.63]
const GLOW_COLOR := Color(0.95, 0.75, 0.3)

## 返回 0..1：发光碎片的亮度。关卡设置。
var glow_source: Callable
var _glow_taken: bool = false
var _trap: Node = null
var _last_t: float = -1.0
var _jitter: float = 0.0
## [其余匾身, 发光碎片]，每块 {polys 本地轮廓列表, uvs 对应贴图坐标列表, center 重心}
var _parts: Array[Dictionary] = []


func _ready() -> void:
	_trap = get_parent()


func _process(_delta: float) -> void:
	var t: float = _trap.get_cycle_time()
	var moving := not is_equal_approx(t, _last_t)
	_last_t = t
	_jitter = randf_range(-TELEGRAPH_JITTER, TELEGRAPH_JITTER) \
		if moving and _trap.is_telegraphing() else 0.0
	queue_redraw()


## 发光碎片在匾额落地时贴地的那个点（世界坐标），收尾碎片和触发区放这里。
func get_glow_piece_ground_point() -> Vector2:
	if _parts.is_empty():
		_build_parts()
	return to_global(Vector2((_parts[1].center as Vector2).x, 0.0))


## 玩家捡起了发光碎片：这一块从匾上缺掉。
func take_glow_piece() -> void:
	_glow_taken = true


func is_glow_piece_taken() -> bool:
	return _glow_taken


func reset_glow_piece() -> void:
	_glow_taken = false


## 匾额压在地上（危险相位里砸下之后，或家丁死后）。
func is_down() -> bool:
	if _trap.is_stopped():
		return true
	return _trap.get_cycle_time() >= _trap.safe_duration + FALL_SECONDS


func _cut_line(c: Array) -> PackedVector2Array:
	var w := BOARD_X1 - BOARD_X0
	return PackedVector2Array([
		Vector2(BOARD_X0 + w * float(c[0]), 330.0),
		Vector2(BOARD_X0 + w * float(c[1]), BOARD_MID_Y),
		Vector2(BOARD_X0 + w * float(c[2]), 700.0)])


func _build_parts() -> void:
	_parts.clear()
	var board := PackedVector2Array()
	for v: Vector2 in BOARD_OUTLINE:
		board.append(v)
	var l := _cut_line(GLOW_CUT_LEFT)
	var r := _cut_line(GLOW_CUT_RIGHT)
	var chip := PackedVector2Array([l[0], r[0], r[1], r[2], l[2], l[1]])
	_parts.append(_make_part(Geometry2D.clip_polygons(board, chip)))
	_parts.append(_make_part(Geometry2D.intersect_polygons(board, chip)))


func _make_part(polys: Array[PackedVector2Array]) -> Dictionary:
	var tex_size := PLAQUE_TEX.get_size()
	var center := Vector2.ZERO
	var n := 0
	var locals: Array[PackedVector2Array] = []
	var uvs: Array[PackedVector2Array] = []
	for poly in polys:
		var local := PackedVector2Array()
		var uv := PackedVector2Array()
		for p in poly:
			local.append(p + TEX_OFFSET)
			uv.append(p / tex_size)
			center += p + TEX_OFFSET
			n += 1
		locals.append(local)
		uvs.append(uv)
	return {"polys": locals, "uvs": uvs, "center": center / maxf(float(n), 1.0)}


func _draw() -> void:
	if _parts.is_empty():
		_build_parts()
	if _trap.is_stopped():
		_draw_fallen()
		return
	var safe: float = _trap.safe_duration
	var tele: float = _trap.telegraph_duration
	var t: float = _trap.get_cycle_time()
	var lift := 0.0 # 0 = 在地上，1 = 挂在最高处
	var warn := false
	if t < safe - tele:
		var u := 1.0 - t / maxf(safe - tele, 0.001)
		lift = 1.0 - u * u
	elif t < safe:
		lift = 1.0
		warn = true
	elif t < safe + FALL_SECONDS:
		var u := (t - safe) / FALL_SECONDS
		lift = 1.0 - u * u
	draw_texture(PLAQUE_TEX, Vector2(_jitter, -lift * HANG_HEIGHT) + TEX_OFFSET,
		WARN_TINT if warn else Color.WHITE)

	var since := t - safe - FALL_SECONDS
	if since >= 0.0 and since < DUST_SECONDS:
		var dust := since / DUST_SECONDS # 0 = 刚扬起，1 = 散尽
		var width := BOARD_X1 - BOARD_X0
		var radius := 18.0 * (1.0 - 0.5 * dust)
		var col := Color(DUST, 0.85 * (1.0 - dust))
		for j in DUST_PUFFS:
			var a := PI * float(j) / float(DUST_PUFFS - 1)
			var reach := 0.25 + 0.75 * dust
			var p := Vector2(cos(a) * (width * 0.5 + 60.0) * reach, -sin(a) * 70.0 * reach - 8.0)
			draw_circle(p, radius, col)


## 家丁死后：匾额落在地上，发光碎片那一块亮起；捡走后那一块缺掉。
func _draw_fallen() -> void:
	var w := PLAQUE_TEX.get_size().x
	draw_texture_rect_region(PLAQUE_TEX, Rect2(TEX_OFFSET, Vector2(w, ROPE_BOTTOM)),
		Rect2(0, 0, w, ROPE_BOTTOM))
	_draw_part(_parts[0], 0.0)
	if _glow_taken:
		return
	var glow := 0.0
	if glow_source.is_valid():
		glow = clampf(float(glow_source.call()), 0.0, 1.0)
	_draw_part(_parts[1], glow)


func _draw_part(part: Dictionary, glow: float) -> void:
	var polys: Array[PackedVector2Array] = part.polys
	var uvs: Array[PackedVector2Array] = part.uvs
	for i in polys.size():
		draw_colored_polygon(polys[i], Color.WHITE, uvs[i], PLAQUE_TEX)
		if glow > 0.0:
			draw_colored_polygon(polys[i], Color(GLOW_COLOR, glow * 0.55))
			var closed := polys[i].duplicate()
			closed.append(polys[i][0])
			draw_polyline(closed, Color(1.0, 0.92, 0.6, glow), 2.0 + 3.0 * glow)
