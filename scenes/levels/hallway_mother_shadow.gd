extends Node2D
## 游廊墙影。平时读取丽娘同一帧（母亲的低髻已逐帧烘进轮廓图集），裙摆随投影处的地形贴地。
## 匾额终击时改画分件剪影：静止时与替身同帧完全重合，扣住后由关卡按真实时间推进
## pose_struggle()。影子自己的动作曲线只写在这里，关卡只给时间和掌心位置。

const SHADER := preload("res://assets/shaders/hallway_mother_shadow.gdshader")
const WALL_A := preload("res://assets/art/backgrounds/hallway_chase/shadow/wall_01.png")
const WALL_B := preload("res://assets/art/backgrounds/hallway_chase/shadow/wall_02.png")
const WALK_OFFSET := Vector2(75.0, -10.0)
const SHOT_OFFSET := Vector2(95.0, 39.0)
const WAIST := Vector2(22.0, -212.0)
const HEM_SAMPLE_X := 112.0
const GROUND_OVERLAP := 4.0
const SHEETS := {
	"liniang_chase_idle_right": preload("res://assets/art/backgrounds/hallway_chase/shadow/chase_idle_right.png"),
	"liniang_chase_idle_left": preload("res://assets/art/backgrounds/hallway_chase/shadow/chase_idle_left.png"),
	"liniang_run_right": preload("res://assets/art/backgrounds/hallway_chase/shadow/run_right.png"),
	"liniang_run_left": preload("res://assets/art/backgrounds/hallway_chase/shadow/run_left.png"),
	"liniang_jump_right": preload("res://assets/art/backgrounds/hallway_chase/shadow/jump_right.png"),
	"liniang_jump_left": preload("res://assets/art/backgrounds/hallway_chase/shadow/jump_left.png"),
	"liniang_walk_centered": preload("res://assets/art/backgrounds/hallway_chase/shadow/walk_centered.png"),
	"liniang_idle": preload("res://assets/art/backgrounds/hallway_chase/shadow/idle.png"),
}
## 分件剪影与轮廓帧同一坐标：帧像素 = 本地坐标 - 精灵 offset + FRAME_ORIGIN。
const FRAME_SIZE := Vector2i(512, 568)
const FRAME_ORIGIN := Vector2(256.0, 312.0)
const RIG_TEXTURES := {
	&"skirt": preload("res://assets/art/backgrounds/hallway_chase/shadow/rig_skirt.png"),
	&"torso": preload("res://assets/art/backgrounds/hallway_chase/shadow/rig_torso.png"),
	&"head": preload("res://assets/art/backgrounds/hallway_chase/shadow/rig_head.png"),
	&"near_arm": preload("res://assets/art/backgrounds/hallway_chase/shadow/rig_near_arm.png"),
	&"far_arm": preload("res://assets/art/backgrounds/hallway_chase/shadow/rig_far_arm.png"),
}
## 与 tools/build_hallway_shadow_art.py 打印的枢轴一致（帧像素）。
const HEM_PIVOT := Vector2(224.0, 538.0)
const WAIST_PIVOT := Vector2(255.5, 334.0)
const NECK_PIVOT := Vector2(253.7, 205.3)
const SHOULDER_PIVOT := Vector2(247.5, 259.0)
const ELBOW_PIVOT := Vector2(301.0, 305.0)
## 终击动作：[秒, 值]，秒与 hallway_chase._pose_shadow_grab 同一时间轴（家丁伸手起算）。
## 0.54 扣住，约 3 帧后才脱离同步；0.62 起被猛拽向家丁，脚钉在原地；
## 随后反拧伸手够丽娘，在她持烛的手前停住；2.05 起与家丁共用一次散墨。
## 角度为弧度，顺时针为正。影子面朝右：躯干负值为后仰；近侧手臂正值向身后甩起；
## 持烛前臂负值上扬、正值下压到家丁手臂上。替身与影子只隔一线墙白，后仰和伸手的幅度
## 按 1472×828 下的实测间隙定：伸手停在丽娘持烛的手外约 6 帧像素，头始终隔开 16 以上。
## 先拽 24 像素（再多前半身就没进家丁身体），泄力后再拖走其余 26。
const GRIP_SECONDS := 0.54
const LEAN_KEYS := [
	[0.0, 0.0], [0.60, 0.0], [0.64, 0.03], [0.72, -0.06], [0.80, -0.066], [0.92, -0.108],
	[1.02, -0.12], [1.10, -0.112], [1.22, -0.072], [1.36, 0.0], [1.55, 0.10], [1.80, 0.13],
	[2.05, 0.10], [2.60, 0.16], [3.30, 0.20],
]
## 头相对躯干：先被甩得慢半拍，再仰向丽娘一侧，泄力后垂下。
const HEAD_KEYS := [
	[0.0, 0.0], [0.62, 0.0], [0.70, 0.10], [0.82, -0.04], [0.94, -0.21], [1.04, -0.26],
	[1.14, -0.21], [1.30, -0.02], [1.48, 0.18], [1.70, 0.24], [2.05, 0.22], [3.30, 0.32],
]
## 近侧手臂：一抖，甩向身后，朝丽娘的脸伸去，在将触未触处停住，再被拖开垂落。
const NEAR_ARM_KEYS := [
	[0.0, 0.0], [0.62, 0.0], [0.67, -0.15], [0.76, 0.62], [0.86, 1.58], [0.96, 2.11],
	[1.04, 2.20], [1.12, 2.22], [1.20, 2.09], [1.32, 1.50], [1.46, 0.86], [1.60, 0.38],
	[1.72, 0.52], [1.88, 0.36], [2.05, 0.32], [3.30, 0.20],
]
## 持烛前臂：先下意识护腰，扬起，再两下砸在扣住自己的手臂上，最后垂下。
const FAR_ARM_KEYS := [
	[0.0, 0.0], [0.62, 0.0], [0.67, 0.30], [0.78, -0.50], [0.90, -1.00], [0.98, -0.90],
	[1.06, 0.25], [1.12, 0.95], [1.20, 0.78], [1.28, 1.05], [1.42, 0.90], [1.60, 1.25],
	[2.05, 1.35], [3.30, 1.45],
]
## 脚下被拖动的比例（相对腰被拉走的距离），先站住，泄力后才被拖。
const HEEL_KEYS := [
	[0.0, 0.0], [1.40, 0.0], [1.62, 0.25], [1.88, 0.62], [2.05, 0.72], [3.30, 0.82],
]

