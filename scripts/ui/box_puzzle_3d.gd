extends Node3D
## courtyard_03 3D 拼箱子的世界：骨架、三块碎片、固定镜头、判定和反馈（灰盒）。
##
## 操作模型（2026-12-15 第二版，按用户试玩反馈改）：
##   · 镜头固定，三块木块散放在箱子旁边的桌面上。
##   · 随时点选任意一块（装好的也能选，用来拔出来）。选中的那块悬着不落。
##   · 选中后：在桌面平面上拖动 / 滚轮抬高放低 → 每走一格做体素检查；
##     空白处拖动 → 只转这一块（松手吸附到 90°）。
##   · 放下（取消选中）时木块受重力往下落，落进榫眼正好对上也算装上。
## 判定全部是体素重叠（见 box_puzzle_data.gd）：撞上 = 新位置和骨架 / 已装好的碎片重叠，
## 装上 = 和目标格子完全一致；锁杆的 requires 没装齐就“搭不住”，松手会掉下来。
##
## 本节点不读输入，由 BoxAssemblyUI 把鼠标 / 键盘翻译成下面的公开方法，
## 测试也走同一套方法。

signal clashed(piece_id: StringName, cells: Array)
signal seated(piece_id: StringName)
signal unsupported(piece_id: StringName)
signal completed

const Data := preload("res://scripts/ui/box_puzzle_data.gd")
const ToonStyle := preload("res://scripts/ui/box_toon_style.gd")

enum PieceState { LOOSE, SEATED }

const CELL := Data.CELL
## 碎片能去的范围（格坐标，含两端）。y 不能低于桌面。
const BOUNDS_LO := Vector3i(-26, 0, -12)
const BOUNDS_HI := Vector3i(34, 24, 30)
const FOLLOW_SPEED := 22.0
## 一次 slide_toward 最多走几格（防止一帧里跑太远）。
const MAX_SLIDE_STEPS := 60
## 真模型（tools/blender/make_box_pieces.py 生成的旧朱漆箱子）：box_<id>.glb，坐标 = 装好时的位置（米）。
const MODEL_DIR := "res://assets/art/models/box/"

var clash_count: int = 0
## 加进场景树之前设：开了就用 glb 模型替掉体素方块显示（碰撞、吸附仍按体素格子算）。
var use_models: bool = false
## 加进场景树之前设：三渲二风格（box_toon_style.gd 的 STYLES）；&"off" = 原来的写实光照。
var toon_style: StringName = &"off"

var _carcass: Dictionary = {}
var _specs: Dictionary = {}
var _order: Array[StringName] = [&"left", &"right", &"lid"]
var _state: Dictionary = {}     # id -> PieceState
var _basis: Dictionary = {}     # id -> Basis（整数 90° 旋转）
var _offset: Dictionary = {}    # id -> Vector3i
var _pivot: Dictionary = {}     # id -> Vector3i
var _nodes: Dictionary = {}     # id -> Node3D
var _bounds: Dictionary = {}    # id -> AABB（本地）
var _materials: Dictionary = {} # id -> StandardMaterial3D
var _nudge: Dictionary = {}     # id -> Vector3（撞上时的回弹，逐帧衰减）
var _selected: StringName = &""
var _clash_latched: bool = false
var _unsupported_said: bool = false
var _live_axis: Vector3 = Vector3.UP
var _live_angle: float = 0.0
var _footprint: MultiMeshInstance3D = null
var _marks: Array[Label3D] = []
var _bird_material: StandardMaterial3D = null
var _box_root: Node3D = null
var _model_meshes: Dictionary = {}   # id -> Array[MeshInstance3D]（用真模型时）
var _highlight_overlay: StandardMaterial3D = null
var _camera: Camera3D = null
var _yaw: float = 0.62
var _pitch: float = 0.68
var _distance: float = 4.9
var _focus: Vector3 = Vector3(0.0, 4.0, 6.0) * CELL
var _shake: float = 0.0
var _complete: bool = false
var _post: ShaderMaterial = null


