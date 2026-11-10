extends CourtyardLevel
## 游廊追逐关（骨架）：机制与编排从 tests/chase_whitebox 移植，
## 视觉层换成正式关卡约定（FollowCamera2D + FrameBars + 真栏杆前景）。
##
## 玩法序列：
##   1. 教学段：向右走，用神之力依次过陷阱 A（周期落闸）与 B（幻象贴片）。
##      A 前讲解神之力并常驻按键提示；B 不讲，让玩家自己发现，
##      在 B 上失败只回 B 前，失败两次才提示一句；
##   2. 右端花窗触发家丁鬼魂，只能往左回跑（左端是锁死的门）；
##   3. 反杀：把家丁引进两个陷阱各命中一次即死，左门打开；
##   4. 吓晕：黑屏后在右端窗前醒来，左右张望几步，丽娘怀疑刚才是不是一场梦；
##   5. 往右走出游廊进 courtyard_04（出口靠 FLAG_GHOST_DEFEATED 放行）。
##   教学段踩陷阱 → 黑幕重置回最左端，三方全复位；
##   追逐中被抓或踩陷阱 → 黑幕后从窗前重开，不重走教学段；
##   家丁死后两个陷阱淡出消失，不再伤害玩家。
##
## 关卡位置：courtyard_03 解开灯谜后的出口 → 本关（第二次路过的游廊内部）
## → courtyard_04。两关的接缝处都画着游廊栏杆。
##
## 骨架范围（美术/叙事终调归用户）：
##   · 墙面是代码生成的灰盒板（等游廊墙绘替换）；栏杆前景用现成 hallway2；
##   · 闸门/幻象盖/鬼魂/窗/门都是组件灰盒多边形；
##   · 出口在右墙前，用 LevelExit 接 courtyard_04，家丁死前被 Flag 挡住；
##   · 无音频。
##
## 组件引用刻意不标全局类名（新 class_name 对 headless 不可见，见 AGENTS.md）。

signal run_reset ## 一次黑幕全复位完成（测试钩子）
signal chase_won ## 鬼魂死亡，追逐成功结束
signal woke_up ## 吓晕后在窗前醒来、恢复操作

enum Phase { TUTORIAL, CHASE, GHOST_DEAD }
enum Restart { SPAWN, TRAP_B, CHASE_WINDOW }

const LOCK_SOURCE := &"hallway_chase_reset"
## 家丁已被击毙（持久 Flag）：读档 / 重进关卡时不重演追逐，出口也靠它放行。
const FLAG_GHOST_DEFEATED := &"hallway_chase.ghost_defeated"
## 出口离右墙的距离（px）。在窗户触发区右边，醒来后往右走一小段就到。
const EXIT_INSET: float = 90.0
const FADE_OUT_SECONDS: float = 0.45
const FADE_HOLD_SECONDS: float = 0.25
## 家丁死后吓晕：消散停顿 → 慢黑 → 黑屏停留 → 慢慢醒来。
const FAINT_DELAY_SECONDS: float = 0.8
const FAINT_FADE_OUT_SECONDS: float = 1.2
const FAINT_HOLD_SECONDS: float = 1.0
const FAINT_FADE_IN_SECONDS: float = 1.2
## 占位文案，终稿归用户。
const WAKE_LINE := "刚刚……是不是做了一场梦？"
const WAKE_SPEAKER := "丽娘"