var _walls: Array[Sprite2D]
var _player_sprite: AnimatedSprite2D
var _stand_in: AnimatedSprite2D
var _look: ShaderMaterial
var _gone := false
var _detached := false
var _bound_frame: AtlasTexture
var _ground_at: Callable
var _hem_y := 0.0
var _rig_view: SubViewport
var _skirt: Node2D
var _torso: Node2D
var _head: Node2D
var _near_arm: Node2D
var _far_arm: Node2D


func setup(sprite: AnimatedSprite2D, walls: Array[Sprite2D], ground_at: Callable) -> void:
	_player_sprite = sprite
	_walls = walls
	_ground_at = ground_at
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	_look.set_shader_parameter(&"wall_a", WALL_A)
	_look.set_shader_parameter(&"wall_b", WALL_B)
	material = _look
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 20
	_build_rig()
	_look.set_shader_parameter(&"rig_silhouette", _rig_view.get_texture())
	_process(0.0)


func _draw() -> void:
	draw_rect(Rect2(-260, -556, 550, 880), Color.WHITE)


func _process(_delta: float) -> void:
	var source := _stand_in if is_instance_valid(_stand_in) else _player_sprite
	visible = not _gone and is_instance_valid(source) and source.is_visible_in_tree()
	if not visible:
		return
	if not _detached:
		global_transform = source.global_transform
		global_position += SHOT_OFFSET if source == _stand_in else WALK_OFFSET
		if source == _stand_in:
			# 匾额下的投影落在花窗下沿。
			scale.y *= 0.93
		_copy_frame(source)
		_project_hem(source)
	for i in _walls.size():
		var wall := _walls[i]
		var rect := wall.get_rect()
		var from := wall.to_global(rect.position)
		var size := wall.to_global(rect.end) - from
		_look.set_shader_parameter(&"wall_a_rect" if i == 0 else &"wall_b_rect",
			Vector4(from.x, from.y, size.x, size.y))
	var wall_material := _walls[0].material as ShaderMaterial
	if wall_material != null:
		_look.set_shader_parameter(&"dream_wave", wall_material.get_shader_parameter(&"dream_wave"))


