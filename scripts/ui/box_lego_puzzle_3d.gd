extends "res://scripts/ui/box_puzzle_3d.gd"
## 拼箱子 · 乐高式试玩原型（2026-12-15，参考 LEGO Builder's Journey）。
##
## 和 box_puzzle_3d.gd（选中 + 推拉版）共用体素形状、镜头、画面和锁死演出，
## 只换掉“怎么摆”：
##   · 左键拿起：木块跟着鼠标走，悬在“松手会落到的位置”上方，脚下有落点影子。
##   · 转动（外壳用旋转球驱动）：横拖绕竖轴转、竖拖翻面（flip_enabled 时，绕镜头的“右”轴）；
##     拖的时候实时转（set_live_rotation），松手吸附到 90°（rotate_held / flip_held）。
##     翻面开着时开局木块躺着 / 倒着，朝向从 4 种变成 24 种。
##   · 左键放下：落在鼠标下面那块地方（桌面或别的木头顶上）；随便放，不罚。
##   · 自动吸附：转过来的形状和装配位完全吻合（按格子比，不按角度比，所以对称的转法也算对）
##     + 离装配位不超过 SNAP_TOLERANCE 格 + 前置的木块已装好时，装配位上浮出一个半透明轮廓；
##     这时松手，木块自己滑进去卡死（左板从前面滑进燕尾槽、右板往下插进榫眼、盖子往下盖）。
##     左右两块侧板长得一样，拿错了放到对面也吸不上——得看底下的榫。
##   · 装好的木块不能再拿。Esc 把手里的放回拿起前的位置。
## 本节点不读输入，由 box_lego_ui.gd 翻译鼠标 / 键盘；测试走同一套方法。

signal snapped(piece_id: StringName)
signal near_but_wrong(piece_id: StringName, reason: StringName)

const Sfx := preload("res://scripts/ui/wood_click_sfx.gd")

## 离装配位多少格以内算“大致放对”（X、Z 各自）。
const SNAP_TOLERANCE := 3
## 拿在手里时比落点高出多少格（看得出“悬着”）。
const HOVER_LIFT := 1.5
## 卡入动画：从装配位外面多远开始滑进去（格）。
const INSERT_FROM := {&"left": Vector3i(0, 0, 6), &"right": Vector3i(0, 5, 0), &"lid": Vector3i(0, 6, 0)}

## 外壳在加进场景树之前设：开了就有翻面操作，开局木块躺着 / 倒着。
var flip_enabled: bool = false

var _held: StringName = &""
var _pick_basis: Basis = Basis()
var _pick_offset: Vector3i = Vector3i.ZERO
var _aim: Vector2i = Vector2i.ZERO
var _snap_ready: bool = false
var _snap_offset: Vector3i = Vector3i.ZERO
var _animating: Dictionary = {}   # id -> true（卡入动画进行中，_process 不去拉它）
var _ghosts: Dictionary = {}      # id -> MultiMeshInstance3D（装配位轮廓）
var _sfx_player: AudioStreamPlayer = null
var _sfx: Dictionary = {}


func _init() -> void:
	use_models = true   # 乐高版用旧朱漆真模型


func get_held() -> StringName:
	return _held


func is_snap_ready() -> bool:
	return _snap_ready


func is_animating() -> bool:
	return not _animating.is_empty()


## 装配位的中心格（X, Z），测试和调试用。
func target_center(id: StringName) -> Vector2i:
	var b := _bbox(_specs[id].cells)
	var c: Vector3i = (b[0] + b[1]) / 2
	return Vector2i(c.x, c.z)


# --- 操作 ---------------------------------------------------------------

## 拿起一块（装好的、正在卡入的不能拿；手里已有就不换）。
func pick(id: StringName) -> bool:
	if _complete or _held != &"" or not _state.has(id):
		return false
	if _state[id] == PieceState.SEATED or _animating.has(id):
		return false
	_held = id
	_selected = id
	_pick_basis = _basis[id]
	_pick_offset = _offset[id]
	var b := _bbox(_cells_at(id, _basis[id], _offset[id]))
	var c: Vector3i = (b[0] + b[1]) / 2
	_aim = Vector2i(c.x, c.z)
	_update_highlight()
	_update_footprint()
	_play(&"pick")
	return true


## 鼠标射线：找鼠标指着的那块表面（木头顶上或桌面），手里的木块就对准那里。
func hover_ray(origin: Vector3, dir: Vector3) -> void:
	if _held == &"":
		return
	var inv := _box_root.global_transform.affine_inverse()
	var o := inv * origin
	var d := (inv.basis * dir).normalized()
	var obstacles := _obstacles(_held)
	var step := CELL * 0.25
	var t := 0.0
	while t < 20.0:
		var p := o + d * t
		if p.y <= 0.0:
			hover_at(Vector2i(floori(p.x / CELL), floori(p.z / CELL)))
			return
		var cell := Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))
		if obstacles.has(cell):
			hover_at(Vector2i(cell.x, cell.z))
			return
		t += step