# --- 神之力教学（文案均为占位，终稿归用户）---
## 离陷阱 A 还有几旅行秒时开讲。
const TRAP_A_INTRO_LEAD_SECONDS: float = 1.5
## 玩家越过 A 右缘多少像素才算“过了 A”。
const PLAYER_CLEAR_MARGIN: float = 30.0
## 教学段在 B 上失败后，落在 B 前几旅行秒。
const TRAP_B_CHECKPOINT_LEAD_SECONDS: float = 1.5
## 在 B 上失败几次后给一句提示。
const TRAP_B_HINT_AFTER_DEATHS: int = 2
const TRAP_A_INTRO := "前面的石闸起起落落，硬闯会被砸中。\n按住 Shift，就能借神之力让周围的时间停住——机关会原地定住。\n等闸门升起时按住，再从下面穿过去。\n松开就会恢复；神之力用完之后，要等它重新蓄满。"
const TRAP_A_KEY_HINT := "按住 Shift：神之力（闸门升起时按住，再穿过去）"
const TRAP_B_HINT := "这块地面……好像哪里不对劲。用神之力看看？"
## 醒来张望的每一步：[朝向 -1/1, 走速比例（0 = 原地转身）, 持续秒]。
const WAKE_LOOK_STEPS := [
	[1, 0.0, 0.7],   # 醒来愣一下
	[-1, 0.0, 0.5],  # 转向左
	[-1, 0.3, 0.6],  # 往左挪几步
	[1, 0.0, 0.6],   # 转回右，看窗
	[1, 0.3, 0.5],   # 往右挪几步
	[-1, 0.0, 0.6],  # 再回头看一眼
]
const FADE_IN_SECONDS: float = 0.45
## 出生点离左端锁门的距离（px，不随速度缩放）。
const SPAWN_MARGIN: float = 150.0
## 鬼魂蛰伏位在窗户右侧的偏移（px）。
const GHOST_HOME_OFFSET: float = 60.0
## 追逐重开点在窗户左侧的距离（px）。必须落在窗户触发区（半宽 60）之外。
const CHASE_RETRY_OFFSET: float = 120.0
## 家丁死后陷阱淡出消失的时长（秒）。
const TRAP_DISMISS_SECONDS: float = 0.5
## 地面线（世界 y）。与 courtyard 关卡的地脚一致，背景 648 高、相机 fixed_y 324。
const FLOOR_Y: float = 588.0

# --- 表现参数（手感终调归用户）---
const CAM_CHASE_ZOOM: float = 0.88
const PRESSURE_RANGE_SECONDS: float = 1.5
const VIGNETTE_MAX_ALPHA: float = 0.55
const DOOR_COLOR_LOCKED := Color(0.3, 0.18, 0.14, 1.0)
const DOOR_COLOR_OPEN := Color(0.36, 0.52, 0.3, 1.0)
const WINDOW_COLOR := Color(0.45, 0.55, 0.75, 0.9)
const WINDOW_COLOR_DARK := Color(0.12, 0.1, 0.17, 1.0)

@export_group("Layout（旅行秒 × player.move_speed）")
@export_range(0.5, 10.0, 0.1) var spawn_to_trap_a_seconds: float = 3.0
## 必须 > 陷阱 A 的安全窗、< DreamGap 持续 3s。
@export_range(0.2, 5.0, 0.1) var trap_a_width_seconds: float = 1.0
## 下限约束：A 宽 + 本间距 > DreamGap 持续 3s（一次激活盖不住两个陷阱）。
## 与白盒保持同值（2025-11 拉长：追逐全程目标 20–40s）。
@export_range(1.0, 15.0, 0.1) var trap_a_to_b_seconds: float = 6.0
@export_range(0.1, 3.0, 0.05) var trap_b_width_seconds: float = 0.4
@export_range(0.5, 10.0, 0.1) var trap_b_to_window_seconds: float = 5.0

var _phase: Phase = Phase.TUTORIAL
var _is_resetting: bool = false
var _counted_hits: Dictionary = {}
var _chase_time: float = 0.0
var _caught_count: int = 0
var _finish_shown: bool = false
var _pulse_t: float = 0.0
var _vignette: TextureRect = null
var _window_tween: Tween = null
var _deny_tween: Tween = null
var _trap_tween: Tween = null
var _tutorial_hint: Label = null
## 教学进度：讲解只放一次（整关有效）；是否已过 A 决定教学段失败的落点。
var _trap_a_intro_shown: bool = false
var _passed_trap_a: bool = false
var _trap_b_deaths: int = 0
var _trap_b_hint_shown: bool = false