func _ready() -> void:
	_build()


func get_camera() -> Camera3D:
	return _camera


## 三渲二后处理的材质（没开风格时 null）。
func get_post_material() -> ShaderMaterial:
	return _post


func get_selected() -> StringName:
	return _selected


func get_piece_state(id: StringName) -> int:
	return _state.get(id, PieceState.LOOSE)


func get_offset(id: StringName) -> Vector3i:
	return _offset[id]


func get_piece_basis(id: StringName) -> Basis:
	return _basis[id]


func is_complete() -> bool:
	return _complete


func get_piece_node(id: StringName) -> Node3D:
	return _nodes.get(id)


## 碎片当前格位的世界坐标（拖动平面用；不含补间）。
func piece_grid_position(id: StringName) -> Vector3:
	return _box_root.global_transform * _grid_transform(id).origin


# --- 操作 ---------------------------------------------------------------

## 选中一块（已选的另一块先放下）。
func select(id: StringName) -> bool:
	if _complete or not _state.has(id):
		return false
	if _selected == id:
		return true
	if _selected != &"":
		release()
	_selected = id
	_clash_latched = false
	_unsupported_said = false
	_update_highlight()
	_update_footprint()
	return true


## 放下选中的那块：受重力往下落，落到底再检查是不是正好装上。
func release() -> void:
	if _selected == &"":
		return
	var id := _selected
	_selected = &""
	_live_angle = 0.0
	if _state[id] == PieceState.LOOSE:
		while _fits(id, _basis[id], _offset[id] + Vector3i.DOWN):
			_offset[id] += Vector3i.DOWN
		_check_seat(id, false)
	_update_highlight()
	_update_footprint()


## 选中的那块走一格（任意轴）。返回 "moved" / "clash" / "blocked" / "bounds" / "seated" / "idle"。
func move_selected(dir: Vector3i) -> String:
	if _selected == &"" or dir == Vector3i.ZERO:
		return "idle"
	var id := _selected
	var next: Vector3i = _offset[id] + dir
	var cells := _cells_at(id, _basis[id], next)
	if not _in_bounds(cells):
		return "bounds"
	var hits := _hits(id, cells)
	if not hits.is_empty():
		return _report_hit(id, hits, dir)
	_apply_move(id, next)
	return "seated" if _state[id] == PieceState.SEATED else "moved"


## 拖动用：在 X/Z 上一格一格朝 desired 走，挡住的轴换另一轴贴着走，两轴都挡住才算撞上。
func slide_toward(desired: Vector3i) -> String:
	if _selected == &"":
		return "idle"
	var id := _selected
	var result := "idle"
	for i in MAX_SLIDE_STEPS:
		if _selected != id:
			return result
		var diff: Vector3i = desired - _offset[id]
		diff.y = 0
		if diff == Vector3i.ZERO:
			return result
		var axes: Array[Vector3i] = []
		var dx := Vector3i(signi(diff.x), 0, 0)
		var dz := Vector3i(0, 0, signi(diff.z))
		if absi(diff.x) >= absi(diff.z):
			axes = [dx, dz]
		else:
			axes = [dz, dx]
		var moved := false
		for step: Vector3i in axes:
			if step == Vector3i.ZERO:
				continue
			var next: Vector3i = _offset[id] + step
			var cells := _cells_at(id, _basis[id], next)
			if _in_bounds(cells) and _hits(id, cells).is_empty():
				_apply_move(id, next)
				moved = true
				result = "seated" if _state[id] == PieceState.SEATED else "moved"
				break
		if not moved:
			var main: Vector3i = axes[0]
			var cells := _cells_at(id, _basis[id], _offset[id] + main)
			if not _in_bounds(cells):
				return "bounds"
			return _report_hit(id, _hits(id, cells), main)
	return result


