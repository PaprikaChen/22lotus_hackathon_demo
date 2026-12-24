extends Node2D
## 游廊陷阱 A 的匾额画面（HALLWAY_CHASE_DESIGN §12）。挂在 PeriodicHazard
## 下面，取代它自带的方块闸门（GateVisual 由关卡隐藏）。画的是美术给的
## plaque.png（两根红绳吊着的「家范」匾）。
##
## 只读陷阱的相位来画。判定：危险相位里"砸中"看的是本节点自带的 HitArea
## （匾身轮廓，跟着画面一起落下），不是陷阱的整块 KillZone——画面上没碰到就不会死。
## 整块匾额（画面和判定）按 PLAQUE_SCALE 缩放；z_index 在人物之前，砸中时盖住人物，
## 家丁死后落地停住就退到人物后面，捡亮片时不挡丽娘。
## 一个周期（默认 2 秒，安全 0.5、预告 0.25）里的样子（2026-12-17 用户定：
## 不碎、不倒带，就是一遍一遍往下砸）：
##   [0, 安全-预告)        从地上升起，越升越慢
##   [安全-预告, 安全)      挂着抖动 + 偏橙（预告）
##   [安全, 安全+砸下)      砸下：从静止自由落体，越落越快（2026-12-18 用户定：要有重力感）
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
## 家丁死后匾身分块画时，绳子单独画：贴图这一行以上、去掉匾身的部分。
## 匾身上沿是斜的（左 372、右 489），只裁到 372 会把右边那根绳子切掉一截。
const ROPE_BOTTOM: float = 500.0
## 整块匾额（画面 + 判定轮廓）的缩放（2026-12-18 用户定 0.85）。
const PLAQUE_SCALE: float = 0.85
## 挂起时离地的高度（本地坐标，乘 PLAQUE_SCALE 才是世界像素：350 × 0.85 ≈ 298）。
## 2026-12-18 用户要求比原来（世界 240）再高一点。
const HANG_HEIGHT: float = 350.0
## 画在人物（z 0）之前；陷阱 A 在场景树里排在前景栏杆（z 1）之前，所以仍被栏杆挡住。
const PLAQUE_Z: int = 1
## 家丁死后落地停住时的层级（2026-12-24 用户定：捡亮片时匾额在角色后面）。
## 和人物同为 z 0，陷阱 A 在场景树里排在人物之前，所以画在人物后面。
const PLAQUE_Z_FALLEN: int = 0

## 砸下用的秒数：从挂起处静止自由落体落到地面（离地比例 = 1 − u²）。
const FALL_SECONDS: float = 0.3
## 判定轮廓比画出来的匾身往里收这么多（本地像素），擦边不算砸中。
const HIT_INSET: float = 4.0
## 旧的倒带时长，只给环境循环 hallway_rewind_ambience 用（目前关卡里隐藏着）。
const REWIND_TAIL: float = 0.25
const WARN_TINT := Color(1.0, 0.78, 0.6)
const TELEGRAPH_JITTER: float = 3.0
## 砸到地面后匾身震颤：持续秒数、最大幅度（本地像素，横向；竖向减半），越震越弱。
const SHUDDER_SECONDS: float = 0.35
const SHUDDER_JITTER: float = 5.0
## 收尾碎片的切缝（占匾身宽度的比例）：上沿、中段折点、下沿，像真的断口。
const GLOW_CUT_LEFT: Array = [0.4, 0.45, 0.38]
const GLOW_CUT_RIGHT: Array = [0.6, 0.57, 0.63]
const GLOW_COLOR := Color(0.95, 0.75, 0.3)

## 匾额砸到地面的那一刻（每周期一次）。关卡拿去震屏。
signal slammed

## 返回 0..1：发光碎片的亮度。关卡设置。
var glow_source: Callable
var _glow_taken: bool = false
var _trap: Node = null
var _last_t: float = -1.0
var _jitter := Vector2.ZERO
## [其余匾身, 发光碎片]，每块 {polys 本地轮廓列表, uvs 对应贴图坐标列表, center 重心}
var _parts: Array[Dictionary] = []
var _hit_area: Area2D = null
var _was_down: bool = false
## 绳子（贴图上部去掉匾身）：[{poly, uv}]，按需生成。
var _rope_parts: Array[Dictionary] = []
## 演出用：>= 0 时离地比例由关卡直接给（家丁击杀演出），不看陷阱相位；画整块匾、不画碎片。
var scripted_lift: float = -1.0
## 演出用：画面抖动幅度（本地像素），关卡每帧改。
var scripted_jitter: float = 0.0


func _ready() -> void:
	_trap = get_parent()
	scale = Vector2.ONE * PLAQUE_SCALE
	z_index = PLAQUE_Z
	# 在陷阱推进相位之后再挪判定轮廓：判定最多落后画面一帧，而且是偏高（偏安全）的一边。
	process_physics_priority = 1
	_build_hit_area()
	_trap.hit_area = _hit_area
	_was_down = is_down()


func _physics_process(_delta: float) -> void:
	_hit_area.position.y = -_lift() * HANG_HEIGHT
	var down := is_down()
	if down and not _was_down and not _trap.is_stopped():
		slammed.emit()
	_was_down = down


## 判定区：匾身轮廓（不含绳子），跟画面同一个本地坐标，所以一起缩放、一起落下。
func _build_hit_area() -> void:
	_hit_area = Area2D.new()
	_hit_area.name = "HitArea"
	_hit_area.monitorable = false
	var board := PackedVector2Array()
	for v: Vector2 in BOARD_OUTLINE:
		board.append(v + TEX_OFFSET)
	var shrunk := Geometry2D.offset_polygon(board, -HIT_INSET)
	var shape := CollisionPolygon2D.new()
	shape.polygon = shrunk[0] if not shrunk.is_empty() else board
	_hit_area.add_child(shape)
	add_child(_hit_area)