# 布局结果（世界 x）。
var _a_left: float = 0.0
var _a_right: float = 0.0
var _b_left: float = 0.0
var _b_right: float = 0.0
var _window_x: float = 0.0
var _length: float = 0.0

@onready var _wall: Node2D = $Background/Wall
@onready var _trap_a = $TrapA
@onready var _trap_b = $TrapB
@onready var _ghost = $Ghost
@onready var _fade = $ScreenFade
@onready var _window: Area2D = $WindowTrigger
@onready var _spawn: Marker2D = $SpawnPoint
@onready var _camera: Camera2D = $FollowCamera2D
@onready var _shake = $FollowCamera2D/ScreenShake
@onready var _ground_shape: CollisionShape2D = $Geometry/Ground/CollisionShape2D
@onready var _floor_visual: Polygon2D = $Geometry/FloorVisual
@onready var _left_door_shape: CollisionShape2D = $Geometry/LeftDoor/CollisionShape2D
@onready var _left_door_visual: Polygon2D = $Geometry/LeftDoor/Visual
@onready var _left_door: StaticBody2D = $Geometry/LeftDoor
@onready var _right_wall: StaticBody2D = $Geometry/RightWall
@onready var _exit: Area2D = $ToCourtyard04
@onready var _window_visual: Polygon2D = $WindowTrigger/Visual
@onready var _energy_bar: ProgressBar = $UI/EnergyPanel/Rows/EnergyBar
@onready var _energy_panel: PanelContainer = $UI/EnergyPanel
@onready var _event: Label = $UI/MsgPanel/Rows/EventLabel
@onready var _ui_layer: CanvasLayer = $UI


func _ready() -> void:
	# 布局必须先算好：LevelBase._ready() 按 SpawnPoint 放人。
	_apply_layout()
	super._ready()
	_ghost.set_player(_player)
	_wire()
	_build_vignette()
	_build_tutorial_hint()
	# 相机边界由布局给出（没有整幅背景图可推），再按新边界重算 limit。
	_camera.world_bounds = Rect2(0.0, 0.0, _length, 648.0)
	_camera.refresh_bounds()
	if StoryFlagManager.has_flag(FLAG_GHOST_DEFEATED):
		_restore_defeated_state()


## 读档 / 重进关卡时家丁已死：直接摆成醒来之后的样子，不重演教学和追逐。
func _restore_defeated_state() -> void:
	_phase = Phase.GHOST_DEAD
	_finish_shown = true
	for trap in [_trap_a, _trap_b]:
		trap.process_mode = Node.PROCESS_MODE_DISABLED
		trap.visible = false
	_set_door_open(true)
	_window_visual.color = WINDOW_COLOR_DARK


func _process(delta: float) -> void:
	if _phase == Phase.CHASE:
		_chase_time += delta
	_update_camera(delta)
	_update_pressure(delta)
	_update_tutorial()
	_update_finish()
	_energy_bar.value = WorldTimeManager.get_energy_ratio()
	match WorldTimeManager.current_state:
		WorldTimeManager.SlowTimeState.ACTIVE:
			_energy_bar.modulate = Color(0.6, 0.9, 1.0)
		WorldTimeManager.SlowTimeState.COOLDOWN:
			_energy_bar.modulate = Color(0.55, 0.55, 0.6)
		_:
			_energy_bar.modulate = Color(0.95, 0.85, 0.5)


# --- 布局 ---------------------------------------------------------------------

