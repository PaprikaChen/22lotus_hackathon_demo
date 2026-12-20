@tool
extends Node2D
## 家丁 boss 的骨骼表现层（2026-12-17，第一阶段）。
##
## 读 PSD 导出的图层（jiading_boss_layout.json）和骨骼配置（jiading_boss_rig.json，
## PSD 画布像素坐标），运行时生成 Skeleton2D + Bone2D，每个图层一个贴图网格
## Polygon2D（按格子切、只留有像素的格子），网格点权重按到骨头的距离算。
## 生成的节点是内部子节点，不存进场景；改骨骼就改 rig json。
##
## 动作全是程序驱动（WorldTimeManager 的缩放时间，神之力下跟着变慢）：
##   蠕动：一涌一停地往左挪，涌的时候上身前倾、底座压扁；
##   手臂：每节骨头按正弦摆，相位从肩往手腕依次滞后（波往外传），各条手臂
##         相位按黄金角错开、频率略有不同，同一帧方向都不一样；
##   肿块：每个鼓包一根骨头，小幅胀缩。眼睛、帽子和身体绑同一组骨头，跟着鼓。
##   受伤（play_hurt）：被砸的一下上身往后仰、底座压扁、整体抖、泛红，手臂乱甩
##         后往回缩，肿块猛胀，眼睛全闭；之后保持轻微抽搐，直到 end_hurt()。
##         受伤计时走真实时间（演出时世界是暂停的，也不该被神之力拖慢）。
## 原点 = 底座贴地的那一点（rig json 的 ground_point）。

const LAYOUT_PATH := "res://assets/art/sprites/jiading_boss/jiading_boss_layout.json"
const RIG_PATH := "res://scenes/enemies/jiading_boss/jiading_boss_rig.json"
const TEX_DIR := "res://assets/art/sprites/jiading_boss/"
const INK_DISSOLVE := preload("res://assets/shaders/jiading_ink_dissolve.gdshader")
## 网格格子边长（PSD 像素）：手臂细、要弯得顺，格子小一些。
const ARM_CELL: int = 36
const BODY_CELL: int = 56
const GOLDEN_ANGLE: float = 2.39996
## 底座以下（PSD y）完全跟底座走，往上这段距离内和脖子过渡。
const BASE_BLEND_FROM: float = 2380.0
const BASE_BLEND_TO: float = 2500.0
const TRUNK_SIGMA: float = 420.0

## PSD 原尺寸 → 游戏里的缩放（3345px 高 × 0.17 ≈ 570px，玩家约 222px）。
@export var display_scale: float = 0.17:
	set(value):
		display_scale = value
		_apply_scale()
@export var playing: bool = true
## 自己往左挪（测试房间用；接进关卡后由 AI 决定要不要开）。
@export var crawl_enabled: bool = true
## 关掉自动睁闭眼时，两组眼睛都按这个来。
@export var eyes_closed: bool = false:
	set(value):
		eyes_closed = value
		_apply_eyes()

@export_group("蠕动")
## 一涌一停的周期（秒）。
@export var crawl_period: float = 1.4
## 平均往左的速度（世界 px/s）。
@export var crawl_speed: float = 70.0
## 0 = 匀速，1 = 两次涌动之间完全停住。
@export_range(0.0, 1.0) var crawl_surge: float = 0.8
## 涌的时候上身往左前倾的角度。
@export var lean_degrees: float = 6.0
## 底座压扁拉伸的幅度。
@export var base_squash: float = 0.09

@export_group("手臂")
@export var arm_period: float = 1.7
## 各条手臂周期的随机差异（±比例）。
@export var arm_period_jitter: float = 0.18
## 肩部 / 手腕那一节的摆幅（度），中间按节数插值；角度沿骨链累加。
@export var arm_root_degrees: float = 2.5
@export var arm_tip_degrees: float = 8.0
## 相邻两节的相位滞后（弧度），越大越像波从肩往外甩。
@export var arm_wave_lag: float = 0.65
## 身体往前涌时手臂一起往前扒的角度。
@export var arm_crawl_degrees: float = 3.0
## rig json 里 elbow 摆幅的倍率（最上面那条胳膊的肘部上下弯）。
@export var elbow_scale: float = 1.0

@export_group("眼睛")
## 两组眼睛各自睁闭：每段睁着 / 闭着的时长在范围里随机取（两组种子不同），
## 所以都睁、都闭、一组睁一组闭会不规则地交替出现。种子固定，每次播放一样。
@export var blink_enabled: bool = true:
	set(value):
		blink_enabled = value
		_apply_eyes()
## 每段睁着的秒数范围（最短、最长）。
@export var eye_open_range := Vector2(0.5, 1.8):
	set(value):
		eye_open_range = value
		_reset_eye_marks()
## 每段闭着的秒数范围（最短、最长）。
@export var eye_closed_range := Vector2(0.45, 1.3):
	set(value):
		eye_closed_range = value
		_reset_eye_marks()
@export var eye_seed: int = 22:
	set(value):
		eye_seed = value
		_reset_eye_marks()
## 闭眼时停在半睁那一帧的秒数（慢慢合上）。
@export var eye_close_half_seconds: float = 0.2
## 睁眼时停在半睁那一帧的秒数（一下睁开）。
@export var eye_open_half_seconds: float = 0.05

@export_group("往前够")
## 偶尔往行进方向（左）够一下的手臂（rig json 里 arms 的下标）。
@export var reach_arms: PackedInt32Array = PackedInt32Array([1, 4, 7, 9]):
	set(value):
		reach_arms = value
		_reset_reach_marks()
## 两次够之间隔多少秒（最短、最长，随机取）。
@export var reach_interval := Vector2(2.5, 6.0):
	set(value):
		reach_interval = value
		_reset_reach_marks()
## 一次够的全过程秒数（收肘 → 伸出 → 停一下 → 收回）。
@export var reach_seconds: float = 1.3
## 收肘时间，和出手动画共用神之力缩放后的时间。
@export_range(0.0, 0.4, 0.01) var reach_windup_seconds: float = 0.0
## 够的时候整条手臂拉长的比例（手掌不拉长）。
@export var reach_stretch: float = 0.3
## 够的时候手臂朝正左方转过去的比例（0 = 不转，1 = 完全转平）。
@export var reach_aim: float = 0.45
@export var reach_seed: int = 7:
	set(value):
		reach_seed = value
		_reset_reach_marks()