## 选中的那块绕世界轴转 90° × turns（绕自身中心）。转完撞上就不转，闪一下撞点。
func rotate_selected(axis: Vector3i, turns: int) -> bool:
	if _selected == &"" or _state[_selected] != PieceState.LOOSE or turns % 4 == 0:
		return false
	var id := _selected
	var b := _round_basis(Basis(Vector3(axis).normalized(), PI * 0.5 * turns) * _basis[id])
	var off: Vector3i = _offset[id]
	var cells := _cells_at(id, b, off)
	var lo: Vector3i = _bbox(cells)[0]
	if lo.y < BOUNDS_LO.y:
		off.y += BOUNDS_LO.y - lo.y
		cells = _cells_at(id, b, off)
	if not _in_bounds(cells):
		return false
	var hits := _hits(id, cells)
	if not hits.is_empty():
		_flash_cells(hits.keys())
		_nudge[id] = Vector3.UP * CELL * 0.25
		return false
	_basis[id] = b
	_offset[id] = off
	_update_footprint()
	return true


## 空白处拖动时的实时转动（只是画面，松手后由 UI 调 rotate_selected 吸附）。
func set_live_rotation(axis: Vector3, angle: float) -> void:
	_live_axis = axis.normalized()
	_live_angle = angle


## 镜头的“上”“右”吸附到最近的世界轴（转动用）。
func camera_axis(which: String) -> Vector3i:
	var v: Vector3 = _camera.global_transform.basis.y if which == "up" else _camera.global_transform.basis.x
	var a := v.abs().max_axis_index()
	var out := Vector3i.ZERO
	out[a] = 1 if v[a] > 0.0 else -1
	return out


## 鼠标射线点到哪块碎片（按格子精确判定），没有返回 &""。
func piece_at_ray(origin: Vector3, dir: Vector3) -> StringName:
	var inv := _box_root.global_transform.affine_inverse()
	var o := inv * origin
	var d := (inv.basis * dir).normalized()
	var best := &""
	var best_t := INF
	for id: StringName in _order:
		for c: Vector3i in _cells_at(id, _basis[id], _offset[id]):
			var aabb := AABB(Vector3(c) * CELL, Vector3.ONE * CELL)
			var hit = aabb.intersects_ray(o, d)
			if hit != null:
				var t := o.distance_to(hit)
				if t < best_t:
					best_t = t
					best = id
	return best


## 墨记提示：错太多次时让墨记显眼一点。
func emphasize_marks() -> void:
	for mark in _marks:
		var tween := create_tween().set_loops(3)
		tween.tween_property(mark, "modulate:a", 1.0, 0.4)
		tween.tween_property(mark, "modulate:a", 0.55, 0.4)
		mark.font_size = 44


## 测试 / 调试：把一块直接摆到某个朝向和位置（重叠就不摆，返回 false）。
func debug_place(id: StringName, b: Basis, offset: Vector3i) -> bool:
	var cells := _cells_at(id, _round_basis(b), offset)
	if not _in_bounds(cells) or not _hits(id, cells).is_empty():
		return false
	_basis[id] = _round_basis(b)
	_offset[id] = offset
	_state[id] = PieceState.LOOSE
	_clash_latched = false
	_unsupported_said = false
	_update_footprint()
	return true


## 测试 / 调试：按正确方式装好三块（摆到箱外，再一格一格推进去）。
func auto_solve() -> void:
	var plan := {&"right": Vector3i(0, 1, 0), &"left": Vector3i(0, 0, 1), &"lid": Vector3i(0, 1, 0)}
	for id: StringName in [&"right", &"left", &"lid"]:
		if _state[id] == PieceState.SEATED:
			continue
		var out: Vector3i = plan[id]
		select(id)
		if not debug_place(id, Basis(), out * (12 if id == &"lid" else 14)):
			continue
		for i in 20:
			if move_selected(-out) != "moved":
				break


# --- 内部：判定 ---------------------------------------------------------

func _apply_move(id: StringName, next: Vector3i) -> void:
	_offset[id] = next
	_clash_latched = false
	if _state[id] == PieceState.SEATED:
		_state[id] = PieceState.LOOSE
	_check_seat(id, true)
	_update_footprint()