func _copy_frame(source: AnimatedSprite2D) -> void:
	var frame := source.sprite_frames.get_frame_texture(source.animation, source.frame) as AtlasTexture
	if frame != _bound_frame and frame != null:
		var sheet := frame.atlas.resource_path.get_file().get_basename()
		if SHEETS.has(sheet):
			_bound_frame = frame
			_look.set_shader_parameter(&"silhouette", SHEETS[sheet])
			_look.set_shader_parameter(&"frame_start", frame.region.position)
	_look.set_shader_parameter(&"sprite_offset", source.offset)
	_look.set_shader_parameter(&"flip_shadow", source.flip_h)
	var hem_px := 484.0
	if source.animation == &"walk":
		hem_px = 487.0
	elif source.animation == &"idle":
		hem_px = 511.0
	_hem_y = source.offset.y + hem_px - 256.0


func _project_hem(source: AnimatedSprite2D) -> void:
	var anchor := source.global_position
	var clearance := maxf(float(_ground_at.call(anchor.x)) - anchor.y, 0.0)
	# 在投影的实际落点取坡高，只伸缩裙摆以下。跳跃时保留丽娘离地的高度。
	var hem := Vector3(
		_hem_at(-HEM_SAMPLE_X, clearance), _hem_at(0.0, clearance),
		_hem_at(HEM_SAMPLE_X, clearance))
	_look.set_shader_parameter(&"hem", Vector4(hem.x, hem.y, hem.z, _hem_y))


func _hem_at(x: float, clearance: float) -> float:
	var foot := to_global(Vector2(x, _hem_y))
	var floor_y: float = _ground_at.call(foot.x)
	return to_local(Vector2(foot.x, floor_y - clearance + GROUND_OVERLAP)).y


## 演出替身只有 chase_idle_right 第 0 帧，分件剪影就是按这一帧切的。
func stage(actor: AnimatedSprite2D) -> void:
	_stand_in = actor
	_rest_rig()
	_rig_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_look.set_shader_parameter(&"use_rig", true)
	_look.set_shader_parameter(&"scene_strength", 1.0)
	_process(0.0)


func waist() -> Vector2:
	return to_global(WAIST)


## t 为家丁伸手起算的秒数；grip 为家丁掌心（世界坐标），扣住后影子挂在这只手上。
func pose_struggle(t: float, grip: Vector2) -> void:
	if t < GRIP_SECONDS and not _detached:
		return
	_detached = true
	var lean := _curve(LEAN_KEYS, t)
	var hold := _frame_point(WAIST) - WAIST_PIVOT
	# 扣点始终落在掌下：躯干绕腰转，但整件挂在手上。
	_torso.rotation = lean
	_torso.position = _frame_point(to_local(grip)) - hold.rotated(lean)
	_head.rotation = _curve(HEAD_KEYS, t)
	_near_arm.rotation = _curve(NEAR_ARM_KEYS, t)
	_far_arm.rotation = _curve(FAR_ARM_KEYS, t)
	# 裙摆：腰随手走，脚先钉住，泄力后才被拖着滑过去。
	var drift := _torso.position.x - WAIST_PIVOT.x
	var heel := drift * _curve(HEEL_KEYS, t)
	_skirt.position = HEM_PIVOT + Vector2(heel, 0.0)
	var span := _torso.position - _skirt.position
	_skirt.skew = atan2(span.x, -span.y)
	_skirt.scale = Vector2(1.0, span.length() / (HEM_PIVOT.y - WAIST_PIVOT.y))
	_look.set_shader_parameter(&"grip_local", to_local(grip))