@export_group("碰撞")
## 每只手掌的命中半径（世界 px）。只罩住掌心，手指尖留在外面，宁可擦边不算。
@export var hand_hit_radius: float = 14.0
## 掌心在最后一节骨头上的位置：0 = 腕关节，1 = 指尖。
@export_range(0.0, 1.0) var hand_hit_along: float = 0.55

@export_group("受伤")
## 被砸那一下到缓过来的秒数（之后停在 hurt_hold 的余震里）。
@export var hurt_seconds: float = 1.4
## 缓过来之后余震的强度（0..1），一直保持到 end_hurt()。
@export_range(0.0, 1.0) var hurt_hold: float = 0.3
## end_hurt() 之后余震淡出的秒数。
@export var hurt_release_seconds: float = 0.35
@export var hurt_lean_degrees: float = 14.0
@export var hurt_flail_degrees: float = 22.0
@export var hurt_squash: float = 0.16
@export var hurt_shake_px: float = 40.0
@export var hurt_lump_swell: float = 0.22
@export var hurt_tint := Color(1.0, 0.42, 0.42)
## 被压扁（crush = 1）时竖直方向缩掉的比例、横向胀开的比例。以底座贴地点为中心缩放。
@export var crush_squash_y: float = 0.23
@export var crush_bulge_x: float = 0.045

## 被重物压扁的程度：0 = 原样，1 = 压到 crush_squash_y（允许略超 1 做回弹）。演出直接写。
var crush: float = 0.0
## 抬脸看悬挂的匾额。演出用，和日常受伤/出手分开。
var plaque_notice: float = 0.0
var _ink_material: ShaderMaterial

@export_group("肿块")
@export var lump_amount: float = 0.09
@export var lump_period: float = 2.3

var _rig: Node2D = null
var _skeleton: Skeleton2D = null
var _bones: Dictionary = {} # name -> Bone2D
var _rest_rot: Dictionary = {} # Bone2D -> float
## 出窗时先从窗内探出前手，后排手臂分批伸展，最后才让躯干越过窗沿。
const WINDOW_SECONDS := 3.25
var _window_progress: float = 1.0
var _hat_rest: Vector2
var _window_gaze: float = 0.0
var _arm_meshes: Dictionary = {}
var _body_meshes: Array[Polygon2D] = []
var _arm_bones: Array = [] # [[Bone2D, ...] per arm]
var _arm_elbows: Array = [] # 每条手臂的 elbow 配置（没有就是空字典）
var _arm_dirs: Array[float] = [] # 每条手臂静止时肩 → 指尖的方向（弧度）
var _arm_tip_offsets: Array[Vector2] = [] # 每条手臂：指尖相对最后一节骨头（PSD 像素）
## 每条“会够”的手臂的出手时刻，按需往后生成；键 = 手臂下标。
var _reach_marks: Dictionary = {}
var _reach_rngs: Dictionary = {}
var _lump_bones: Array[Bone2D] = []
## 每组眼睛 [睁眼, 半睁, 闭眼] 三个网格，下标 0 = 眼睛1、1 = 眼睛2。
var _eye_groups: Array = [[null, null, null], [null, null, null]]
## 每组眼睛的切换时刻（秒，从 0 开始；第偶数段睁、第奇数段闭），按需往后生成。
var _eye_marks: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var _eye_rngs: Array[RandomNumberGenerator] = []
var _ground := Vector2.ZERO
var _t: float = 0.0
## 受伤：<0 = 没在受伤；否则是从挨打起的真实秒数。
var _hurt_t: float = -1.0
## end_hurt() 之后开始淡出的时刻（<0 = 还在保持）。
var _hurt_release_at: float = -1.0
var _river_wounded: bool = false
## 匾额终击只驱动这一条前臂，普通追击仍用原来的程序动作。
const PLAQUE_ARM := 9
const PLAQUE_FOLDED_ARM := [-0.76, -0.69, -0.37, 0.18, 0.48]
var plaque_staged := false
var _plaque_grip_weight := 0.0
var _plaque_grip_target := Vector2.ZERO
var _plaque_hand_curl := 0.0
var _plaque_arm_vertices := PackedVector2Array()
var _plaque_arm_ink: ShaderMaterial


func _ready() -> void:
	_build()


func _process(delta: float) -> void:
	if not playing or _skeleton == null:
		return
	var d := delta
	var wtm := get_node_or_null(^"/root/WorldTimeManager")
	if wtm != null and not Engine.is_editor_hint():
		d = wtm.get_scaled_delta(delta)
	_t += d
	_window_gaze = maxf(0.0, _window_gaze - delta)
	if _hurt_t >= 0.0:
		_hurt_t += delta
		if _hurt_release_at >= 0.0 and _hurt_t >= _hurt_release_at + hurt_release_seconds:
			_hurt_t = -1.0
			_hurt_release_at = -1.0
	var surge := _pose(_t)
	_apply_eyes()
	if crawl_enabled and not Engine.is_editor_hint():
		position.x -= crawl_speed * lerpf(1.0, 2.0 * surge, crawl_surge) * d


## 0..1：当前涌动的强度（0 = 停，1 = 涌到最猛）。
func get_surge() -> float:
	return 0.5 - 0.5 * cos(TAU * _t / maxf(crawl_period, 0.01))


## 挨打：从头播受伤动作，之后停在余震里，直到 end_hurt()。
func play_hurt() -> void:
	_hurt_t = 0.0
	_hurt_release_at = -1.0


## 结束受伤：余震在 hurt_release_seconds 里淡出。
func end_hurt() -> void:
	if _hurt_t >= 0.0 and _hurt_release_at < 0.0:
		_hurt_release_at = maxf(_hurt_t, hurt_seconds)
		_hurt_t = maxf(_hurt_t, hurt_seconds)