func _apply_layout() -> void:
	var body := get_node(player_path) as Player
	var v: float = body.move_speed
	var spawn_x := SPAWN_MARGIN
	_a_left = spawn_x + spawn_to_trap_a_seconds * v
	_a_right = _a_left + trap_a_width_seconds * v
	_b_left = _a_right + trap_a_to_b_seconds * v
	_b_right = _b_left + trap_b_width_seconds * v
	_window_x = _b_right + trap_b_to_window_seconds * v
	_length = _window_x + 260.0

	_spawn.position = Vector2(spawn_x, FLOOR_Y - 28.0)
	_trap_a.position = Vector2((_a_left + _a_right) * 0.5, FLOOR_Y)
	_trap_a.set_zone_width(_a_right - _a_left)
	_trap_b.position = Vector2((_b_left + _b_right) * 0.5, FLOOR_Y)
	_trap_b.set_zone_width(_b_right - _b_left)
	_window.position = Vector2(_window_x, FLOOR_Y)
	_ghost.set_home_position(Vector2(_window_x + GHOST_HOME_OFFSET, FLOOR_Y))
	_left_door.position = Vector2(40.0, FLOOR_Y)
	_right_wall.position = Vector2(_length, FLOOR_Y)
	_exit.position = Vector2(_length - EXIT_INSET, FLOOR_Y)

	var rect := _ground_shape.shape as RectangleShape2D
	rect.size = Vector2(_length + 1200.0, 200.0)
	_ground_shape.position = Vector2(_length * 0.5, FLOOR_Y + 100.0)
	# 地板带画到 zoom 拉远后的可视下缘之外（648 / 0.88 ≈ 736）。
	_floor_visual.polygon = PackedVector2Array([
		Vector2(0.0, FLOOR_Y), Vector2(_length, FLOOR_Y),
		Vector2(_length, 740.0), Vector2(0.0, 740.0),
	])
	_build_wall(v)
	_extend_railing()


## 栏杆前景只有一段贴图（hallway2 ≈ 2261 世界宽），关卡比它长就按段平铺。
## 平铺份数随贴图宽自动算——将来换更长的游廊绘不用改代码。接缝处的
## 画面连续性是美术问题，灰盒阶段先接受重复（每段一盏灯笼反而成节奏）。
func _extend_railing() -> void:
	var railing := $Background/FrontParallax/Railing as Sprite2D
	if railing == null or railing.texture == null:
		return
	var seg_w: float = railing.texture.get_size().x * railing.scale.x
	if seg_w <= 0.0:
		return
	var x: float = railing.position.x + seg_w
	while x < _length:
		var copy := Sprite2D.new()
		copy.texture = railing.texture
		copy.centered = false
		copy.scale = railing.scale
		copy.position = Vector2(x, railing.position.y)
		railing.get_parent().add_child(copy)
		x += seg_w


## 灰盒墙面（等游廊墙绘替换）：交替板给移动反馈，立柱每 1 旅行秒一根
## 与前景栏杆柱呼应，一条腰线作横向基准。上缘画到 zoom 拉远后的可视
## 上缘之外（y = -50 左右），避免追逐时露底。
func _build_wall(v: float) -> void:
	const WALL_TOP := -96.0
	for child in _wall.get_children():
		child.queue_free()
	var panel_w: float = v * 0.5
	var x := 0.0
	var i := 0
	while x < _length:
		var panel := Polygon2D.new()
		panel.color = Color(0.10, 0.085, 0.08) if i % 2 == 0 else Color(0.135, 0.115, 0.105)
		var w: float = minf(panel_w, _length - x)
		panel.polygon = PackedVector2Array([
			Vector2(x, WALL_TOP), Vector2(x + w, WALL_TOP),
			Vector2(x + w, FLOOR_Y), Vector2(x, FLOOR_Y),
		])
		_wall.add_child(panel)
		x += panel_w
		i += 1
	var dado := Polygon2D.new()
	dado.color = Color(0.175, 0.15, 0.135)
	dado.polygon = PackedVector2Array([
		Vector2(0.0, FLOOR_Y - 236.0), Vector2(_length, FLOOR_Y - 236.0),
		Vector2(_length, FLOOR_Y - 220.0), Vector2(0.0, FLOOR_Y - 220.0),
	])
	_wall.add_child(dado)
	var px: float = _spawn.position.x + v
	while px < _length - 120.0:
		var column := Polygon2D.new()
		column.color = Color(0.205, 0.17, 0.15)
		column.polygon = PackedVector2Array([
			Vector2(px - 22.0, WALL_TOP), Vector2(px + 22.0, WALL_TOP),
			Vector2(px + 22.0, FLOOR_Y), Vector2(px - 22.0, FLOOR_Y),
		])
		_wall.add_child(column)
		px += v