## 手里的木块对准格子 (x, z)：脚印中心放在那里，从高处往下落到第一个挡住的地方。
func hover_at(center: Vector2i) -> void:
	if _held == &"":
		return
	_aim = center
	_relayout_held()


## 手里的木块绕竖轴转 90° × turns。
func rotate_held(turns: int) -> bool:
	if _held == &"" or turns % 4 == 0:
		return false
	_basis[_held] = _round_basis(Basis(Vector3.UP, PI * 0.5 * turns) * _basis[_held])
	_relayout_held()
	_play(&"rotate")
	return true


## 手里的木块往镜头方向翻 90° × turns（绕镜头的“右”轴，吸附到世界轴）。
func flip_held(turns: int = 1) -> bool:
	if not flip_enabled or _held == &"" or turns % 4 == 0:
		return false
	var axis := Vector3(camera_axis("right"))
	_basis[_held] = _round_basis(Basis(axis, PI * 0.5 * turns) * _basis[_held])
	_relayout_held()
	_play(&"rotate")
	return true


## 放下：能吸附就卡进去（"snapped"）；否则落在落点（"placed"）；落点无效就放回原处（"returned"）。
func place() -> String:
	if _held == &"":
		return "idle"
	var id := _held
	if _snap_ready:
		_snap_in(id)
		return "snapped"
	_report_near_miss(id)
	var cells := _cells_at(id, _basis[id], _offset[id])
	_release_held()
	if not _in_bounds(cells) or not _hits(id, cells).is_empty():
		_basis[id] = _pick_basis
		_offset[id] = _pick_offset
		return "returned"
	_play(&"drop")
	return "placed"


## Esc：手里的放回拿起前的位置和朝向。
func cancel() -> void:
	if _held == &"":
		return
	var id := _held
	_basis[id] = _pick_basis
	_offset[id] = _pick_offset
	_release_held()


## 测试 / 调试：三块按正确朝向依次吸附装好（立刻完成，不等动画）。
func auto_solve() -> void:
	for id: StringName in [&"right", &"left", &"lid"]:
		if _state[id] == PieceState.SEATED:
			continue
		if _held != &"":
			cancel()
		if not pick(id):
			continue
		_basis[id] = Basis()
		hover_at(target_center(id))
		if _snap_ready:
			_held = &""
			_snap_ready = false
			_offset[id] = _snap_offset
			_set_ghost(&"")
			_seat(id)


# --- 内部 ---------------------------------------------------------------

func _relayout_held() -> void:
	var id := _held
	var rotated := _cells_at(id, _basis[id], Vector3i.ZERO)
	var b := _bbox(rotated)
	var lo: Vector3i = b[0]
	var hi: Vector3i = b[1]
	var c: Vector3i = (lo + hi) / 2
	var off := Vector3i(_aim.x - c.x, 0, _aim.y - c.z)
	# 不让木块跑出拼装区。
	off.x = clampi(off.x, BOUNDS_LO.x - lo.x, BOUNDS_HI.x - hi.x)
	off.z = clampi(off.z, BOUNDS_LO.z - lo.z, BOUNDS_HI.z - hi.z)
	off.y = BOUNDS_HI.y - hi.y
	while _fits(id, _basis[id], off + Vector3i.DOWN):
		off += Vector3i.DOWN
	_offset[id] = off
	_snap_ready = _can_snap(id)
	_set_ghost(id if _snap_ready else &"")
	_update_footprint()


## 当前朝向下，平移多少能和装配位格子完全重合；对不上返回 null。
func _snap_shift(id: StringName) -> Variant:
	var target: Dictionary = _specs[id].cells
	var rotated := _cells_at(id, _basis[id], Vector3i.ZERO)
	if rotated.size() != target.size():
		return null
	var shift: Vector3i = _bbox(target.keys())[0] - _bbox(rotated)[0]
	for c: Vector3i in rotated:
		if not target.has(c + shift):
			return null
	return shift


## 形状吻合、离装配位够近、前置的木块已装好、装配位没被别的木块占着。
func _can_snap(id: StringName) -> bool:
	var shift = _snap_shift(id)
	if shift == null:
		return false
	_snap_offset = shift
	var off: Vector3i = _offset[id]
	if absi(off.x - shift.x) > SNAP_TOLERANCE or absi(off.z - shift.z) > SNAP_TOLERANCE:
		return false
	for need: StringName in _specs[id].requires:
		if _state[need] != PieceState.SEATED:
			return false
	return _hits(id, _specs[id].cells.keys()).is_empty()