func set_river_wounded(wounded: bool) -> void:
	_river_wounded = wounded


func set_ink_dissolve(amount: float) -> void:
	if _ink_material == null:
		if amount <= 0.0:
			return
		_ink_material = ShaderMaterial.new()
		_ink_material.shader = INK_DISSOLVE
		for mesh in _rig.get_children():
			if mesh is Polygon2D:
				mesh.material = _ink_material
	_ink_material.set_shader_parameter(&"ground_y", global_position.y)
	_ink_material.set_shader_parameter(&"dissolve", amount)
	if _plaque_grip_weight > 0.0 and _arm_meshes.has(PLAQUE_ARM):
		if _plaque_arm_ink == null:
			_plaque_arm_ink = _ink_material.duplicate()
		(_arm_meshes[PLAQUE_ARM] as Polygon2D).material = _plaque_arm_ink
		_plaque_arm_ink.set_shader_parameter(&"ground_y", global_position.y)
		_plaque_arm_ink.set_shader_parameter(&"hold_radius", 46.0)
		_plaque_arm_ink.set_shader_parameter(&"hold_point", get_plaque_grip())
		_plaque_arm_ink.set_shader_parameter(&"dissolve", amount)


func pose_plaque_grip(target: Vector2, weight: float, curl: float) -> void:
	_plaque_grip_target = target
	_plaque_grip_weight = weight
	if not is_equal_approx(_plaque_hand_curl, curl):
		_plaque_hand_curl = curl
		_curl_plaque_fingers()
	_pose(_t)


func get_plaque_grip() -> Vector2:
	var chain: Array = _arm_bones[PLAQUE_ARM]
	var wrist: Bone2D = chain.back()
	return wrist.to_global(_arm_tip_offsets[PLAQUE_ARM] * 0.57)


func clear_plaque_grip() -> void:
	plaque_staged = false
	_plaque_grip_weight = 0.0
	_plaque_hand_curl = 0.0
	if _arm_meshes.has(PLAQUE_ARM) and not _plaque_arm_vertices.is_empty():
		var mesh: Polygon2D = _arm_meshes[PLAQUE_ARM]
		mesh.polygon = _plaque_arm_vertices
		mesh.material = _ink_material


func _aim_plaque_hand() -> void:
	var chain: Array = _arm_bones[PLAQUE_ARM]
	var wrist: Bone2D = chain.back()
	var rotations := PackedFloat32Array()
	var positions := PackedVector2Array()
	for bone: Bone2D in chain:
		rotations.append(bone.rotation)
		positions.append(_rig.to_local(bone.global_position))
	var hand := _arm_tip_offsets[PLAQUE_ARM] * 0.57
	var direction := Vector2(-1.0, 0.19 + 0.11 * _plaque_hand_curl).normalized()
	var wrist_goal := _rig.to_local(_plaque_grip_target) - direction * hand.length()
	var lengths := PackedFloat32Array()
	var max_reach := 0.0
	var last := positions.size() - 1
	for i in last:
		var length := positions[i].distance_to(positions[i + 1])
		lengths.append(length)
		max_reach += length
	var shoulder := positions[0]
	var heading := shoulder.direction_to(wrist_goal)
	wrist_goal = shoulder + heading * minf(shoulder.distance_to(wrist_goal), max_reach - 0.1)
	# 从受压姿态出发，沿腕点向肩逐节回推，再固定肩位置往外解。
	for pass_index in 36:
		positions[last] = wrist_goal
		for i in range(last - 1, -1, -1):
			positions[i] = positions[i + 1] + positions[i + 1].direction_to(positions[i]) * lengths[i]
		positions[0] = shoulder
		for i in last:
			positions[i + 1] = positions[i] + positions[i].direction_to(positions[i + 1]) * lengths[i]
		if positions[last].distance_squared_to(wrist_goal) < 2.25:
			break
	for i in last:
		var joint: Bone2D = chain[i]
		var next: Bone2D = chain[i + 1]
		var pivot := _rig.to_local(joint.global_position)
		var current := _rig.to_local(next.global_position) - pivot
		joint.rotation += current.angle_to(positions[i + 1] - positions[i])
	var palm_dir := _rig.to_local(wrist.to_global(hand)) - _rig.to_local(wrist.global_position)
	wrist.rotation += palm_dir.angle_to(direction)
	for i in chain.size():
		var bone: Bone2D = chain[i]
		bone.rotation = lerp_angle(rotations[i], bone.rotation, _plaque_grip_weight)


func _curl_plaque_fingers() -> void:
	var mesh: Polygon2D = _arm_meshes[PLAQUE_ARM]
	if _plaque_arm_vertices.is_empty():
		_plaque_arm_vertices = mesh.polygon
	var wrist: Bone2D = _arm_bones[PLAQUE_ARM].back()
	# 网格是 PSD 静止坐标，取每节的静止偏移还原腕点。
	var origin := Vector2.ZERO
	var bone: Bone2D = wrist
	while bone != null:
		origin += bone.rest.origin
		bone = bone.get_parent() as Bone2D
	var axis := _arm_tip_offsets[PLAQUE_ARM].normalized()
	var across := axis.orthogonal()
	var vertices := _plaque_arm_vertices.duplicate()
	for i in vertices.size():
		var displacement := vertices[i] - origin
		var lateral := displacement.dot(across)
		var forward := displacement.dot(axis)
		var knuckle := lerpf(107.0, 153.0, smoothstep(-75.0, 80.0, lateral))
		var finger := smoothstep(knuckle, knuckle + 125.0, forward) * _plaque_hand_curl
		vertices[i] += (axis * -70.0 + across * 92.0) * finger
	mesh.polygon = vertices


## 被压扁后头顶离地多高的比例（1 = 原高）。
func get_crush_height_ratio(amount: float) -> float:
	return 1.0 - crush_squash_y * amount


func is_hurt() -> bool:
	return _hurt_t >= 0.0


