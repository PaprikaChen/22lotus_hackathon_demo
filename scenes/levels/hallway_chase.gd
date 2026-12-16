extends CourtyardLevel
## 游廊追逐关（骨架）：机制与编排从 tests/chase_whitebox 移植，
## 视觉层换成正式关卡约定（FollowCamera2D + FrameBars + 真栏杆前景）。
##
## 玩法序列：
##   1. 教学段：向右走，用神之力依次过陷阱 A（周期落闸）与 B（断桥渡河）。
##      A 前讲解神之力并常驻按键提示；B 不讲，让玩家自己发现：河挡住去路，
##      平时只看得见水；开神之力水上出现可踩的石头，一口气过不去，要在中间
##      的歇脚石上松手等能量回满——只有它上方的墙上有母亲刻下的记号。
##      落水只回 B 前；在岸边呆站
##      太久或落水两次才各提示一句；
##   2. 右端花窗触发家丁鬼魂，只能往左回跑（左端是锁死的门）；
##   3. 反杀：把家丁引进两个陷阱各命中一次即死；
##   4. 收尾（决策 28，2026-12-15）：家丁被匾额砸死后循环停止，匾额停在
##      落地的样子；左门仍锁死，只能往右走回匾额下，那里浮现一块发光的
##      箱子碎片（第四块）。走到即捡起：金光照出墙上母亲的影子约 1 秒、
##      淡去，梦奁【箱子碎片】到阶段 3，然后黑屏直接切到 courtyard_04 的
##      开头。醒来张望、丽娘怀疑刚才是不是一场梦，都在 courtyard_04 的
##      StoryDirector 里演（本关写下 FLAG_WAKE_PENDING 交接）。
##   本关是一场幻境：只在追逐时存在。家丁死后不会再回到这里——带着
##   FLAG_GHOST_DEFEATED 进关（旧存档）会直接转去 courtyard_04。
##   教学段踩陷阱 → 黑幕重置回最左端，三方全复位；
##   追逐中被抓或踩陷阱 → 黑幕后从窗前重开，不重走教学段；
##   家丁死后陷阱 A 停在落地的样子；河平静下来（石头留下、水不再致命），
##   都不再伤害玩家。
##
## 地形：波形起伏的游廊（入口 → 廊亭高点 → A 门洞 → 两道波形 → 水廊低谷
## 的河 → 爬山廊 → 高台花窗），由高度关键点平滑生成。`terrain_relief = 0`
## 退回全平（并恢复 hallway2 栏杆贴图）。设计过程见 HALLWAY_CHASE_DESIGN.md。
##
## 关卡位置：courtyard_03 解开灯谜后的出口 → 本关（第二次路过的游廊内部）
## → courtyard_04。两关的接缝处都画着游廊栏杆。
##
## 骨架范围（美术/叙事终调归用户）：
##   · 墙面、地面、方块栏杆都是代码生成的灰盒（等游廊墙绘替换）；
##     全平时栏杆前景用现成 hallway2；
##   · 闸门/幻象盖/鬼魂/窗/门都是组件灰盒多边形；
##   · 去向是右墙前的 LevelExit（ToCourtyard04）的 target_scene，捡起碎片前
##     它被 FLAG_DREAM_FRAGMENT_TAKEN 挡住；捡起后由关卡在黑屏里直接切过去；
##   · 无音频。
##
## 组件引用刻意不标全局类名（新 class_name 对 headless 不可见，见 AGENTS.md）。

signal run_reset ## 一次黑幕全复位完成（测试钩子）
signal chase_won ## 鬼魂死亡，追逐成功结束
signal fainted ## 收尾黑屏完成，正切往下一关
signal dream_fragment_taken ## 捡起匾额下的碎片（测试钩子）

enum Phase { TUTORIAL, CHASE, GHOST_DEAD }
enum Restart { SPAWN, TRAP_B, CHASE_WINDOW }