## 格子和目标完全一致：requires 齐了就装上；不齐只提醒一次（松手会掉下来）。
func _check_seat(id: StringName, while_held: bool) -> void:
	if _state[id] == PieceState.SEATED:
		return
	if not _same_cells(_cells_at(id, _basis[id], _offset[id]), _specs[id].cells):
		_unsupported_said = false
		return
	for need: StringName in _specs[id].requires:
		if _state[need] != PieceState.SEATED:
			if while_held and not _unsupported_said:
				_unsupported_said = true
				unsupported.emit(id)
			return
	_seat(id)


## 撞上：骨架或已装好的碎片 = 真撞（闪红、计数、发信号，同一次顶住只算一次）；
## 只碰到桌上散放的碎片 = 挡住（只回弹）。
func _report_hit(id: StringName, hits: Dictionary, dir: Vector3i) -> String:
	var hard: Array = []
	for c in hits:
		var owner_id: StringName = hits[c]
		if owner_id == &"" or _state[owner_id] == PieceState.SEATED:
			hard.append(c)
	_nudge[id] = Vector3(dir) * CELL * 0.3
	if hard.is_empty():
		return "blocked"
	if not _clash_latched:
		_clash_latched = true
		clash_count += 1
		_flash_cells(hard)
		_shake = maxf(_shake, 0.006)
		clashed.emit(id, hard)
	return "clash"


func _fits(id: StringName, b: Basis, off: Vector3i) -> bool:
	var cells := _cells_at(id, b, off)
	return _in_bounds(cells) and _hits(id, cells).is_empty()


## cells 里和别的东西重叠的格子 → 谁的（&"" = 骨架）。
func _hits(id: StringName, cells: Array) -> Dictionary:
	var obstacles := _obstacles(id)
	var out: Dictionary = {}
	for c in cells:
		if obstacles.has(c):
			out[c] = obstacles[c]
	return out


func _obstacles(except: StringName) -> Dictionary:
	var out: Dictionary = {}
	for c in _carcass:
		out[c] = &""
	for id: StringName in _order:
		if id == except:
			continue
		for c in _cells_at(id, _basis[id], _offset[id]):
			out[c] = id
	return out


func _in_bounds(cells: Array) -> bool:
	for c: Vector3i in cells:
		if c.x < BOUNDS_LO.x or c.y < BOUNDS_LO.y or c.z < BOUNDS_LO.z:
			return false
		if c.x > BOUNDS_HI.x or c.y > BOUNDS_HI.y or c.z > BOUNDS_HI.z:
			return false
	return true


## 局部格子按 basis 绕 pivot 转，再平移 offset，得到世界格子。
func _cells_at(id: StringName, b: Basis, offset: Vector3i) -> Array:
	var pivot: Vector3i = _pivot[id]
	var out: Array = []
	for c: Vector3i in _specs[id].cells:
		var v: Vector3 = b * Vector3(c - pivot)
		out.append(Vector3i(roundi(v.x), roundi(v.y), roundi(v.z)) + pivot + offset)
	return out


func _same_cells(cells: Array, target: Dictionary) -> bool:
	if cells.size() != target.size():
		return false
	for c in cells:
		if not target.has(c):
			return false
	return true


func _bbox(cells) -> Array:
	var lo := Vector3i(1 << 20, 1 << 20, 1 << 20)
	var hi := -lo
	for c: Vector3i in cells:
		lo = lo.min(c)
		hi = hi.max(c)
	return [lo, hi]


func _round_basis(b: Basis) -> Basis:
	return Basis(b.x.round(), b.y.round(), b.z.round())


func _seat(id: StringName) -> void:
	_state[id] = PieceState.SEATED
	if _selected == id:
		_selected = &""
		_live_angle = 0.0
	_update_highlight()
	_update_footprint()
	_dust(_grid_transform(id).origin)
	_shake = 0.012
	seated.emit(id)
	for other: StringName in _order:
		if _state[other] != PieceState.SEATED:
			return
	_complete = true
	_play_lock()


# --- 内部：画面 ---------------------------------------------------------