## 受伤强度 0..1：挨打瞬间冲到 1，hurt_seconds 内落到 hurt_hold，end_hurt 后淡出到 0。
func get_hurt_amount() -> float:
	if _hurt_t < 0.0:
		return 0.0
	var t := _hurt_t
	var k: float
	if t < 0.06:
		k = t / 0.06
	elif t < hurt_seconds:
		var u := (t - 0.06) / maxf(hurt_seconds - 0.06, 0.01)
		k = lerpf(1.0, hurt_hold, 1.0 - pow(1.0 - u, 2.0))
	else:
		k = hurt_hold
	if _hurt_release_at >= 0.0:
		k *= 1.0 - clampf((t - _hurt_release_at) / maxf(hurt_release_seconds, 0.01), 0.0, 1.0)
	return k


func get_arm_count() -> int:
	return _arm_bones.size()


## 第 arm 条手臂第 k 节骨头相对静止姿势转了多少（弧度）。
func get_arm_bend(arm: int, k: int) -> float:
	var b: Bone2D = _arm_bones[arm][k]
	return b.rotation - float(_rest_rot[b])


## 某条手臂某节骨头的世界坐标（测试用：手臂根部始终连着身体）。
func get_bone_global(bone_name: String) -> Vector2:
	return (_bones[bone_name] as Bone2D).global_position


## 每只手掌心此刻的世界坐标（跟着骨骼动；追击者用它放手部碰撞）。
func get_hand_hit_points() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in _arm_bones.size():
		var chain: Array = _arm_bones[i]
		var last: Bone2D = chain[chain.size() - 1]
		out.append(last.global_transform * (_arm_tip_offsets[i] * hand_hit_along))
	return out


func get_skeleton() -> Skeleton2D:
	return _skeleton


# --- 动作 ----------------------------------------------------------------------

## 由过场逐帧驱动。网格始终绑定原骨架，手掌先于肩背穿过窗洞。
func set_window_progress(progress: float) -> void:
	if _window_progress < 1.0 and progress >= 1.0:
		_window_gaze = .8
	_window_progress = clampf(progress, 0.0, 1.0)
	var body := smoothstep(.435, .60, _window_progress)
	for mesh in _body_meshes:
		mesh.modulate.a = smoothstep(.40, .52, _window_progress) if mesh.name == &"hat" else body
	for i: int in _arm_meshes:
		var arm: Polygon2D = _arm_meshes[i]
		arm.modulate.a = smoothstep(0.0, 0.36, _window_reach(i))
	_pose(_t)
	_apply_eyes()


## 同一拍从对话框、领口传到挤出窗子的躯干，停顿时仍走实时时钟。
func window_pulse() -> float:
	var phase: float = Time.get_ticks_msec() * .001 * TAU / 1.06
	return pow(.5 + .5 * sin(phase), 3.0)


func _window_reach(i: int) -> float:
	# 6 号先摸窗沿，再两只撑住，最后七只在半秒内交错涌出。
	const START := [1.79, 1.68, 1.57, 1.73, 1.62, 1.50, .35, .95, 1.20, 1.45]
	var seconds: float = _window_progress * WINDOW_SECONDS
	var duration: float = .60 if i == 6 else (.32 if i == 7 or i == 8 else .30)
	return smoothstep(START[i], START[i] + duration, seconds)