const LOCK_SOURCE := &"hallway_chase_reset"
## 家丁已被击毙（持久 Flag）：读档 / 重进关卡时不重演追逐，出口也靠它放行。
const FLAG_GHOST_DEFEATED := &"hallway_chase.ghost_defeated"
## 交给 courtyard_04 的一次性 Flag：到了那边先演醒来。持久 Flag，
## 否则进关时 clear_session() 会把它清掉。由 courtyard_04 的 Director 消费，
## 两处字符串必须一致。
const FLAG_WAKE_PENDING := &"courtyard_04.wake_after_hallway_chase"
## 捡起匾额下的第四块箱子碎片（持久 Flag）。右端出口也以它为门槛：
## 家丁死后不能绕过碎片直接走掉。
const FLAG_DREAM_FRAGMENT_TAKEN := &"hallway_chase.dream_fragment_taken"
## 梦奁【箱子碎片】：c01–c03 是阶段 0–2，本关这块是阶段 3。
const MEMORY_TRUNK_FRAGMENT := &"travel_trunk_fragment"
const TRUNK_STAGE_DREAM: int = 3
const DreamExitScript := preload("res://scenes/levels/hallway_chase_dream_exit.gd")
const PlaqueVisualScript := preload("res://scenes/levels/hallway_plaque_visual.gd")
const RewindAmbienceScript := preload("res://scenes/levels/hallway_rewind_ambience.gd")
const LineArtLayerScript := preload("res://scripts/components/dream_line_art_layer.gd")
const ColourKeeperScript := preload("res://scripts/components/dream_colour_keeper.gd")
## 开神之力后匾额、家丁在多少秒内渐渐慢下来（不是一下子定住），线稿世界
## 同步淡入。用户要求“一秒以内逐步放慢直到停止”（2026-12-15），终调归用户。
const DREAMGAP_RAMP_SECONDS: float = 0.6
## 出口离右墙的距离（px）。在窗户触发区右边。
const EXIT_INSET: float = 90.0
const FADE_OUT_SECONDS: float = 0.45
const FADE_HOLD_SECONDS: float = 0.25
## 捡起碎片、影子淡去后：停一拍 → 慢黑 → 切场景（醒来在 courtyard_04 演）。
const FAINT_DELAY_SECONDS: float = 0.3
const FAINT_FADE_OUT_SECONDS: float = 1.2

# --- 神之力教学（文案均为占位，终稿归用户）---
## 离陷阱 A 还有几旅行秒时开讲。
const TRAP_A_INTRO_LEAD_SECONDS: float = 1.5
## 玩家越过 A 右缘多少像素才算“过了 A”。
const PLAYER_CLEAR_MARGIN: float = 30.0
## 教学段在 B 上失败后，落在 B 前几旅行秒。
const TRAP_B_CHECKPOINT_LEAD_SECONDS: float = 1.5
## 在 B 上（落水）失败几次后给一句提示。
const TRAP_B_HINT_AFTER_DEATHS: int = 2
## 在河岸边被挡住、没开神之力，呆站几秒后提示一句。
const TRAP_B_BANK_HINT_SECONDS: float = 4.0
## 离岸边多近算“站在岸边”（px）。
const TRAP_B_BANK_ZONE: float = 110.0
const TRAP_A_INTRO := "前面的匾额起起落落，硬闯会被砸中。\n按住 Shift，就能借神之力让周围的时间停住——机关会原地定住。\n等匾额升起时按住，再从下面穿过去。\n松开就会恢复；神之力用完之后，要等它重新蓄满。"
const TRAP_A_KEY_HINT := "按住 Shift：神之力（匾额升起时按住，再穿过去）"
const TRAP_B_BANK_HINT := "河水挡住了去路……用神之力看看？"
const TRAP_B_HINT := "神之力撑不到对岸……墙上刻着记号的那块石头，好像不会沉下去。"
const FADE_IN_SECONDS: float = 0.45
## 出生点离左端锁门的距离（px，不随速度缩放）。
const SPAWN_MARGIN: float = 150.0
## 鬼魂蛰伏位在窗户右侧的偏移（px）。
const GHOST_HOME_OFFSET: float = 60.0
## 追逐重开点在窗户左侧的距离（px）。必须落在窗户触发区（半宽 60）之外。
const CHASE_RETRY_OFFSET: float = 120.0
## 地面线（世界 y）= 全关最低处（水廊低谷的河面）。与 courtyard 关卡的地脚
## 一致，背景 648 高、相机 fixed_y 324。其余地段按 TERRAIN_* 往上抬。
const FLOOR_Y: float = 588.0
# 地形高度（px，负数 = 比河面高；乘 terrain_relief）。起伏幅度归用户终调。
const TERRAIN_ENTRY: float = -70.0
const TERRAIN_PAVILION: float = -130.0
const TERRAIN_GATE: float = -70.0
const TERRAIN_WAVE_LOW: float = -20.0
const TERRAIN_WAVE_HIGH_1: float = -110.0
const TERRAIN_WAVE_HIGH_2: float = -100.0
const TERRAIN_LANDING: float = -80.0
const TERRAIN_PLATFORM: float = -160.0
## 玩家落位比地面高多少（脚底悬空一点，下一帧落地）。
const STAND_LIFT: float = 28.0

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
## 河里每段画石的宽。约束：画石 < DreamGap 3s（一段能走完），
## 画石 × 2 + 歇脚石 > 3s（一口气过不去，必须歇）。
@export_range(0.5, 3.0, 0.1) var river_stones_seconds: float = 2.2
@export_range(0.3, 3.0, 0.1) var rest_stone_seconds: float = 1.0
@export_range(0.5, 10.0, 0.1) var trap_b_to_window_seconds: float = 5.0