# --- 表现层 -------------------------------------------------------------------

## 追逐时相机只略拉远，始终以玩家为中心：不偏向鬼魂，
## 否则鬼魂落后太多时前方的陷阱会被挤出画面。
func _update_camera(delta: float) -> void:
	var target_zoom := 1.0
	if _phase == Phase.CHASE and not _ghost.is_dormant() and not _ghost.is_dead():
		target_zoom = CAM_CHASE_ZOOM
	var z := lerpf(_camera.zoom.x, target_zoom, minf(delta * 3.0, 1.0))
	_camera.zoom = Vector2(z, z)


## 近身压迫：暗角渐强 + 心跳脉动，能量面板同步搏动（支点在右缘）。
func _update_pressure(delta: float) -> void:
	var intensity := 0.0
	if _phase == Phase.CHASE and (_ghost.is_chasing() or _ghost.is_stunned()):
		var gap_sec: float = absf(_ghost.global_position.x - _player.global_position.x) \
			/ maxf(_player.move_speed, 1.0)
		if gap_sec < PRESSURE_RANGE_SECONDS:
			intensity = 1.0 - gap_sec / PRESSURE_RANGE_SECONDS
	if intensity > 0.0:
		_pulse_t += delta * (1.5 + 3.5 * intensity) * TAU
		var pulse := 0.5 + 0.5 * sin(_pulse_t)
		_vignette.modulate.a = intensity * (VIGNETTE_MAX_ALPHA - 0.17 + 0.17 * pulse)
		_energy_panel.pivot_offset = Vector2(_energy_panel.size.x, _energy_panel.size.y * 0.5)
		_energy_panel.scale = Vector2.ONE * (1.0 + 0.04 * intensity * pulse)
	else:
		_vignette.modulate.a = move_toward(_vignette.modulate.a, 0.0, delta * 2.0)
		_energy_panel.scale = Vector2.ONE


## 反杀成功后走到打开的左门即报完成（一次性）。出口去向由叙事定，暂不切场景。
## 神之力教学。陷阱 A：走近时用对话框讲效果和用法，之后常驻按键提示，
## 直到穿过 A。陷阱 B 不讲，留给玩家自己发现；在 B 上失败只回 B 前，
## 失败够次数才轻轻提示一句。
func _update_tutorial() -> void:
	if _phase != Phase.TUTORIAL or _is_resetting:
		_tutorial_hint.visible = false
		return
	var x: float = _player.global_position.x
	if not _passed_trap_a and x > _a_right + PLAYER_CLEAR_MARGIN:
		_passed_trap_a = true
	var intro_from: float = _a_left - TRAP_A_INTRO_LEAD_SECONDS * _player.move_speed
	if not _trap_a_intro_shown and x >= intro_from and x < _a_left:
		_trap_a_intro_shown = true
		_show_text(TRAP_A_INTRO)
	_tutorial_hint.visible = _trap_a_intro_shown and not _passed_trap_a \
		and not (_dialogue != null and _dialogue.is_showing())