func _pose(t: float) -> float:
	var c := TAU * t / maxf(crawl_period, 0.01)
	var hurt := get_hurt_amount() * (1.0 - 0.85 * crush)
	var ht := maxf(_hurt_t, 0.0)
	# 挨打时涌动停下来，换成受伤的动作。
	var surge := (0.5 - 0.5 * cos(c)) * (1.0 - hurt)
	# 上身：涌的时候往左前倾，上半截稍微滞后一点回弹；受伤往后（右）仰、上半截打颤。
	var shiver := sin(ht * 31.0)
	_rot(&"trunk_1", -deg_to_rad(lean_degrees) * surge + deg_to_rad(hurt_lean_degrees) * hurt)
	_rot(&"trunk_2", deg_to_rad(lean_degrees) * 0.35 * sin(c - 0.9) * (1.0 - hurt)
		+ deg_to_rad(hurt_lean_degrees) * 0.4 * hurt * shiver)
	_rot(&"trunk_3", -deg_to_rad(lean_degrees) * 0.25 * sin(c - 1.6) * (1.0 - hurt)
		- deg_to_rad(hurt_lean_degrees) * 0.35 * hurt)
	var base: Bone2D = _bones[&"base"]
	var s := base_squash * sin(c) * (1.0 - hurt) + hurt_squash * hurt
	# 压力先到肩颈，再传到底座。
	var load_base := smoothstep(0.46, 1.0, crush)
	var load_shoulders := smoothstep(0.0, 0.68, crush)
	base.scale = Vector2(1.0 + s + load_base * 0.09, 1.0 - s - load_base * 0.07)
	(_bones[&"trunk_2"] as Bone2D).rotation -= deg_to_rad(16.0) * load_shoulders
	(_bones[&"trunk_3"] as Bone2D).rotation += deg_to_rad(22.0) * load_shoulders
	(_bones[&"trunk_3"] as Bone2D).rotation += deg_to_rad(11.0) * plaque_notice
	var landing: float = smoothstep(.877, 1.0, _window_progress)
	var lift: float = sin(PI * landing) * (1.0 - landing)
	var hat: Bone2D = _bones[&"hat"]
	hat.position = _hat_rest + Vector2(17.0, -84.0) * lift
	_rot(&"hat", deg_to_rad(8.0) * plaque_notice - deg_to_rad(7.0) * load_shoulders + .21 * lift)
	# 肩背卡在窗沿时先蜷缩，挤出以后才挺直。
	var squeeze := sin(PI * smoothstep(.43, .88, _window_progress)) if _window_progress < .88 else 0.0
	var pulse: float = window_pulse() if squeeze > 0.0 else 0.0
	(_bones[&"trunk_1"] as Bone2D).rotation -= 0.24 * squeeze
	(_bones[&"trunk_2"] as Bone2D).rotation += 0.36 * squeeze
	# 手臂：波从肩往手腕传，各条错开。
	var windup_seconds := _reach_windup_duration()
	for i in _arm_bones.size():
		var chain: Array = _arm_bones[i]
		var h := sin(float(i) * 12.9898) # -1..1，每条手臂固定
		var w := TAU / (arm_period * (1.0 + arm_period_jitter * h))
		var phase := float(i) * GOLDEN_ANGLE
		var n := chain.size()
		var elapsed := _reach_elapsed(i, t)
		var reach := _reach_amount(elapsed, windup_seconds) * (1.0 - plaque_notice) * (1.0 - crush)
		var windup := 0.0
		if elapsed >= 0.0 and elapsed < windup_seconds and _window_progress >= 1.0:
			var u := elapsed / windup_seconds
			windup = smoothstep(0.0, 0.45, u) * (1.0 - 0.72 * smoothstep(0.6, 1.0, u))
		elif windup_seconds > 0.0 and elapsed >= windup_seconds and _window_progress >= 1.0:
			# 开始伸手时先松开卷起的手腕，再伸直手臂。
			windup = 0.28 * (1.0 - smoothstep(0.0, 0.07, elapsed - windup_seconds))
		windup *= (1.0 - hurt) * (1.0 - crush) * (1.0 - plaque_notice)
		var unfold := _window_reach(i) if _window_progress < 1.0 else 1.0
		var pull := unfold * (1.0 - smoothstep(0.53, 0.94, _window_progress))
		reach = lerpf(reach, 1.0, pull)
		for k in n:
			var f := float(k) / float(maxi(n - 1, 1))
			var amp := deg_to_rad(lerpf(arm_root_degrees, arm_tip_degrees, f))
			amp *= (1.0 - 0.6 * reach) * (1.0 - 0.64 * plaque_notice)
			var a := amp * sin(w * t + phase - float(k) * arm_wave_lag)
			if k == 0:
				a -= deg_to_rad(arm_crawl_degrees) * (surge - 0.5)
			var elbow: Dictionary = _arm_elbows[i]
			if not elbow.is_empty() and int(elbow.joint) == k:
				# 原画里本来弯着的肘部：一会往上弯、一会往下弯（幅度大、慢一些）。
				var ew := TAU / maxf(float(elbow.period), 0.1)
				a += deg_to_rad(float(elbow.degrees) * elbow_scale) * sin(ew * t + phase + 1.3)
			if k == 0 and reach > 0.0:
				# 往前够：整条手臂朝正左方转过去一些。
				a += wrapf(PI - _arm_dirs[i], -PI, PI) * reach_aim * reach
			if k == 2:
				a += 0.48 * windup
			if k == n - 1:
				a += 0.72 * windup
			if hurt > 0.0:
				# 受伤：各节快速乱甩（越往手腕越大）。
				a += deg_to_rad(hurt_flail_degrees) * hurt * (0.35 + 0.65 * f) \
					* sin(ht * (19.0 + 3.0 * h) + float(i) * 1.7 + float(k) * 0.9)
			# 手腕比肩晚收力，压住后停止主动挥动。
			var settle := smoothstep(0.45 * f, 1.0, crush)
			a = lerpf(a, deg_to_rad(-3.0 + 2.0 * h), settle)
			if plaque_staged and i != PLAQUE_ARM:
				# 受压的手从前方垂下，肘和腕向躯干回折，留出最后出手的净空。
				var weighted := maxf(0.58, smoothstep(0.12, 0.82, crush))
				var lower := 0.76 if i < 3 or i == 8 else 1.0
				a = lerpf(a, PLAQUE_FOLDED_ARM[k] * lower, weighted)
			a += (1.0 - unfold) * (0.56 if k < 2 else -0.32)
			a += pull * 0.12 * sin(phase + f * PI + _window_progress * 17.0)
			var b: Bone2D = chain[k]
			b.rotation = float(_rest_rot[b]) + a
		# 往前够：从肩膀起整条拉长，手掌那节反向缩回去，手不变形。
		# 受伤时整条手臂往回缩一些。
		var stretch := (1.0 + reach_stretch * reach - 0.19 * windup) * (1.0 - 0.22 * hurt)
		stretch *= lerpf(0.23, 1.0, unfold) + 0.42 * pull
		(chain[0] as Bone2D).scale = Vector2(stretch, 1.0)
		(chain[n - 1] as Bone2D).scale = Vector2(1.0 / stretch, 1.0)
	# 肿块：各自小幅胀缩。
	for i in _lump_bones.size():
		var lw := TAU / (lump_period * (1.0 + 0.2 * sin(float(i) * 7.31)))
		var k2 := 1.0 + lump_amount * sin(lw * t + float(i) * GOLDEN_ANGLE)
		k2 += hurt_lump_swell * hurt * (0.6 + 0.4 * sin(ht * 13.0 + float(i) * 2.1))
		k2 += squeeze * (.12 + .15 * pulse + .14 * sin(_window_progress * 29.0 - float(i) * 1.7))
		_lump_bones[i].scale = Vector2(k2, k2)
	if _rig != null:
		# 整体抖（PSD 像素，跟着缩放）+ 挨打一下泛红，之后慢慢褪。
		var jitter := Vector2(sin(ht * 53.0), sin(ht * 41.0 + 1.3)) * hurt_shake_px * hurt
		var squash := Vector2(1.0 + crush_bulge_x * load_base, get_crush_height_ratio(crush)) * display_scale
		_rig.scale = squash
		_rig.position = -_ground * squash + jitter * display_scale
		var flash := exp(-ht * 3.0) if hurt > 0.0 else 0.0
		_rig.modulate = Color.WHITE.lerp(hurt_tint, clampf(flash + 0.25 * hurt, 0.0, 1.0))
	if _plaque_grip_weight > 0.0:
		_aim_plaque_hand()
	return surge


func _rot(bone_name: StringName, offset: float) -> void:
	var b: Bone2D = _bones[bone_name]
	b.rotation = float(_rest_rot[b]) + offset


# --- 生成 ----------------------------------------------------------------------