@export_group("Terrain")
## 地形起伏倍率：1 = 设计稿，0 = 全平（恢复 hallway2 栏杆贴图）。
@export_range(0.0, 1.5, 0.05) var terrain_relief: float = 1.0

## 每次换阶段都同步玩家的追逐模式：只有 CHASE 时能跳、播跑步 / 侧身待机；
## 被抓重开（回 TUTORIAL 再由窗前触发）与家丁死后都自动关掉。
var _phase: Phase = Phase.TUTORIAL:
	set(value):
		_phase = value
		if _player != null and _player.has_method(&"set_chase_mode"):
			_player.set_chase_mode(value == Phase.CHASE)
var _is_resetting: bool = false
var _counted_hits: Dictionary = {}
var _chase_time: float = 0.0
var _caught_count: int = 0
var _pulse_t: float = 0.0
var _vignette: TextureRect = null
var _window_tween: Tween = null
var _deny_tween: Tween = null
var _dream_exit: Node2D = null
var _ambience: Node2D = null
var _plaque: Node2D = null
var _tutorial_hint: Label = null
## 对话框开着时屏幕下方的“按空格继续 1/4”：共用对话框的翻页提示太小，
## 玩家在匾额教学处以为按键失灵（2026-12-15）。只在本关加，不改共用对话框。
var _advance_hint: Label = null
var _dialogue_lines: PackedStringArray = PackedStringArray()
var _advance_pulse: float = 0.0
## 教学进度：讲解只放一次（整关有效）；是否已过 A 决定教学段失败的落点。
var _trap_a_intro_shown: bool = false
var _passed_trap_a: bool = false
var _trap_b_deaths: int = 0
var _trap_b_hint_shown: bool = false
var _trap_b_bank_time: float = 0.0
var _trap_b_bank_hint_shown: bool = false
## 地形高度关键点（世界坐标，x 严格递增），两点之间 smoothstep 过渡。
var _terrain_x: PackedFloat32Array = PackedFloat32Array()
var _terrain_y: PackedFloat32Array = PackedFloat32Array()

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
@onready var _ground: StaticBody2D = $Geometry/Ground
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
@onready var _msg_panel: Control = $UI/MsgPanel
@onready var _ui_layer: CanvasLayer = $UI


func _ready() -> void:
	# 布局必须先算好：LevelBase._ready() 按 SpawnPoint 放人。
	_apply_layout()
	super._ready()
	_ghost.set_player(_player)
	_ghost.set_ground_height_provider(get_floor_y_at)
	_wire()
	_build_vignette()
	_build_tutorial_hint()
	_build_advance_hint()
	_msg_panel.visible = false # 没有消息时不留一块空黑条
	_build_dream_exit()
	_build_rewind_presentation()
	# 相机边界由布局给出（没有整幅背景图可推），再按新边界重算 limit。
	_camera.world_bounds = Rect2(0.0, 0.0, _length, 648.0)
	_camera.refresh_bounds()
	if StoryFlagManager.has_flag(FLAG_GHOST_DEFEATED):
		_leave_finished_hallucination()