func _process(delta: float) -> void:
	if _camera == null:
		return
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 0.08)
	_update_camera()
	var k := minf(1.0, delta * FOLLOW_SPEED)
	for id: StringName in _order:
		var node: Node3D = _nodes[id]
		var t := _grid_transform(id)
		var nudge: Vector3 = _nudge.get(id, Vector3.ZERO)
		_nudge[id] = nudge.lerp(Vector3.ZERO, minf(1.0, delta * 14.0))
		node.position = node.position.lerp(t.origin + nudge, k)
		var q := t.basis.get_rotation_quaternion()
		if id == _selected and _live_angle != 0.0:
			q = Quaternion(_live_axis, _live_angle) * q
			node.quaternion = q
		else:
			node.quaternion = node.quaternion.slerp(q, k)


func _build() -> void:
	_carcass = Data.carcass()
	_specs = Data.pieces()
	_box_root = Node3D.new()
	_box_root.name = "Box"
	add_child(_box_root)
	_box_root.add_child(_table())
	var base_model := _load_model(&"base")
	if base_model != null:
		_box_root.add_child(base_model)
	else:
		_box_root.add_child(_cells_mesh(_carcass.keys(), Vector3(-0.5, -0.5, -0.5), Data.COLOR_CARCASS, null))
	for id: StringName in _order:
		var cells: Dictionary = _specs[id].cells
		var b := _bbox(cells)
		var pivot: Vector3i = (b[0] + b[1]) / 2
		_pivot[id] = pivot
		_basis[id] = Basis()
		_offset[id] = Vector3i.ZERO
		_state[id] = PieceState.LOOSE
		var mat := StandardMaterial3D.new()
		mat.albedo_color = _specs[id].color
		mat.roughness = 0.9
		mat.emission = Color(1.0, 0.85, 0.55)
		_materials[id] = mat
		var node := Node3D.new()
		node.name = String(id)
		var model := _load_model(id)
		if model != null:
			model.position = -(Vector3(pivot) + Vector3.ONE * 0.5) * CELL
			node.add_child(model)
			_model_meshes[id] = _meshes_in(model)
		else:
			node.add_child(_cells_mesh(cells.keys(), Vector3(pivot), _specs[id].color, mat))
		_bounds[id] = AABB(Vector3(b[0] - pivot) * CELL - Vector3.ONE * CELL * 0.5,
			Vector3(b[1] - b[0] + Vector3i.ONE) * CELL)
		_box_root.add_child(node)
		_nodes[id] = node
	# 开场散放在桌上、都歪着：左块侧躺、右块倒立、锁杆掉头。
	_place_home(&"left", Basis(Vector3.FORWARD, PI * 0.5), Vector3i(-15, 0, 1))
	_place_home(&"right", Basis(Vector3.RIGHT, PI), Vector3i(-4, 0, 1))
	_place_home(&"lid", Basis(Vector3.UP, PI), Vector3i(-17, 0, 12))
	for id: StringName in _order:
		_nodes[id].transform = _grid_transform(id)
	_footprint = MultiMeshInstance3D.new()
	_footprint.name = "Footprint"
	_box_root.add_child(_footprint)
	_add_marks()
	if not use_models:
		_add_bird()   # 真模型版不要山鸟图案（2026-12-16 定）
	_add_lights()
	_camera = Camera3D.new()
	_camera.fov = 42.0
	add_child(_camera)
	_update_camera()
	_post = ToonStyle.apply(self, _camera, toon_style)


func _place_home(id: StringName, b: Basis, spot: Vector3i) -> void:
	_basis[id] = _round_basis(b)
	var lo: Vector3i = _bbox(_cells_at(id, _basis[id], Vector3i.ZERO))[0]
	_offset[id] = spot - lo


func _update_camera() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake
	_camera.position = _focus + dir * _distance + jitter
	_camera.look_at(_focus + jitter, Vector3.UP)


func _grid_transform(id: StringName) -> Transform3D:
	var origin := (Vector3(_pivot[id] + _offset[id]) + Vector3.ONE * 0.5) * CELL
	return Transform3D(_basis[id], origin)