func get_hit_area() -> Area2D:
	return _hit_area


## 离地比例：0 = 压在地上，1 = 挂在最高处。画面和判定都用它。
func _lift() -> float:
	if scripted_lift >= 0.0:
		return scripted_lift
	if _trap.is_stopped():
		return 0.0
	var safe: float = _trap.safe_duration
	var tele: float = _trap.telegraph_duration
	var t: float = _trap.get_cycle_time()
	if t < safe - tele:
		var u := 1.0 - t / maxf(safe - tele, 0.001)
		return 1.0 - u * u
	if t < safe:
		return 1.0
	if t < safe + FALL_SECONDS:
		var u := (t - safe) / FALL_SECONDS
		return 1.0 - u * u
	return 0.0


## 家丁死后落地停住（击杀演出期间不算，那时匾额还要盖住家丁）。
func _is_settled() -> bool:
	return _trap.is_stopped() and scripted_lift < 0.0


func _process(_delta: float) -> void:
	z_index = PLAQUE_Z_FALLEN if _is_settled() else PLAQUE_Z
	var t: float = _trap.get_cycle_time()
	var moving := not is_equal_approx(t, _last_t)
	_last_t = t
	_jitter = Vector2.ZERO
	if scripted_lift >= 0.0:
		if scripted_jitter > 0.0:
			_jitter = Vector2(randf_range(-scripted_jitter, scripted_jitter),
				randf_range(-scripted_jitter, scripted_jitter) * 0.5)
	elif moving and not _trap.is_stopped():
		if _trap.is_telegraphing():
			_jitter.x = randf_range(-TELEGRAPH_JITTER, TELEGRAPH_JITTER)
		else:
			# 落地震颤：只是画面，判定轮廓不跟着抖。神之力钉住时（moving = false）不抖。
			var since: float = t - _trap.safe_duration - FALL_SECONDS
			if since >= 0.0 and since < SHUDDER_SECONDS:
				var k := 1.0 - since / SHUDDER_SECONDS
				var amp := SHUDDER_JITTER * k * k
				_jitter = Vector2(randf_range(-amp, amp), randf_range(-amp, amp) * 0.5)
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


## 匾身下沿在某个世界 x 处离匾额最低点（右下角）有多高（世界像素）。
## 击杀演出用它算匾额压到家丁头顶时停在哪。
func get_bottom_height_at(world_x: float) -> float:
	var tex_x := to_local(Vector2(world_x, 0.0)).x - TEX_OFFSET.x
	var chain: Array = BOARD_OUTLINE.slice(10)
	chain.reverse() # 从左往右
	var y: float = (chain[0] as Vector2).y
	if tex_x >= (chain[chain.size() - 1] as Vector2).x:
		y = (chain[chain.size() - 1] as Vector2).y
	else:
		for i in chain.size() - 1:
			var a: Vector2 = chain[i]
			var b: Vector2 = chain[i + 1]
			if tex_x >= a.x and tex_x <= b.x:
				y = lerpf(a.y, b.y, (tex_x - a.x) / maxf(b.x - a.x, 0.001))
				break
	return (-TEX_OFFSET.y - y) * PLAQUE_SCALE


## 匾额挂起时最低点离地多高（世界像素）。
func get_hang_height() -> float:
	return HANG_HEIGHT * PLAQUE_SCALE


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
	if _is_settled():
		_draw_fallen()
		return
	var warn: bool = scripted_lift < 0.0 and _trap.is_telegraphing()
	draw_texture(PLAQUE_TEX, _jitter + Vector2(0.0, -_lift() * HANG_HEIGHT) + TEX_OFFSET,
		WARN_TINT if warn else Color.WHITE)


## 家丁死后：匾额落在地上，发光碎片那一块亮起；捡走后那一块缺掉。
func _draw_fallen() -> void:
	if _rope_parts.is_empty():
		_build_rope_parts()
	for rope: Dictionary in _rope_parts:
		draw_colored_polygon(rope.poly, Color.WHITE, rope.uv, PLAQUE_TEX)
	_draw_part(_parts[0], 0.0)
	if _glow_taken:
		return
	var glow := 0.0
	if glow_source.is_valid():
		glow = clampf(float(glow_source.call()), 0.0, 1.0)
	_draw_part(_parts[1], glow)


## 贴图上部（到 ROPE_BOTTOM）去掉匾身轮廓剩下的部分 = 两根绳子和吊环。
func _build_rope_parts() -> void:
	_rope_parts.clear()
	var tex_size := PLAQUE_TEX.get_size()
	var top := PackedVector2Array([Vector2(0, 0), Vector2(tex_size.x, 0),
		Vector2(tex_size.x, ROPE_BOTTOM), Vector2(0, ROPE_BOTTOM)])
	var board := PackedVector2Array()
	for v: Vector2 in BOARD_OUTLINE:
		board.append(v)
	# 匾身穿过矩形下沿，不会剪出洞，结果都是实心块。
	for poly in Geometry2D.clip_polygons(top, board):
		var local := PackedVector2Array()
		var uv := PackedVector2Array()
		for p in poly:
			local.append(p + TEX_OFFSET)
			uv.append(p / tex_size)
		_rope_parts.append({"poly": local, "uv": uv})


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