## 家丁已死还进到这里（旧存档 / 回头走）：幻境已经结束，黑着屏直接转去
## 下一关，不重演教学和追逐，也不再演醒来。
func _leave_finished_hallucination() -> void:
	_phase = Phase.GHOST_DEAD
	_is_resetting = true
	if _fade != null:
		_fade.set_opaque(true)
	_player.lock_input(LOCK_SOURCE)
	go_to_next_level.call_deferred(_exit.target_scene)


func _process(delta: float) -> void:
	if _phase == Phase.CHASE:
		_chase_time += delta
	_update_camera(delta)
	_update_pressure(delta)
	_update_tutorial(delta)
	_update_advance_hint(delta)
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
	var stones_w: float = river_stones_seconds * v
	var rest_w: float = rest_stone_seconds * v
	_b_right = _b_left + stones_w * 2.0 + rest_w
	_window_x = _b_right + trap_b_to_window_seconds * v
	_length = _window_x + 260.0
	_build_terrain(v, spawn_x)

	_spawn.position = _stand_point(spawn_x)
	var a_mid := (_a_left + _a_right) * 0.5
	_trap_a.position = Vector2(a_mid, get_floor_y_at(a_mid))
	_trap_a.set_zone_width(_a_right - _a_left)
	_trap_b.position = Vector2((_b_left + _b_right) * 0.5, FLOOR_Y)
	_trap_b.set_layout(stones_w, rest_w, stones_w)
	_window.position = Vector2(_window_x, get_floor_y_at(_window_x))
	var home_x := _window_x + GHOST_HOME_OFFSET
	_ghost.set_home_position(Vector2(home_x, get_floor_y_at(home_x)))
	_left_door.position = Vector2(40.0, get_floor_y_at(40.0))
	_right_wall.position = Vector2(_length, get_floor_y_at(_length))
	var exit_x := _length - EXIT_INSET
	_exit.position = Vector2(exit_x, get_floor_y_at(exit_x))

	_build_ground()
	_build_wall(v)
	_extend_railing(v)


## 世界 x 处的地面高度（世界 y）。鬼魂、落位、测试都问它，不各自抄公式。
func get_floor_y_at(x: float) -> float:
	var n := _terrain_x.size()
	if n == 0:
		return FLOOR_Y
	if x <= _terrain_x[0]:
		return _terrain_y[0]
	if x >= _terrain_x[n - 1]:
		return _terrain_y[n - 1]
	var i := _terrain_x.bsearch(x)
	var x0: float = _terrain_x[i - 1]
	var x1: float = _terrain_x[i]
	var t := clampf((x - x0) / maxf(x1 - x0, 0.001), 0.0, 1.0)
	return lerpf(_terrain_y[i - 1], _terrain_y[i], t * t * (3.0 - 2.0 * t))


## 玩家在 x 处的落位点（脚底略高于地面）。
func _stand_point(x: float) -> Vector2:
	return Vector2(x, get_floor_y_at(x) - STAND_LIFT)


## 高度关键点：相邻两点之间 smoothstep，每个关键点都是平顶 / 平底，
## 所以“同高的两点”之间是平地、“不同高”之间是一道平滑的坡。最陡处约 1.5 倍
## 平均坡度，下面的点距都让最陡处 < 35°（玩家 floor_max_angle 45°）。
## 陷阱 A、河、窗前都在平地上：判定和画面才对得齐。
func _build_terrain(v: float, spawn_x: float) -> void:
	var pts := [
		[-400.0, TERRAIN_ENTRY],
		[spawn_x + 0.9 * v, TERRAIN_ENTRY],         # 入口平地
		[spawn_x + 1.5 * v, TERRAIN_PAVILION],      # 上廊亭
		[spawn_x + 1.8 * v, TERRAIN_PAVILION],      # 廊亭顶：先看见 A 起落
		[spawn_x + 2.4 * v, TERRAIN_GATE],          # 下坡进门洞
		[_a_right + 0.4 * v, TERRAIN_GATE],         # A 门洞平地
		[_a_right + 1.1 * v, TERRAIN_WAVE_LOW],     # 波形一 谷
		[_a_right + 1.8 * v, TERRAIN_WAVE_HIGH_1],  # 波形一 峰
		[_a_right + 2.5 * v, TERRAIN_WAVE_LOW],     # 波形二 谷
		[_a_right + 3.2 * v, TERRAIN_WAVE_HIGH_2],  # 波形二 峰
		[_a_right + 4.2 * v, 0.0],                  # 下到水廊
		[_b_right + 0.6 * v, 0.0],                  # 河（及两岸）平
		[_b_right + 1.5 * v, TERRAIN_LANDING],      # 爬山廊 一段
		[_b_right + 1.9 * v, TERRAIN_LANDING],      # 歇台
		[_b_right + 2.8 * v, TERRAIN_PLATFORM],     # 爬山廊 二段
		[_length + 400.0, TERRAIN_PLATFORM],        # 高台花窗
	]
	_terrain_x = PackedFloat32Array()
	_terrain_y = PackedFloat32Array()
	for p in pts:
		_terrain_x.append(float(p[0]))
		_terrain_y.append(FLOOR_Y + float(p[1]) * terrain_relief)