func _build() -> void:
	if _rig != null:
		_rig.queue_free()
		_ink_material = null
	_bones.clear()
	_rest_rot.clear()
	_arm_meshes.clear()
	_body_meshes.clear()
	_arm_bones.clear()
	_arm_elbows.clear()
	_arm_dirs.clear()
	_arm_tip_offsets.clear()
	_lump_bones.clear()
	_eye_groups = [[null, null, null], [null, null, null]]
	var layout: Dictionary = _load_json(LAYOUT_PATH)
	var rig: Dictionary = _load_json(RIG_PATH)
	if layout.is_empty() or rig.is_empty():
		return
	_ground = _v(rig.ground_point)
	_rig = Node2D.new()
	_rig.name = "Rig"
	add_child(_rig, false, Node.INTERNAL_MODE_BACK)
	_skeleton = Skeleton2D.new()
	_skeleton.name = "Skeleton"
	_rig.add_child(_skeleton)
	_apply_scale()

	# 骨骼（坐标都是 PSD 画布坐标，子骨头位置 = 差值）。
	var trunk: Dictionary = rig.trunk
	var joints: Array = trunk.joints
	var root := _bone(&"root", _skeleton, _ground, Vector2.ZERO)
	_bone(&"base", root, _v(trunk.base), _ground)
	var t1 := _bone(&"trunk_1", root, _v(joints[0]), _ground)
	var t2 := _bone(&"trunk_2", t1, _v(joints[1]), _v(joints[0]))
	var t3 := _bone(&"trunk_3", t2, _v(joints[2]), _v(joints[1]))
	_bone(&"head_top", t3, _v(trunk.top), _v(joints[2]))
	_hat_rest = _bone(&"hat", t3, _v(trunk.hat), _v(joints[2])).position
	var lumps: Array = rig.lumps
	for i in lumps.size():
		var p := _v(lumps[i].pos)
		var parent_name := _nearest_trunk(p, trunk) if p.y < BASE_BLEND_TO else &"base"
		var lb := _bone(StringName("lump_%02d" % i), _bones[parent_name], p, _canvas_of(parent_name, trunk))
		_lump_bones.append(lb)
	var arms: Array = rig.arms
	for i in arms.size():
		var arm: Dictionary = arms[i]
		var pts: Array = arm.joints
		var parent: Bone2D = _bones[StringName(arm.parent)]
		var parent_pos := _canvas_of(StringName(arm.parent), trunk)
		var chain: Array[Bone2D] = []
		for k in pts.size():
			var bn := StringName("arm_%02d_%d" % [i, k])
			var b := _bone(bn, parent, _v(pts[k]), parent_pos)
			chain.append(b)
			parent = b
			parent_pos = _v(pts[k])
		_arm_bones.append(chain)
		_arm_elbows.append(arm.get("elbow", {}))
		_arm_dirs.append((_v(arm.tip) - _v(pts[0])).angle())
		_arm_tip_offsets.append(_v(arm.tip) - _v(pts[pts.size() - 1]))
	for b: Bone2D in _rest_rot.keys():
		b.rest = b.transform

	# 网格：按 PSD 层序画（stack_index 小的在下面）。
	var entries: Array = layout.entries
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.stack_index < b.stack_index)
	var arm_by_tex: Dictionary = {}
	for i in arms.size():
		arm_by_tex[String(arms[i].texture)] = i
	for e: Dictionary in entries:
		var tex_name := String(e.file).get_basename()
		var tex := load(TEX_DIR + String(e.file)) as Texture2D
		if tex == null:
			continue
		var origin := _v(e.canvas_pos)
		var poly: Polygon2D
		if arm_by_tex.has(tex_name):
			var ai: int = arm_by_tex[tex_name]
			poly = _mesh(tex, origin, ARM_CELL)
			_weight_arm(poly, ai, arms[ai], trunk)
		elif tex_name == "hat":
			poly = _mesh(tex, origin, BODY_CELL)
			_weight_single(poly, &"hat")
		else:
			poly = _mesh(tex, origin, BODY_CELL)
			_weight_body(poly, trunk, lumps)
		if arm_by_tex.has(tex_name):
			_arm_meshes[arm_by_tex[tex_name]] = poly
		else:
			_body_meshes.append(poly)
		poly.name = tex_name
		if tex_name.begins_with("eye_"):
			var g := 0 if tex_name.begins_with("eye_1") else 1
			var frame := 2 if tex_name.ends_with("_closed") else (1 if tex_name.ends_with("_half") else 0)
			_eye_groups[g][frame] = poly
	_apply_eyes()
	_pose(_t)


func _bone(bone_name: StringName, parent: Node, canvas_pos: Vector2, parent_canvas: Vector2) -> Bone2D:
	var b := Bone2D.new()
	b.name = String(bone_name)
	b.position = canvas_pos - parent_canvas
	b.set_autocalculate_length_and_angle(false)
	b.set_length(40.0)
	parent.add_child(b)
	_bones[bone_name] = b
	_rest_rot[b] = 0.0
	return b


func _canvas_of(bone_name: StringName, trunk: Dictionary) -> Vector2:
	match bone_name:
		&"trunk_1":
			return _v(trunk.joints[0])
		&"trunk_2":
			return _v(trunk.joints[1])
		&"trunk_3":
			return _v(trunk.joints[2])
		&"base":
			return _v(trunk.base)
	return _ground


func _nearest_trunk(p: Vector2, trunk: Dictionary) -> StringName:
	var best: StringName = &"trunk_1"
	var best_d := INF
	for n: StringName in [&"trunk_1", &"trunk_2", &"trunk_3"]:
		var d := p.distance_to(_canvas_of(n, trunk))
		if d < best_d:
			best_d = d
			best = n
	return best