## 放在装配位附近却没吸上：告诉外壳是朝向不对还是还缺前置（外壳决定冒不冒心声）。
func _report_near_miss(id: StringName) -> void:
	var c := target_center(id)
	if absi(_aim.x - c.x) > SNAP_TOLERANCE + 2 or absi(_aim.y - c.y) > SNAP_TOLERANCE + 2:
		return
	for need: StringName in _specs[id].requires:
		if _state[need] != PieceState.SEATED:
			near_but_wrong.emit(id, &"unsupported")
			return
	if _snap_shift(id) == null:
		near_but_wrong.emit(id, &"orientation")


func _release_held() -> void:
	_held = &""
	_live_angle = 0.0
	_selected = &""
	_snap_ready = false
	_set_ghost(&"")
	_update_highlight()
	_update_footprint()


## 卡入：先飘到装配位外面，再沿榫卯方向滑进去，“咔”一声、一弹、扬灰。
func _snap_in(id: StringName) -> void:
	_release_held()
	_animating[id] = true
	_offset[id] = _snap_offset
	var node: Node3D = _nodes[id]
	var home := _grid_transform(id).origin
	var start := home + Vector3(INSERT_FROM[id]) * CELL
	var tween := create_tween()
	tween.tween_property(node, "position", start, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(node, "quaternion", _basis[id].get_rotation_quaternion(), 0.14)
	tween.tween_property(node, "position", home, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		_animating.erase(id)
		_play(&"snap")
		snapped.emit(id)
		_seat(id)
		if _complete:
			_play(&"lock"))
	tween.tween_property(node, "scale", Vector3(1.04, 0.96, 1.04), 0.05)
	tween.tween_property(node, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _set_ghost(id: StringName) -> void:
	for key: StringName in _ghosts:
		_ghosts[key].visible = key == id


func _play(kind: StringName) -> void:
	if _sfx_player == null or not _sfx.has(kind):
		return
	_sfx_player.stream = _sfx[kind]
	_sfx_player.play()


func _process(delta: float) -> void:
	if _camera == null:
		return
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 0.08)
	_update_camera()
	var k := minf(1.0, delta * FOLLOW_SPEED)
	for id: StringName in _order:
		if _animating.has(id):
			continue
		var node: Node3D = _nodes[id]
		var t := _grid_transform(id)
		var target := t.origin
		var q := t.basis.get_rotation_quaternion()
		if id == _held:
			target += Vector3.UP * HOVER_LIFT * CELL
		node.position = node.position.lerp(target, k)
		if id == _held and _live_angle != 0.0:
			node.quaternion = Quaternion(_live_axis, _live_angle) * q
		else:
			node.quaternion = node.quaternion.slerp(q, k)
	# 装配位轮廓轻轻呼吸。
	for key: StringName in _ghosts:
		var g: MultiMeshInstance3D = _ghosts[key]
		if g.visible:
			var mat := (g.multimesh.mesh as BoxMesh).material as StandardMaterial3D
			mat.albedo_color.a = 0.22 + 0.1 * sin(Time.get_ticks_msec() * 0.006)


func _build() -> void:
	super._build()
	if flip_enabled:
		# 开场有的躺着、有的倒着：左板侧躺、右板倒立、盖子底朝天。
		_place_home(&"left", Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, PI), Vector3i(-16, 0, 1))
		_place_home(&"right", Basis(Vector3.RIGHT, PI), Vector3i(-4, 0, 1))
		_place_home(&"lid", Basis(Vector3.BACK, PI) * Basis(Vector3.UP, PI * 0.5), Vector3i(-15, 0, 11))
	else:
		# 开场散放在桌上，都是立着的，只是转错了方向（只用竖轴转就能摆正）。
		_place_home(&"left", Basis(Vector3.UP, PI * 0.5), Vector3i(-15, 0, 2))
		_place_home(&"right", Basis(Vector3.UP, PI), Vector3i(-5, 0, 1))
		_place_home(&"lid", Basis(Vector3.UP, PI), Vector3i(-18, 0, 12))
	for id: StringName in _order:
		_nodes[id].transform = _grid_transform(id)
		var ghost := _cells_mesh(_specs[id].cells.keys(), Vector3(-0.5, -0.5, -0.5), Color.WHITE, _ghost_material())
		ghost.name = "Ghost_%s" % id
		ghost.visible = false
		_box_root.add_child(ghost)
		_ghosts[id] = ghost
	_sfx_player = AudioStreamPlayer.new()
	add_child(_sfx_player)
	_sfx = Sfx.presets()


func _ghost_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.92, 0.7, 0.28)
	mat.no_depth_test = false
	return mat