func set_dissolve(amount: float) -> void:
	_look.set_shader_parameter(&"dissolve", amount)


func finish() -> void:
	_gone = true
	_stand_in = null
	_rig_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	hide()


func reset() -> void:
	_gone = false
	_detached = false
	_stand_in = null
	_rest_rig()
	_rig_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_look.set_shader_parameter(&"use_rig", false)
	for parameter in [&"dissolve", &"scene_strength"]:
		_look.set_shader_parameter(parameter, 0.0)
	_process(0.0)


func _frame_point(local: Vector2) -> Vector2:
	var offset: Vector2 = _look.get_shader_parameter(&"sprite_offset")
	return local - offset + FRAME_ORIGIN


func _build_rig() -> void:
	_rig_view = SubViewport.new()
	_rig_view.name = "StruggleRig"
	_rig_view.size = FRAME_SIZE
	_rig_view.transparent_bg = true
	_rig_view.disable_3d = true
	_rig_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	_rig_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_rig_view)
	_skirt = _rig_joint(_rig_view, &"skirt", HEM_PIVOT, Vector2.ZERO)
	_torso = _rig_joint(_rig_view, &"torso", WAIST_PIVOT, Vector2.ZERO)
	_head = _rig_joint(_torso, &"head", NECK_PIVOT, WAIST_PIVOT)
	_near_arm = _rig_joint(_torso, &"near_arm", SHOULDER_PIVOT, WAIST_PIVOT)
	_far_arm = _rig_joint(_torso, &"far_arm", ELBOW_PIVOT, WAIST_PIVOT)
	_rest_rig()


func _rig_joint(parent: Node, part: StringName, pivot: Vector2, parent_pivot: Vector2) -> Node2D:
	var joint := Node2D.new()
	joint.name = String(part).to_pascal_case()
	joint.position = pivot - parent_pivot
	parent.add_child(joint)
	var sprite := Sprite2D.new()
	sprite.texture = RIG_TEXTURES[part]
	sprite.centered = false
	sprite.offset = -pivot
	joint.add_child(sprite)
	return joint


func _rest_rig() -> void:
	_skirt.position = HEM_PIVOT
	_skirt.skew = 0.0
	_skirt.scale = Vector2.ONE
	_torso.position = WAIST_PIVOT
	for joint in [_torso, _head, _near_arm, _far_arm]:
		joint.rotation = 0.0


## 分段三次 Hermite：极值关键帧切线为零，不额外回弹；回弹都写在关键帧里。
static func _curve(keys: Array, t: float) -> float:
	var last := keys.size() - 1
	if t <= keys[0][0]:
		return keys[0][1]
	if t >= keys[last][0]:
		return keys[last][1]
	var i := 0
	while keys[i + 1][0] < t:
		i += 1
	var t0: float = keys[i][0]
	var t1: float = keys[i + 1][0]
	var span := t1 - t0
	var u := (t - t0) / span
	var m0 := _slope(keys, i) * span
	var m1 := _slope(keys, i + 1) * span
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * keys[i][1] + (u3 - 2.0 * u2 + u) * m0 \
		+ (-2.0 * u3 + 3.0 * u2) * keys[i + 1][1] + (u3 - u2) * m1


static func _slope(keys: Array, i: int) -> float:
	if i == 0 or i == keys.size() - 1:
		return 0.0
	var before: float = (keys[i][1] - keys[i - 1][1]) / (keys[i][0] - keys[i - 1][0])
	var after: float = (keys[i + 1][1] - keys[i][1]) / (keys[i + 1][0] - keys[i][0])
	if before * after <= 0.0:
		return 0.0
	var slope: float = (keys[i + 1][1] - keys[i - 1][1]) / (keys[i + 1][0] - keys[i - 1][0])
	# Fritsch–Carlson：切线不超过两侧斜率的 3 倍，相邻关键帧再近也不越过。
	var limit := 3.0 * minf(absf(before), absf(after))
	return clampf(slope, -limit, limit)