## 贴图网格：按 cell 切格子，只留有像素的格子，每格两个三角形，相邻格子共用顶点。
func _mesh(tex: Texture2D, origin: Vector2, cell: int) -> Polygon2D:
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	var w := img.get_width()
	var h := img.get_height()
	var gw := ceili(float(w) / cell)
	var gh := ceili(float(h) / cell)
	var index: Dictionary = {}
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var polys: Array = []
	var step := maxi(cell / 6, 2)
	for gy in gh:
		for gx in gw:
			if not _cell_has_pixels(img, gx * cell, gy * cell, mini(cell, w - gx * cell), mini(cell, h - gy * cell), step):
				continue
			var ids: Array[int] = []
			for c: Vector2i in [Vector2i(gx, gy), Vector2i(gx + 1, gy), Vector2i(gx + 1, gy + 1), Vector2i(gx, gy + 1)]:
				if not index.has(c):
					var uv := Vector2(mini(c.x * cell, w), mini(c.y * cell, h))
					index[c] = verts.size()
					verts.append(origin + uv)
					uvs.append(uv)
				ids.append(index[c])
			polys.append(PackedInt32Array([ids[0], ids[1], ids[2]]))
			polys.append(PackedInt32Array([ids[0], ids[2], ids[3]]))
	var poly := Polygon2D.new()
	poly.texture = tex
	poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	poly.polygon = verts
	poly.uv = uvs
	poly.polygons = polys
	_rig.add_child(poly)
	poly.skeleton = poly.get_path_to(_skeleton)
	return poly


func _cell_has_pixels(img: Image, x0: int, y0: int, cw: int, ch: int, step: int) -> bool:
	var y := y0
	while y < y0 + ch:
		var x := x0
		while x < x0 + cw:
			if img.get_pixel(x, y).a > 0.03:
				return true
			x += step
		y += step
	# 边上一圈也看一下，细的手指不要漏掉。
	for k in range(0, cw, 2):
		if img.get_pixel(x0 + k, y0 + ch - 1).a > 0.03:
			return true
	for k in range(0, ch, 2):
		if img.get_pixel(x0 + cw - 1, y0 + k).a > 0.03:
			return true
	return false


func _weight_single(poly: Polygon2D, bone_name: StringName) -> void:
	var ws := PackedFloat32Array()
	ws.resize(poly.polygon.size())
	ws.fill(1.0)
	poly.add_bone(_skeleton.get_path_to(_bones[bone_name]), ws)


## 手臂：每节骨头管它到下一节（最后一节到指尖）那一段，按到线段的距离分权重；
## 肩部附近分一点给所挂的躯干骨，根部才连得住。
func _weight_arm(poly: Polygon2D, arm_index: int, arm: Dictionary, trunk: Dictionary) -> void:
	var pts: Array = arm.joints
	var seg_a: Array[Vector2] = []
	var seg_b: Array[Vector2] = []
	for k in pts.size():
		seg_a.append(_v(pts[k]))
		seg_b.append(_v(pts[k + 1]) if k + 1 < pts.size() else _v(arm.tip))
	var chain: Array = _arm_bones[arm_index]
	var verts := poly.polygon
	var n := verts.size()
	var weights: Array[PackedFloat32Array] = []
	for k in chain.size() + 1:
		var ws := PackedFloat32Array()
		ws.resize(n)
		weights.append(ws)
	var root_len := seg_a[0].distance_to(seg_b[0])
	for vi in n:
		var p := verts[vi]
		var total := 0.0
		var raw: Array[float] = []
		for k in chain.size():
			var len_k := maxf(seg_a[k].distance_to(seg_b[k]), 1.0)
			var d := _dist_to_segment(p, seg_a[k], seg_b[k])
			var w := exp(-pow(d / (len_k * 0.55), 2.0))
			raw.append(w)
			total += w
		var dp := p.distance_to(seg_a[0])
		var wp := 0.8 * exp(-pow(dp / (root_len * 0.45), 2.0))
		raw.append(wp)
		total += wp
		if total < 1e-6:
			# 离所有骨头都远：交给最近的一节。
			var best := 0
			var best_d := INF
			for k in chain.size():
				var d2 := _dist_to_segment(p, seg_a[k], seg_b[k])
				if d2 < best_d:
					best_d = d2
					best = k
			weights[best][vi] = 1.0
			continue
		for k in raw.size():
			weights[k][vi] = raw[k] / total
	for k in chain.size():
		poly.add_bone(_skeleton.get_path_to(chain[k]), weights[k])
	poly.add_bone(_skeleton.get_path_to(_bones[StringName(arm.parent)]), weights[chain.size()])


## 身体 / 眼睛：底座以下跟底座，往上按到躯干各节的距离分，再叠上肿块（高斯衰减）。
func _weight_body(poly: Polygon2D, trunk: Dictionary, lumps: Array) -> void:
	var j: Array = trunk.joints
	var seg_a: Array[Vector2] = [_v(j[0]), _v(j[1]), _v(j[2])]
	var seg_b: Array[Vector2] = [_v(j[1]), _v(j[2]), _v(trunk.top)]
	var trunk_bones: Array[StringName] = [&"trunk_1", &"trunk_2", &"trunk_3"]
	var verts := poly.polygon
	var n := verts.size()
	var names: Array[StringName] = [&"base"]
	names.append_array(trunk_bones)
	for i in _lump_bones.size():
		names.append(StringName(_lump_bones[i].name))
	var weights: Array[PackedFloat32Array] = []
	for k in names.size():
		var ws := PackedFloat32Array()
		ws.resize(n)
		weights.append(ws)
	for vi in n:
		var p := verts[vi]
		var base_w := smoothstep(BASE_BLEND_FROM, BASE_BLEND_TO, p.y)
		var tw: Array[float] = []
		var tsum := 0.0
		for k in 3:
			var w := exp(-pow(_dist_to_segment(p, seg_a[k], seg_b[k]) / TRUNK_SIGMA, 2.0)) + 1e-4
			tw.append(w)
			tsum += w
		var lw: Array[float] = []
		var lsum := 0.0
		for i in lumps.size():
			var r: float = float(lumps[i].radius)
			var w := exp(-pow(p.distance_to(_v(lumps[i].pos)) / r, 2.0))
			lw.append(w)
			lsum += w
		var lump_share := minf(lsum, 0.85)
		var rest := 1.0 - lump_share
		weights[0][vi] = rest * base_w
		for k in 3:
			weights[1 + k][vi] = rest * (1.0 - base_w) * tw[k] / tsum
		for i in lumps.size():
			weights[4 + i][vi] = lump_share * lw[i] / maxf(lsum, 1e-6)
	for k in names.size():
		poly.add_bone(_skeleton.get_path_to(_bones[names[k]]), weights[k])