func _update_highlight() -> void:
	for id: StringName in _order:
		var mat: StandardMaterial3D = _materials[id]
		mat.emission_enabled = id == _selected
		mat.emission_energy_multiplier = 0.18
		if _model_meshes.has(id):
			for mi: MeshInstance3D in _model_meshes[id]:
				mi.material_overlay = _highlight_overlay if id == _selected else null


## 读 box_<name>.glb；没开 use_models 或文件没导入时返回 null（退回体素方块）。
func _load_model(model_name: StringName) -> Node3D:
	if not use_models:
		return null
	var path := MODEL_DIR + "box_%s.glb" % model_name
	if not ResourceLoader.exists(path):
		push_warning("box model missing: %s (fall back to voxels)" % path)
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	if _highlight_overlay == null:
		# 选中时整块提亮一点（叠加，不改模型自己的材质）
		_highlight_overlay = StandardMaterial3D.new()
		_highlight_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_highlight_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_highlight_overlay.albedo_color = Color(0.2, 0.15, 0.08)
	var inst := scene.instantiate() as Node3D
	inst.name = "Model"
	return inst


func _meshes_in(root: Node) -> Array:
	var out: Array = []
	if root is MeshInstance3D:
		out.append(root)
	for child in root.get_children():
		out.append_array(_meshes_in(child))
	return out


## 选中那块的“落点影子”：每一列往下找第一个挡住的面，铺一块暗格子，帮着看清高低前后。
func _update_footprint() -> void:
	if _footprint == null:
		return
	if _selected == &"":
		_footprint.visible = false
		return
	var id := _selected
	var obstacles := _obstacles(id)
	var columns: Dictionary = {}   # Vector2i(x, z) -> 最低 y
	for c: Vector3i in _cells_at(id, _basis[id], _offset[id]):
		var key := Vector2i(c.x, c.z)
		columns[key] = mini(columns.get(key, c.y), c.y)
	var tiles: Array = []
	for key: Vector2i in columns:
		var y: int = columns[key] - 1
		while y >= 0 and not obstacles.has(Vector3i(key.x, y, key.y)):
			y -= 1
		tiles.append(Vector3((key.x + 0.5) * CELL, (y + 1) * CELL + 0.002, (key.y + 0.5) * CELL))
	var mesh := BoxMesh.new()
	mesh.size = Vector3(CELL * 0.92, 0.002, CELL * 0.92)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.0, 0.0, 0.0, 0.45)
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = tiles.size()
	for i in tiles.size():
		mm.set_instance_transform(i, Transform3D(Basis(), tiles[i]))
	_footprint.multimesh = mm
	_footprint.visible = true


## 三块装齐：镜头推到正面、整只箱子一沉、缝里震出灰、山鸟闪一下。
func _play_lock() -> void:
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "_yaw", 0.12, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "_pitch", 0.22, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "_distance", 2.3, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "_focus", Vector3(8.0, 6.0, 4.0) * CELL, 0.8) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var settle := create_tween()
	settle.tween_interval(0.15)
	settle.tween_property(_box_root, "position:y", -0.012, 0.06)
	settle.tween_property(_box_root, "position:y", 0.0, 0.2).set_trans(Tween.TRANS_BACK)
	settle.tween_callback(func() -> void:
		_shake = 0.02
		_dust(Vector3(2.0, 11.0, 4.0) * CELL)
		_dust(Vector3(14.0, 11.0, 4.0) * CELL))
	if _bird_material != null:
		var glow := create_tween()
		glow.tween_interval(0.8)
		glow.tween_property(_bird_material, "emission_energy_multiplier", 2.5, 0.25)
		glow.tween_interval(0.4)
		glow.tween_property(_bird_material, "emission_energy_multiplier", 0.0, 0.6)
	completed.emit()


func _table() -> MeshInstance3D:
	var plane := BoxMesh.new()
	plane.size = Vector3(6.0, 0.02, 4.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.12, 0.09)
	mat.roughness = 1.0
	plane.material = mat
	var inst := MeshInstance3D.new()
	inst.name = "Table"
	inst.mesh = plane
	inst.position = Vector3(0.5, -0.01, 0.8)
	return inst