func _build_tutorial_hint() -> void:
	_tutorial_hint = Label.new()
	_tutorial_hint.text = TRAP_A_KEY_HINT
	_tutorial_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tutorial_hint.modulate = Color(1.0, 0.94, 0.7, 0.9)
	_tutorial_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_hint.visible = false
	_ui_layer.add_child(_tutorial_hint)
	_tutorial_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_tutorial_hint.offset_left = -360.0
	_tutorial_hint.offset_right = 360.0
	_tutorial_hint.offset_top = 112.0
	_tutorial_hint.offset_bottom = 146.0


func _update_finish() -> void:
	if _phase != Phase.GHOST_DEAD or _finish_shown:
		return
	if _player.global_position.x < _spawn.position.x + 60.0:
		_finish_shown = true
		_show("走廊安静了下来。（段落完成——追逐用时 %.1fs，被抓 %d 次）" % [_chase_time, _caught_count])


## 代码生成的径向暗角（黑边、中心透明），初始全透明。
func _build_vignette() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.52, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 1.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 1.0)
	tex.width = 256
	tex.height = 256
	_vignette = TextureRect.new()
	_vignette.texture = tex
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	_ui_layer.add_child(_vignette)
	_ui_layer.move_child(_vignette, 0)
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)


func _set_door_open(open: bool) -> void:
	_left_door_shape.set_deferred("disabled", open)
	_left_door_visual.color = DOOR_COLOR_OPEN if open else DOOR_COLOR_LOCKED


# --- 编排接线 -------------------------------------------------------------------

func _wire() -> void:
	_trap_a.player_hit.connect(_on_trap_player_hit.bind(_trap_a))
	_trap_b.player_hit.connect(_on_trap_player_hit.bind(_trap_b))
	_trap_a.ghost_hit.connect(_on_trap_ghost_hit.bind(_trap_a))
	_trap_b.ghost_hit.connect(_on_trap_ghost_hit.bind(_trap_b))
	_trap_a.gate_slammed.connect(_on_gate_slammed)
	_trap_a.ghost_passed_safely.connect(_on_ghost_passed_safely)
	_ghost.caught_player.connect(_on_player_caught)
	_ghost.hit_taken.connect(_on_ghost_wounded)
	_ghost.died.connect(_on_ghost_died)
	_window.body_entered.connect(_on_window_entered)
	var ability := _player.get_node_or_null("DreamGapAbility")
	if ability != null:
		ability.ability_denied.connect(_on_ability_denied)


## 能量未满时按 Shift：能量条闪红——"没反应"必须可读，否则像 bug。
func _on_ability_denied() -> void:
	if _deny_tween != null:
		_deny_tween.kill()
	_energy_panel.modulate = Color(1.0, 0.45, 0.45)
	_deny_tween = create_tween()
	_deny_tween.tween_property(_energy_panel, "modulate", Color.WHITE, 0.3)


## 落闸只有在玩家附近才震（1.5 旅行秒内）。
func _on_gate_slammed() -> void:
	if absf(_player.global_position.x - _trap_a.global_position.x) \
			< _player.move_speed * 1.5:
		_shake.shake(5.0, 0.2)


func _on_ghost_passed_safely(_ghost_node) -> void:
	_show("闸门被你钉住了——它跟着过来了！")


func _on_window_entered(body: Node2D) -> void:
	if not (body is Player) or _phase != Phase.TUTORIAL or _is_resetting:
		return
	_start_chase()


func _start_chase() -> void:
	_phase = Phase.CHASE
	_chase_time = 0.0
	_ghost.activate()
	if _window_tween != null:
		_window_tween.kill()
	_window_tween = create_tween()
	_window_tween.tween_property(_window_visual, "color", WINDOW_COLOR_DARK, 0.4)
	_shake.shake(7.0, 0.35)
	_show("家丁的鬼魂从窗户里冒了出来——快往回跑！")


## 家丁死后陷阱不再伤人：赢下的追逐不能因为回头踩闸被整关复位。
func _on_trap_player_hit(_hit_player: Player, trap) -> void:
	if _phase == Phase.GHOST_DEAD or _is_resetting:
		return
	if _phase == Phase.TUTORIAL and trap == _trap_b:
		_trap_b_deaths += 1
	_restart_after_failure()