## 地面碰撞 + 地面色带，按地形采样；河那一段留空（河自己出石头和水）。
func _build_ground() -> void:
	for child in _ground.get_children():
		child.free()
	for child in _floor_visual.get_children():
		child.free()
	var left_top := _sample_profile(-200.0, _b_left)
	var right_top := _sample_profile(_b_right, _length + 200.0)
	for top: PackedVector2Array in [left_top, right_top]:
		var shape := CollisionPolygon2D.new()
		shape.polygon = _band(top, FLOOR_Y + 320.0)
		_ground.add_child(shape)
	# 地板带画到 zoom 拉远后的可视下缘之外（648 / 0.88 ≈ 736）。
	_floor_visual.polygon = _band(left_top, 740.0)
	var right := Polygon2D.new()
	right.color = _floor_visual.color
	right.polygon = _band(right_top, 740.0)
	_floor_visual.add_child(right)


func _sample_profile(from_x: float, to_x: float) -> PackedVector2Array:
	const STEP := 16.0
	var out := PackedVector2Array()
	var x := from_x
	while x < to_x:
		out.append(Vector2(x, get_floor_y_at(x)))
		x += STEP
	out.append(Vector2(to_x, get_floor_y_at(to_x)))
	return out


## 上缘沿 top 走、下缘平到 bottom_y 的一条带。
func _band(top: PackedVector2Array, bottom_y: float) -> PackedVector2Array:
	var poly := PackedVector2Array(top)
	poly.append(Vector2(top[top.size() - 1].x, bottom_y))
	poly.append(Vector2(top[0].x, bottom_y))
	return poly


## 栏杆前景：全平时用 hallway2 贴图（≈ 2261 世界宽，关卡比它长就按段平铺，
## 份数随贴图宽自动算）；有起伏时那张平的贴图对不上地面，改用沿地形
## 生成的方块栏杆（河那段断开——桥断了）。
func _extend_railing(v: float) -> void:
	var railing := $Background/FrontParallax/Railing as Sprite2D
	if terrain_relief > 0.0:
		if railing != null:
			railing.visible = false
		_build_graybox_railing(v)
		return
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


## 灰盒栏杆：一条沿地形的扶手 + 每半旅行秒一根望柱，画在玩家前面。
func _build_graybox_railing(v: float) -> void:
	const RAIL_COLOR := Color(0.3, 0.15, 0.11, 1.0)
	var holder := Node2D.new()
	holder.name = "GrayboxRailing"
	holder.z_index = 1
	$Geometry.add_child(holder)
	for span: Vector2 in [Vector2(0.0, _b_left), Vector2(_b_right, _length)]:
		var top := _sample_profile(span.x, span.y)
		var rail := PackedVector2Array()
		for p in top:
			rail.append(p + Vector2(0.0, -96.0))
		for i in range(top.size() - 1, -1, -1):
			rail.append(top[i] + Vector2(0.0, -84.0))
		var rail_poly := Polygon2D.new()
		rail_poly.color = RAIL_COLOR
		rail_poly.polygon = rail
		holder.add_child(rail_poly)
		var px: float = span.x + 20.0
		while px < span.y - 10.0:
			var fy := get_floor_y_at(px)
			var post := Polygon2D.new()
			post.color = RAIL_COLOR
			post.polygon = PackedVector2Array([
				Vector2(px - 7.0, fy - 104.0), Vector2(px + 7.0, fy - 104.0),
				Vector2(px + 7.0, fy), Vector2(px - 7.0, fy),
			])
			holder.add_child(post)
			px += v * 0.5


