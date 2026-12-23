extends Node2D
## 游廊墙影。平时读取丽娘同一帧（母亲的低髻已逐帧烘进轮廓图集），裙摆随投影处的地形贴地。
## 匾额终击时换成画师的四张关键帧（妈妈影子.psd，由 tools/build_mother_shadow_grab.py
## 补间烘成 grab_sheet）：硬切进演出时换上第 1 张，扣住后由关卡按真实时间推进
## pose_struggle()。逐帧时间轴只写在这里，关卡只给时间和掌心位置。

const SHADER := preload("res://assets/shaders/hallway_mother_shadow.gdshader")
const WALL_A := preload("res://assets/art/backgrounds/hallway_chase/shadow/wall_01.png")
const WALL_B := preload("res://assets/art/backgrounds/hallway_chase/shadow/wall_02.png")
const WALK_OFFSET := Vector2(75.0, -10.0)
const SHOT_OFFSET := Vector2(95.0, 39.0)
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
const FRAME_SIZE := Vector2(512.0, 568.0)
## 终击图集，与 tools/build_mother_shadow_grab.py 的 COLUMNS / STEPS 一致：
## 关键帧 k（PSD 图层 k + 1）在第 k * GRAB_STEPS 格，两张关键帧之间 GRAB_STEPS - 1 张补间，
## 末尾补到第 4 张回第 1 张为止，最后一格的下一格就是第 0 格。
const GRAB_SHEET := preload("res://assets/art/backgrounds/hallway_chase/shadow/grab_sheet.png")
const GRAB_COLUMNS := 8
const GRAB_STEPS := 10
const GRAB_KEY_COUNT := 4
const GRAB_FRAMES := GRAB_KEY_COUNT * GRAB_STEPS
## 家丁掌心扣在影子上的点（本地坐标）：PSD“boss手”参考层的掌心，烘图脚本会打印。
const GRIP_POINT := Vector2(-1.6, -213.1)
## 秒数与 hallway_chase._pose_shadow_grab 同一时间轴（家丁伸手起算）。扣住前停在第 1 张，
## 扣住后两只手反复挣扎：1→2→3→4→1 循环，一直挣到被吸散。
const GRIP_SECONDS := 0.54
## 每圈挣扎（1→2→3→4→1）的秒数：前两圈还没反应过来，慢；之后越挣越急，挣到散完为止
## （2026-12-21 用户要求）。列表用完后按最后一圈的速度接着挣。四圈合计 2.75 秒，
## 正好从扣住（0.54）挣到散完（hallway_chase 的 KILL_REACH_SECONDS + KILL_DISSOLVE_SECONDS = 3.29）。
const STRUGGLE_CYCLES: Array[float] = [0.95, 0.95, 0.50, 0.35]
## 一圈里四段过渡（1→2、2→3、3→4、4→1）各占的份量，长短错开，免得像节拍器。
const STRUGGLE_GAP_WEIGHTS: Array[float] = [0.16, 0.20, 0.17, 0.21]
## 段内一半缓入缓出：每张关键帧上顿一下，像一下一下使劲。
const STRUGGLE_EASE := 0.5

var _walls: Array[Sprite2D]
var _player_sprite: AnimatedSprite2D
var _stand_in: AnimatedSprite2D
var _look: ShaderMaterial
var _gone := false
var _detached := false
var _bound_frame: AtlasTexture
var _grab_frame := 0.0
var _ground_at: Callable
var _hem_y := 0.0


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
	# 演出替身的剪影由 GRAB_SHEET 接管，这里只取偏移和裙摆高度。
	if source != _stand_in:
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


## 演出替身只有 chase_idle_right 第 0 帧；PSD 关键帧的裙摆就是对着这一帧描的，裙底同一行。
## 进演出是硬切，换剪影看不出跳变。
func stage(actor: AnimatedSprite2D) -> void:
	_stand_in = actor
	_look.set_shader_parameter(&"silhouette", GRAB_SHEET)
	_show_grab_frame(0.0)
	_look.set_shader_parameter(&"scene_strength", 1.0)
	_process(0.0)


## 家丁伸手要扣的点（世界坐标）。
func waist() -> Vector2:
	return to_global(GRIP_POINT)


## t 为家丁伸手起算的秒数；grip 为家丁掌心（世界坐标），散墨从这只手吸走影子。
func pose_struggle(t: float, grip: Vector2) -> void:
	if t < GRIP_SECONDS and not _detached:
		return
	_detached = true
	_show_grab_frame(_struggle_frame(t))
	_look.set_shader_parameter(&"grip_local", to_local(grip))


func set_dissolve(amount: float) -> void:
	_look.set_shader_parameter(&"dissolve", amount)


func finish() -> void:
	_gone = true
	_stand_in = null
	hide()


func reset() -> void:
	_gone = false
	_detached = false
	_stand_in = null
	_bound_frame = null
	_grab_frame = 0.0
	for parameter in [&"dissolve", &"scene_strength", &"frame_mix"]:
		_look.set_shader_parameter(parameter, 0.0)
	_process(0.0)


## frame 为图集里的小数格号（循环，0 ≤ frame < GRAB_FRAMES）：整数部分定格，
## 小数部分在着色器里和下一格混合，最后一格接回第 0 格。
func _show_grab_frame(frame: float) -> void:
	_grab_frame = fposmod(frame, GRAB_FRAMES)
	var cell := floori(_grab_frame)
	_look.set_shader_parameter(&"frame_start", _grab_cell(cell))
	_look.set_shader_parameter(&"frame_next", _grab_cell((cell + 1) % GRAB_FRAMES))
	_look.set_shader_parameter(&"frame_mix", _grab_frame - cell)


static func _grab_cell(index: int) -> Vector2:
	return Vector2(index % GRAB_COLUMNS, index / GRAB_COLUMNS) * FRAME_SIZE


## t 秒时挣扎循环落在哪一格：扣住前为 0，之后一圈圈往后走，每圈按 STRUGGLE_CYCLES 的时长
## 分给四段过渡。圈与圈的换速落在第 1 张的停顿上，看不出变速的接缝。
static func _struggle_frame(t: float) -> float:
	if t <= GRIP_SECONDS:
		return 0.0
	var s := t - GRIP_SECONDS
	var cycle := 0
	while s >= _cycle_seconds(cycle):
		s -= _cycle_seconds(cycle)
		cycle += 1
	var total := 0.0
	for weight in STRUGGLE_GAP_WEIGHTS:
		total += weight
	var along := s / _cycle_seconds(cycle) * total
	var key := 0
	while key < STRUGGLE_GAP_WEIGHTS.size() - 1 and along >= STRUGGLE_GAP_WEIGHTS[key]:
		along -= STRUGGLE_GAP_WEIGHTS[key]
		key += 1
	var u := clampf(along / STRUGGLE_GAP_WEIGHTS[key], 0.0, 1.0)
	u = lerpf(u, smoothstep(0.0, 1.0, u), STRUGGLE_EASE)
	return (key + u) * GRAB_STEPS


static func _cycle_seconds(cycle: int) -> float:
	return STRUGGLE_CYCLES[mini(cycle, STRUGGLE_CYCLES.size() - 1)]