func _on_player_caught(_caught_player: Player) -> void:
	if _is_resetting:
		return # 鬼魂每帧扫 overlap，黑幕期间会连发
	_caught_count += 1
	_shake.shake(10.0, 0.25)
	_show("被家丁抓住了。")
	_restart_after_failure()


func _on_trap_ghost_hit(ghost, trap) -> void:
	if _counted_hits.has(trap) or _is_resetting:
		return
	_counted_hits[trap] = true
	ghost.take_trap_hit()


func _on_ghost_wounded(remaining_hp: int) -> void:
	_shake.shake(9.0, 0.3)
	_show("家丁被陷阱击中，还剩 %d 条命——引去另一个陷阱！" % remaining_hp)


func _on_ghost_died() -> void:
	StoryFlagManager.set_flag(FLAG_GHOST_DEFEATED)
	_phase = Phase.GHOST_DEAD
	_shake.shake(14.0, 0.5)
	_set_door_open(true)
	_dismiss_traps()
	chase_won.emit()
	_show("家丁被陷阱击毙。")
	_begin_faint()


# --- 晕倒醒来 -------------------------------------------------------------------

func _begin_faint() -> void:
	if _is_resetting:
		return
	_is_resetting = true
	_faint_and_wake()


## 吓晕：先留一拍看家丁消散，慢慢黑下去，醒来回到窗前。
## 存档放在醒来之后，读档才会落在窗前而不是晕倒的地方。
func _faint_and_wake() -> void:
	_player.lock_input(LOCK_SOURCE)
	_player.velocity = Vector2.ZERO
	await get_tree().create_timer(FAINT_DELAY_SECONDS, true, false, true).timeout
	if _fade != null:
		await _fade.fade_out(FAINT_FADE_OUT_SECONDS)
	WorldTimeManager.reset_state()
	_player.global_position = Vector2(
		_window_x - CHASE_RETRY_OFFSET, get_default_spawn_position().y)
	_player.velocity = Vector2.ZERO
	_player.set_spawn_point(_player.global_position)
	await get_tree().create_timer(FAINT_HOLD_SECONDS, true, false, true).timeout
	if _fade != null:
		await _fade.fade_in(FAINT_FADE_IN_SECONDS)
	autosave()
	await _look_around()
	# 先开对话框（它自己持锁）再还关卡的锁，中间不留可操作的空隙。
	if _dialogue != null:
		_dialogue.show_text(WAKE_LINE, null, WAKE_SPEAKER)
	_player.unlock_input(LOCK_SOURCE)
	_is_resetting = false
	woke_up.emit()


## 醒来张望：按 WAKE_LOOK_STEPS 左右转身、走几步。输入仍锁着，走路靠
## Player.set_scripted_direction()。
func _look_around() -> void:
	for step in WAKE_LOOK_STEPS:
		var facing: int = step[0]
		var speed: float = step[1]
		if is_zero_approx(speed):
			_player.face(facing)
		_player.set_scripted_direction(facing * speed)
		await get_tree().create_timer(step[2], true, false, true).timeout
	_player.set_scripted_direction(0.0)


# --- 黑幕全复位 -----------------------------------------------------------------

## 失败后从哪里重来：追逐中 → 窗前；教学段已过陷阱 A → 陷阱 B 前；
## 其余 → 出生点。
func _restart_after_failure() -> void:
	if _phase == Phase.CHASE:
		_begin_reset(Restart.CHASE_WINDOW)
	elif _phase == Phase.TUTORIAL and _passed_trap_a:
		_begin_reset(Restart.TRAP_B)
	else:
		_begin_reset(Restart.SPAWN)


## 真正的全复位：回出生点，教学进度（是否已过 A）也清掉。
func _begin_full_reset() -> void:
	_begin_reset(Restart.SPAWN)