## 灰盒墙面（等游廊墙绘替换）：交替板给移动反馈，立柱每 1 旅行秒一根
## 与前景栏杆柱呼应，一条腰线沿地形作横向基准。上缘画到 zoom 拉远后的可视
## 上缘之外（y = -50 左右），避免追逐时露底；下缘画到河面以下，地面带盖住其余。
func _build_wall(v: float) -> void:
	const WALL_TOP := -96.0
	const WALL_BOTTOM := FLOOR_Y + 30.0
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
			Vector2(x + w, WALL_BOTTOM), Vector2(x, WALL_BOTTOM),
		])
		_wall.add_child(panel)
		x += panel_w
		i += 1
	var profile := _sample_profile(0.0, _length)
	var dado_pts := PackedVector2Array()
	for p in profile:
		dado_pts.append(p + Vector2(0.0, -236.0))
	for j in range(profile.size() - 1, -1, -1):
		dado_pts.append(profile[j] + Vector2(0.0, -220.0))
	var dado := Polygon2D.new()
	dado.color = Color(0.175, 0.15, 0.135)
	dado.polygon = dado_pts
	_wall.add_child(dado)
	var px: float = _spawn.position.x + v
	while px < _length - 120.0:
		var fy := get_floor_y_at(px)
		var column := Polygon2D.new()
		column.color = Color(0.205, 0.17, 0.15)
		column.polygon = PackedVector2Array([
			Vector2(px - 22.0, WALL_TOP), Vector2(px + 22.0, WALL_TOP),
			Vector2(px + 22.0, fy), Vector2(px - 22.0, fy),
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
## 直到穿过 A。陷阱 B（河）不讲，留给玩家自己发现：河本身挡路不杀人，
## 在岸边呆站够久才轻轻提示一句；落水只回 B 前，落水够次数再提示歇脚石。
func _update_tutorial(delta: float) -> void:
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
	var dialogue_open: bool = _dialogue != null and _dialogue.is_showing()
	_tutorial_hint.visible = _trap_a_intro_shown and not _passed_trap_a \
		and not dialogue_open
	_update_bank_hint(x, delta, dialogue_open)


## 在河岸边被挡住、还没想到用神之力：累计呆站够久提示一句（整关一次）。
func _update_bank_hint(x: float, delta: float, dialogue_open: bool) -> void:
	if _trap_b_bank_hint_shown or not _passed_trap_a or dialogue_open:
		return
	var at_bank := x >= _b_left - TRAP_B_BANK_ZONE and x <= _b_left
	if not at_bank or WorldTimeManager.is_slow_time_active():
		return
	_trap_b_bank_time += delta
	if _trap_b_bank_time >= TRAP_B_BANK_HINT_SECONDS:
		_trap_b_bank_hint_shown = true
		_show_text(TRAP_B_BANK_HINT)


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


func _build_advance_hint() -> void:
	_advance_hint = Label.new()
	_advance_hint.name = "AdvanceHint"
	_advance_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_advance_hint.add_theme_font_size_override(&"font_size", 22)
	_advance_hint.add_theme_color_override(&"font_color", Color(1.0, 0.9, 0.55))
	_advance_hint.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
	_advance_hint.add_theme_constant_override(&"outline_size", 6)
	_advance_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_advance_hint.visible = false
	_ui_layer.add_child(_advance_hint)
	_advance_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_advance_hint.offset_left = -300.0
	_advance_hint.offset_right = 300.0
	_advance_hint.offset_top = -200.0
	_advance_hint.offset_bottom = -168.0


## 记下这段话有几行，提示里显示“第几行 / 共几行”。
func _show_text(text: String) -> void:
	_dialogue_lines = PackedStringArray()
	for line in text.split("\n"):
		if not line.strip_edges().is_empty():
			_dialogue_lines.append(line)
	super._show_text(text)


func _update_advance_hint(delta: float) -> void:
	var open: bool = _dialogue != null and _dialogue.is_showing() and not _is_resetting
	_advance_hint.visible = open
	if not open:
		_advance_pulse = 0.0
		return
	_advance_pulse += delta
	var index := _dialogue_lines.find(_dialogue.get_current_text())
	var count := _dialogue_lines.size()
	var tail := "　%d / %d" % [index + 1, count] if count > 1 and index >= 0 else ""
	_advance_hint.text = "按 空格 继续" + tail
	_advance_hint.modulate.a = 0.65 + 0.35 * sin(_advance_pulse * 4.0)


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
	# 陷阱 B 是 RiverCrossing：同名 player_hit / ghost_hit 信号，接法不变。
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
	_show("匾额被你定住了——它跟着过来了！")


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
	# 陷阱可以带自己的硬直时长（河里更久：玩家要在歇脚石上回能量）。
	var stun: float = -1.0
	if "ghost_stun_seconds" in trap:
		stun = trap.ghost_stun_seconds
	ghost.take_trap_hit(stun)


func _on_ghost_wounded(remaining_hp: int) -> void:
	_shake.shake(9.0, 0.3)
	_show("家丁被陷阱击中，还剩 %d 条命——引去另一个陷阱！" % remaining_hp)


func _on_ghost_died() -> void:
	StoryFlagManager.set_flag(FLAG_GHOST_DEFEATED)
	_phase = Phase.GHOST_DEAD
	_shake.shake(14.0, 0.5)
	# 左门不开（决策 28）：左边没有出口，只能往右走回匾额下。
	_dismiss_traps()
	_ambience.stop_loop()
	# 发光碎片就是匾额碎块中的一块（2026-12-15 用户定），放在它落定的地方。
	var frag: Vector2 = _plaque.get_glow_piece_ground_point()
	var shadow_x := frag.x + DreamExitScript.SHADOW_OFFSET_X
	_dream_exit.place.call_deferred(Vector2(frag.x, get_floor_y_at(frag.x)), get_floor_y_at(shadow_x))
	chase_won.emit()
	# 用时与被抓次数是调节奏的标尺（目标 20–40s），留在消息里。
	_show("家丁被陷阱击毙。（追逐用时 %.1fs，被抓 %d 次）" % [_chase_time, _caught_count])


# --- 倒放循环与线稿世界（HALLWAY_CHASE_DESIGN §12，灰盒）-------------------------

func _build_rewind_presentation() -> void:
	# 渐慢：只给本关的匾额和家丁开（组件默认 0 = 旧行为，别的关不受影响）。
	_trap_a.get_node("DreamAffected").ramp_seconds = DREAMGAP_RAMP_SECONDS
	_ghost.get_node("DreamAffected").ramp_seconds = DREAMGAP_RAMP_SECONDS
	# 匾额画面取代方块闸门；家丁死后陷阱停用，画面仍要画出落地的样子。
	_trap_a.get_node("GateVisual").visible = false
	_plaque = PlaqueVisualScript.new()
	_plaque.name = "PlaqueVisual"
	_plaque.process_mode = Node.PROCESS_MODE_ALWAYS
	_trap_a.add_child(_plaque)
	# 收尾的发光碎片是匾额的一块：亮度跟着 DreamExit 的浮现走，它自带的占位块隐藏。
	_plaque.glow_source = _dream_exit.get_fragment_alpha
	_dream_exit.use_external_fragment()
	# 花瓣 / 灯笼 / 水纹：正放一遍、倒放回去，半程 = 匾额周期。
	_ambience = RewindAmbienceScript.new()
	_ambience.name = "RewindAmbience"
	_ambience.bind_trap(_trap_a)
	_ambience.rewind_tail = PlaqueVisualScript.REWIND_TAIL
	_ambience.pause_ramp_seconds = DREAMGAP_RAMP_SECONDS
	var avoid: Array[Vector2] = [Vector2(_a_left, _a_right), Vector2(_window_x - 200.0, _window_x + 200.0)]
	_ambience.setup(_length, get_floor_y_at, _b_left, _b_right, FLOOR_Y, avoid)
	_wall.add_sibling(_ambience)
	# 线稿世界：世界之上、UI 之下。
	var line_art := LineArtLayerScript.new()
	line_art.name = "LineArtLayer"
	line_art.layer = _ui_layer.layer
	line_art.ramp_seconds = DREAMGAP_RAMP_SECONDS
	add_child(line_art)
	move_child(line_art, _ui_layer.get_index())
	# 丽娘在线稿世界里保持彩色（2026-12-15 用户定）：线稿层之上盖一个彩色副本。
	var keeper := ColourKeeperScript.new()
	keeper.name = "ColourKeeper"
	keeper.layer = _ui_layer.layer
	keeper.setup(_player.get_node("PlayerVisual/Sprite") as AnimatedSprite2D, line_art.get_amount)
	add_child(keeper)
	move_child(keeper, _ui_layer.get_index())


# --- 收尾：捡碎片离场 -------------------------------------------------------------

func _build_dream_exit() -> void:
	_dream_exit = DreamExitScript.new()
	_dream_exit.name = "DreamExit"
	# 紧跟墙面：画在墙前、栏杆前景和人物之后。
	_wall.add_sibling(_dream_exit)
	_dream_exit.fragment_reached.connect(_on_dream_fragment_reached)


## 捡起第四块碎片：锁输入 → 金光照出母亲的影子约 1 秒、淡去 → 黑屏切关。
## Flag 和梦奁在演出前就写好，离关存档会带上。
func _on_dream_fragment_reached(_body: Node2D) -> void:
	if _phase != Phase.GHOST_DEAD or _is_resetting:
		return
	_is_resetting = true
	_player.lock_input(LOCK_SOURCE)
	_player.velocity = Vector2.ZERO
	StoryFlagManager.set_flag(FLAG_DREAM_FRAGMENT_TAKEN)
	if not MemoryManager.has_memory(MEMORY_TRUNK_FRAGMENT):
		MemoryManager.unlock_memory(MEMORY_TRUNK_FRAGMENT)
	MemoryManager.set_memory_stage(MEMORY_TRUNK_FRAGMENT, TRUNK_STAGE_DREAM)
	dream_fragment_taken.emit()
	_plaque.take_glow_piece()
	await _dream_exit.play_reveal()
	_faint_and_leave()


## 影子淡去后停一拍，慢慢黑下去，黑着屏直接切到下一关的开头。
## 醒来那一套交给下一关：这里只写下 FLAG_WAKE_PENDING。离关存档
## （go_to_next_level 里）在写 Flag 之后，读档会落在 courtyard_04 并照样醒来。
## 不还输入锁：场景马上就换了，留着锁才不会在最后几帧被玩家动到。
func _faint_and_leave() -> void:
	_player.lock_input(LOCK_SOURCE)
	_player.velocity = Vector2.ZERO
	await get_tree().create_timer(FAINT_DELAY_SECONDS, true, false, true).timeout
	if _fade != null:
		await _fade.fade_out(FAINT_FADE_OUT_SECONDS)
	WorldTimeManager.reset_state()
	StoryFlagManager.set_flag(FLAG_WAKE_PENDING)
	fainted.emit()
	go_to_next_level(_exit.target_scene)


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
			restart_position = _stand_point(_window_x - CHASE_RETRY_OFFSET)
		Restart.TRAP_B:
			restart_position = _stand_point(
				_b_left - TRAP_B_CHECKPOINT_LEAD_SECONDS * _player.move_speed)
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
	_set_door_open(false)
	if _window_tween != null:
		_window_tween.kill()
		_window_tween = null
	_window_visual.color = WINDOW_COLOR


## 家丁死后陷阱撤场。闸门 A（匾额）：倒放循环停止，停在落地的样子、不再判定
## （决策 26）；鬼魂死亡发生在陷阱自己的物理回调里，停用由 stop_fallen() deferred。
## 河 B 不能“消失”——那是地形，消失了地上就是个窟窿：改成平静下来
## （石头全部留下、水不再致命），玩家往回走也不会被困、不会被复位。
func _dismiss_traps() -> void:
	_trap_a.stop_fallen()
	_trap_b.settle.call_deferred()


## 复位时让闸门 A 重新循环（河 B 由 reset_trap() 复原），收起碎片。
func _restore_traps() -> void:
	_trap_a.process_mode = Node.PROCESS_MODE_INHERIT
	if _dream_exit != null:
		_dream_exit.reset()
	if _plaque != null:
		_plaque.reset_glow_piece()


func _exit_tree() -> void:
	# 黑幕中途卸载场景时把锁还掉（LevelBase 进关也会兜底清理）。
	if _is_resetting and _player != null:
		_player.unlock_input(LOCK_SOURCE)


func _show(message: String) -> void:
	_event.text = message
	_msg_panel.visible = not message.strip_edges().is_empty()
	print("[LEVEL:hallway_chase] ", message)