func _cells_mesh(cells: Array, origin_cell: Vector3, color: Color, mat: StandardMaterial3D) -> MultiMeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * CELL * 0.95
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.9
	box.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = cells.size()
	for i in cells.size():
		mm.set_instance_transform(i, Transform3D(Basis(), (Vector3(cells[i]) - origin_cell) * CELL))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	return inst


## 撞上的格子闪红一下（只在撞点上，不画答案轮廓）。
func _flash_cells(cells: Array) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.3, 0.25, 0.85)
	var inst := _cells_mesh(cells, Vector3(-0.5, -0.5, -0.5), Color.WHITE, mat)
	var mesh := inst.multimesh.mesh as BoxMesh
	mesh.size = Vector3.ONE * CELL * 1.06
	_box_root.add_child(inst)
	var tween := create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tween.tween_callback(inst.queue_free)


func _dust(at: Vector3) -> void:
	var dust := CPUParticles3D.new()
	dust.one_shot = true
	dust.explosiveness = 1.0
	dust.amount = 18
	dust.lifetime = 0.6
	dust.direction = Vector3.UP
	dust.spread = 80.0
	dust.initial_velocity_min = 0.3
	dust.initial_velocity_max = 0.7
	dust.gravity = Vector3(0, -1.2, 0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.012
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.82, 0.74, 0.62)
	mesh.material = mat
	dust.mesh = mesh
	_box_root.add_child(dust)
	dust.position = at
	dust.emitting = true
	get_tree().create_timer(1.2).timeout.connect(dust.queue_free)


func _add_marks() -> void:
	for spec: Array in Data.ink_marks():
		var owner_id: StringName = spec[0]
		var label := Label3D.new()
		label.text = spec[1]
		label.font_size = 32
		label.pixel_size = 0.0018
		label.modulate = Color(0.06, 0.04, 0.03, 0.55)
		label.outline_size = 0
		var normal: Vector3 = spec[3]
		var world: Vector3 = spec[2] * CELL
		var up := Vector3.FORWARD if absf(normal.y) > 0.9 else Vector3.UP
		var t := Transform3D(Basis.looking_at(-normal, up), world)
		if owner_id == &"":
			label.transform = t
			_box_root.add_child(label)
		else:
			t.origin -= (Vector3(_pivot[owner_id]) + Vector3.ONE * 0.5) * CELL
			label.transform = t
			_nodes[owner_id].add_child(label)
		_marks.append(label)


func _add_bird() -> void:
	_bird_material = StandardMaterial3D.new()
	_bird_material.albedo_color = Color(0.12, 0.07, 0.04)
	_bird_material.emission_enabled = true
	_bird_material.emission = Color(1.0, 0.8, 0.35)
	_bird_material.emission_energy_multiplier = 0.0
	var px := CELL * 0.18
	var cells: Array = []
	var rows := Data.BIRD_PIXELS.size()
	for r in rows:
		var row: String = Data.BIRD_PIXELS[r]
		for c in row.length():
			if row[c] == "#":
				cells.append(Vector3(c - row.length() * 0.5, rows * 0.5 - r, 0))
	var mesh := BoxMesh.new()
	mesh.size = Vector3(px, px, 0.004)
	mesh.material = _bird_material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = cells.size()
	var center: Vector3 = Data.BIRD_CENTER * CELL - (Vector3(_pivot[&"lid"]) + Vector3.ONE * 0.5) * CELL
	for i in cells.size():
		mm.set_instance_transform(i, Transform3D(Basis(), center + cells[i] * px))
	var inst := MultiMeshInstance3D.new()
	inst.name = "Bird"
	inst.multimesh = mm
	_nodes[&"lid"].add_child(inst)


func _add_lights() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-55), deg_to_rad(-30), 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.055, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.5, 0.45)
	env.ambient_light_energy = 0.6
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