func _begin_reset(restart: Restart) -> void:
	if _is_resetting:
		return
	_is_resetting = true
	_do_full_reset(restart)


func _do_full_reset(restart: Restart) -> void:
	var retry_chase := restart == Restart.CHASE_WINDOW
	_player.lock_input(LOCK_SOURCE)
	_player.velocity = Vector2.ZERO
	if _fade != null:
		await _fade.fade_out(FADE_OUT_SECONDS)
	var restart_position := get_default_spawn_position()
	match restart:
		Restart.CHASE_WINDOW:
			restart_position.x = _window_x - CHASE_RETRY_OFFSET
		Restart.TRAP_B:
			restart_position.x = _b_left - TRAP_B_CHECKPOINT_LEAD_SECONDS * _player.move_speed
		Restart.SPAWN:
			_passed_trap_a = false
	_reset_run_state(restart_position)
	if FADE_HOLD_SECONDS > 0.0:
		await get_tree().create_timer(FADE_HOLD_SECONDS, true, false, true).timeout
	if _fade != null:
		await _fade.fade_in(FADE_IN_SECONDS)
	# 淡入期间闸门照常走相位：重获控制前再归零一次，让每次重开的
	# 闸门节奏从同一相位起步（确定性 = 公平的重试）。
	_trap_a.reset_trap()
	_player.unlock_input(LOCK_SOURCE)
	_is_resetting = false
	# 鬼魂要等玩家重获控制才开始前摇，黑幕不能吃掉起跑头程。
	if retry_chase:
		_start_chase()
	elif restart == Restart.TRAP_B and _trap_b_deaths >= TRAP_B_HINT_AFTER_DEATHS \
			and not _trap_b_hint_shown:
		_trap_b_hint_shown = true
		_show_text(TRAP_B_HINT)
	run_reset.emit()


func _reset_run_state(restart_position: Vector2) -> void:
	WorldTimeManager.reset_state()
	_player.global_position = restart_position
	_player.velocity = Vector2.ZERO
	_player.set_spawn_point(_player.global_position)
	_ghost.reset_ghost()
	_trap_a.reset_trap()
	_trap_b.reset_trap()
	_counted_hits.clear()
	_restore_traps()
	_phase = Phase.TUTORIAL
	_chase_time = 0.0
	_finish_shown = false
	_set_door_open(false)
	if _window_tween != null:
		_window_tween.kill()
		_window_tween = null
	_window_visual.color = WINDOW_COLOR


## 家丁死后两个陷阱撤场：立刻停用（不再判定），视觉淡出后隐藏。
## 鬼魂死亡发生在陷阱自己的物理回调里，停用必须 deferred。
func _dismiss_traps() -> void:
	if _trap_tween != null:
		_trap_tween.kill()
	_trap_tween = create_tween().set_parallel(true)
	for trap in [_trap_a, _trap_b]:
		trap.set_deferred("process_mode", Node.PROCESS_MODE_DISABLED)
		_trap_tween.tween_property(trap, "modulate:a", 0.0, TRAP_DISMISS_SECONDS)
	_trap_tween.chain().tween_callback(func() -> void:
		_trap_a.visible = false
		_trap_b.visible = false)


func _restore_traps() -> void:
	if _trap_tween != null:
		_trap_tween.kill()
		_trap_tween = null
	for trap in [_trap_a, _trap_b]:
		trap.process_mode = Node.PROCESS_MODE_INHERIT
		trap.modulate.a = 1.0
		trap.visible = true


func _exit_tree() -> void:
	# 黑幕中途卸载场景时把锁还掉（LevelBase 进关也会兜底清理）。
	if _is_resetting and _player != null:
		_player.unlock_input(LOCK_SOURCE)


func _show(message: String) -> void:
	_event.text = message
	print("[LEVEL:hallway_chase] ", message)