func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _apply_scale() -> void:
	if _rig == null:
		return
	_rig.scale = Vector2(display_scale, display_scale)
	_rig.position = -_ground * display_scale


func _apply_eyes() -> void:
	var states := eye_states_at(_t)
	for g in 2:
		var frames: Array = _eye_groups[g]
		for f in 3:
			if frames[f] != null:
				(frames[f] as Polygon2D).visible = f == states[g]


## 第 arm 条手臂在时刻 t 往前够的程度：0 = 没在够，1 = 伸到最远。
## 只有 reach_arms 里的手臂会够；每条按自己的随机间隔出手。
func get_reach(arm: int, t: float) -> float:
	return _reach_amount(_reach_elapsed(arm, t), _reach_windup_duration())


func _reach_windup_duration() -> float:
	return minf(reach_windup_seconds, reach_seconds * 0.4)


## -1 表示这条手臂还没开始下一次动作。
func _reach_elapsed(arm: int, t: float) -> float:
	if not reach_arms.has(arm) or reach_seconds <= 0.0:
		return -1.0
	t = maxf(t, 0.0)
	_ensure_reach_marks(arm, t)
	var marks: PackedFloat32Array = _reach_marks[arm]
	var k := marks.bsearch(t, false) - 1
	if k < 0:
		return -1.0
	var elapsed := t - marks[k]
	return elapsed if elapsed < reach_seconds else -1.0


func _reach_amount(elapsed: float, windup_seconds: float) -> float:
	if elapsed < windup_seconds:
		return 0.0
	var u := (elapsed - windup_seconds) / (reach_seconds - windup_seconds)
	if u >= 1.0:
		return 0.0
	# 伸出快（前 30%）→ 停一下 → 收回慢（后 50%）。
	if u < 0.3:
		return smoothstep(0.0, 0.3, u)
	if u < 0.5:
		return 1.0
	return 1.0 - smoothstep(0.5, 1.0, u)


func _ensure_reach_marks(arm: int, t: float) -> void:
	if not _reach_rngs.has(arm):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(reach_seed * 1000 + arm)
		_reach_rngs[arm] = rng
		# 第一次出手也错开：在一个间隔里随机。
		_reach_marks[arm] = PackedFloat32Array([rng.randf_range(0.5, reach_interval.y)])
	var rng: RandomNumberGenerator = _reach_rngs[arm]
	var marks: PackedFloat32Array = _reach_marks[arm]
	var lo := maxf(reach_interval.x, reach_seconds + 0.2)
	while marks[marks.size() - 1] <= t:
		marks.append(marks[marks.size() - 1] + rng.randf_range(lo, maxf(reach_interval.y, lo)))
	_reach_marks[arm] = marks


func _reset_reach_marks() -> void:
	_reach_marks.clear()
	_reach_rngs.clear()


## 时刻 t 两组眼睛的帧：0 = 睁，1 = 半睁，2 = 闭；[眼睛1, 眼睛2]。
## 闭眼先过 eye_close_half_seconds 秒的半睁（慢），睁眼过 eye_open_half_seconds 秒（快）。
func eye_states_at(t: float) -> Array[int]:
	if _window_progress < 1.0:
		var p: float = _window_progress
		return [2 if p < .895 else (1 if p < .922 else 0),
				2 if p < .95 else (1 if p < .976 else 0)]
	if _window_gaze > 0.0:
		return [0, 0]
	if plaque_notice > 0.35 and crush < 0.1:
		return [0, 0]
	var hurt := get_hurt_amount()
	if hurt > 0.0 and _hurt_t < hurt_seconds:
		# 挨打：两组眼睛一起紧闭，缓过来时先半睁。
		var st := 2 if hurt > 0.6 else 1
		return [st, st]
	if not blink_enabled:
		var s := 2 if eyes_closed else 0
		return [s, s]
	# 河水打中后右侧眼群一直半睁，另外一组照常眨动。
	return [_eye_state(0, t), 1 if _river_wounded else _eye_state(1, t)]


func _eye_state(g: int, t: float) -> int:
	t = maxf(t, 0.0)
	_ensure_eye_marks(g, t)
	var marks := _eye_marks[g]
	var k := marks.bsearch(t, false) - 1
	var since := t - marks[k]
	if k % 2 == 1:
		return 1 if since < eye_close_half_seconds else 2
	if k > 0 and since < eye_open_half_seconds:
		return 1
	return 0


## 把第 g 组的切换时刻生成到 t 之后。
func _ensure_eye_marks(g: int, t: float) -> void:
	if _eye_rngs.size() < 2:
		_reset_eye_marks()
	var marks := _eye_marks[g]
	var rng := _eye_rngs[g]
	if marks.is_empty():
		marks.append(0.0)
		# 第一段：眼睛2 先睁一小会儿就开始自己的节奏，两组一开始就错开。
		var first := rng.randf_range(eye_open_range.x, eye_open_range.y)
		if g == 1:
			first *= rng.randf_range(0.3, 0.7)
		marks.append(first)
	while marks[marks.size() - 1] <= t:
		var closed_next := marks.size() % 2 == 0 # 下一段是第 size-1 段
		var r := eye_closed_range if closed_next else eye_open_range
		var lo := maxf(r.x, (eye_close_half_seconds if closed_next else eye_open_half_seconds) + 0.05)
		marks.append(marks[marks.size() - 1] + rng.randf_range(lo, maxf(r.y, lo)))
	_eye_marks[g] = marks


func _reset_eye_marks() -> void:
	_eye_marks = [PackedFloat32Array(), PackedFloat32Array()]
	_eye_rngs.clear()
	for g in 2:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(eye_seed * 1000 + g)
		_eye_rngs.append(rng)


## 时刻 t 两组眼睛是否完全闭着：[眼睛1, 眼睛2]。
func eyes_closed_at(t: float) -> Array[bool]:
	var st := eye_states_at(t)
	return [st[0] == 2, st[1] == 2]


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("JiadingBoss: 读不到 %s" % path)
		return {}
	var data = JSON.parse_string(f.get_as_text())
	return data if data is Dictionary else {}


func _v(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))
