extends CourtyardLevel
## 游廊追逐关（骨架）：机制与编排从 tests/chase_whitebox 移植，
## 视觉层换成正式关卡约定（FollowCamera2D + FrameBars + 真栏杆前景）。
##
## 玩法序列：
##   1. 教学段：向右走，用神之力依次过陷阱 A（周期落闸）与 B（断桥渡河）。
##      A 前讲解神之力并常驻按键提示；B 不讲，让玩家自己发现：河挡住去路，
##      平时只看得见水；开神之力水上出现可踩的石头，一口气过不去，要在中间
##      的倒梁上松手等能量回满。
##      落水只回 B 前；在岸边呆站
##      太久或落水两次才各提示一句；
##   2. 右端花窗触发家丁鬼魂，只能往左回跑（左端是锁死的门）；
##   3. 反杀：把家丁引进两个陷阱各命中一次即死；
##   4. 收尾（决策 28，2026-12-15）：家丁被匾额砸死后循环停止，匾额停在
##      落地的样子；左门仍锁死，只能往右走回匾额下，那里浮现一块发光的
##      箱子碎片（第四块）。走到即捡起：金光扫过空墙、淡去，弹出画中画
##      （箱盖缺的那一角），按 E / 点击收进梦奁，【箱子碎片】到阶段 3，
##      然后黑屏直接切到 courtyard_04 的开头。醒来张望、丽娘怀疑刚才是不是一场梦，都在 courtyard_04 的
##      StoryDirector 里演（本关写下 FLAG_WAKE_PENDING 交接）。
##   本关是一场幻境：只在追逐时存在。家丁死后不会再回到这里——带着
##   FLAG_GHOST_DEFEATED 进关（旧存档）会直接转去 courtyard_04。
##   教学段踩陷阱 → 黑幕重置回最左端，三方全复位；
##   追逐中被抓或踩陷阱 → 黑幕后从窗前重开，不重走教学段；
##   家丁死后陷阱 A 停在落地的样子；河平静下来（石头留下、水不再致命），
##   都不再伤害玩家。
##
## 地形：沿美术总图上用户画的动线（2026-12-17，见 hallway_chase_route.gd）：
## 入口 → 跳过浮游花的坑 → 佛像堆起伏 → 左岸断柱 → 河（人头桩 / 倒梁 / 莲花桩）
## → 假山爬坡 → 高台花窗。整关都能跳。
##
## 关卡位置：courtyard_03 解开灯谜后的出口 → 本关（第二次路过的游廊内部）
## → courtyard_04。两关的接缝处都画着游廊栏杆。
##
## 画面（2026-12-17）：墙、地面、栏杆、桩子换成正式美术（场景 Background/Art，
## 清单 assets/art/backgrounds/hallway_chase/hallway_chase_layout.json）。
## 仍是灰盒的：匾额（代码画）、倒放环境的色块（先隐藏）；无音频。
## 家丁（2026-12-18）：Ghost/Visual 是骨骼 boss（JiadingBoss.tscn，crawl_enabled 关、位置归
## ChaseGhost），碰撞 = 身体剪影多边形 BodyShape（body.png + hat.png 的 alpha 往里收 6px）
## + ChaseGhost 按 boss 掌心每帧摆的十个手部圆。
## 去向是右墙前的 LevelExit（ToCourtyard04）的 target_scene，捡起碎片前
## 它被 FLAG_DREAM_FRAGMENT_TAKEN 挡住；捡起后由关卡在黑屏里直接切过去。
##
## 组件引用刻意不标全局类名（新 class_name 对 headless 不可见，见 AGENTS.md）。

signal run_reset ## 一次黑幕全复位完成（测试钩子）
signal window_reached
signal plaque_approached
signal plaque_landed
signal ghost_trapped_in_river
signal chase_won ## 鬼魂死亡，追逐成功结束
signal fainted ## 收尾黑屏完成，正切往下一关
signal dream_fragment_taken ## 捡起匾额下的碎片（测试钩子）
signal ghost_hurt_scene_finished ## 家丁受伤演出结束、世界恢复（测试钩子）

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
## 捡起后的画中画：箱盖 + 缺的那一角。开着时一句，收下后一句（与 c03 香炉那块同一句）。
const LastFragmentViewScene := preload("res://scenes/ui/last_fragment_view.tscn")
const LID_INSET: Texture2D = preload(
	"res://assets/art/sprites/interactables/courtyard_03/wall_box/inset_03.png")
const FRAGMENT_TEXT := "是之前那个箱子上的最后一块碎片。"
const FRAGMENT_TAKEN_TEXT := "把它收进了梦奁。"
const FRAGMENT_TAKEN_SECONDS: float = 1.8
const DreamExitScript := preload("res://scenes/levels/hallway_chase_dream_exit.gd")
const PlaqueVisualScript := preload("res://scenes/levels/hallway_plaque_visual.gd")
const RewindAmbienceScript := preload("res://scenes/levels/hallway_rewind_ambience.gd")
const LineArtLayerScript := preload("res://scripts/components/dream_line_art_layer.gd")
const MotherShadowScript := preload("res://scenes/levels/hallway_mother_shadow.gd")
const CandleScript := preload("res://scenes/levels/hallway_candle.gd")
const LanternFlickerScript := preload("res://scenes/levels/hallway_lantern_flicker.gd")
const InkLayout := preload("res://scenes/levels/hallway_ink_layout.gd")
const ChaseAudio := preload("res://scenes/levels/hallway_chase_audio.gd")
const FlowerVisual := preload("res://scenes/levels/hallway_chase_flower.gd")
const DreamGapMeter := preload("res://scripts/ui/dream_gap_meter.gd")
const Route := preload("res://scenes/levels/hallway_chase_route.gd")
## 正式美术（2026-12-17，追逐战地图-妈妈的噩梦）。各层摆在场景的 Background/Art 下；
## 河上的桩子跟着 RiverCrossing 浮出，所以在这里挂。
const ART_DIR := "res://assets/art/sprites/interactables/hallway_chase/"
## 美术总宽（PSD 10911 × 0.6）。右墙就立在这里。
const ART_LENGTH: float = 6546.0
## 花窗（家丁冒出来的地方）在高台上的 x。
const ART_WINDOW_X: float = 6270.0
## PSD 画布上下各多画 80px 出血：世界 y = 画布 y × 0.6 − 48。
const ART_Y_OFFSET: float = -48.0
## 河上桩子贴图的左上角（世界坐标）。碰撞是 Route 里按像素量的上沿。
const HEAD_POST_SPRITES: Array[Vector2] = [
	Vector2(3264.0, 504.0), Vector2(3456.0, 501.0), Vector2(3648.0, 501.0)]
const LOTUS_POST_SPRITES: Array[Vector2] = [
	Vector2(4251.0, 459.0), Vector2(4443.0, 519.0), Vector2(4641.0, 577.0)]
## 莲花桩在美术原位上的调整（贴图和碰撞一起挪，2026-12-18 用户定）：
## 桩与桩的间距放大到 1.1 倍（以 1 号桩为基准），整组再往右挪一点，最后一根抬高一点。
## 河右岸 _b_right 仍按美术原位（Route）算，不跟着挪。
const LOTUS_SPACING_SCALE: float = 1.1
const LOTUS_SHIFT_X: float = 15.0
const LOTUS_LAST_RAISE: float = 15.0
## 地面碰撞带的下缘（世界 y），在画面下缘之外。
const GROUND_BOTTOM_Y: float = 760.0
## 家丁死后花没了，裂缝成了空坑（V 形，人会卡在里面跳不出来）：脚底比裂缝左沿低过这么多
## 就算掉进去，黑屏放回裂缝右侧（2026-12-20 用户要求）。正常走过裂缝脚底最多低几像素。
const CRACK_PIT_DEPTH: float = 13.0
## 掉进裂缝后放回的位置：右壁最高点再往右这么多。
const CRACK_RESPAWN_INSET: float = 45.0
## 开神之力后匾额、家丁在多少秒内渐渐慢下来（不是一下子定住），线稿世界
## 同步淡入。用户要求“一秒以内逐步放慢直到停止”（2026-12-15），终调归用户。
const DREAMGAP_RAMP_SECONDS: float = 0.6
## 出口离右墙的距离（px）。在窗户触发区右边。
const EXIT_INSET: float = 90.0
const FADE_OUT_SECONDS: float = 0.45
const FADE_HOLD_SECONDS: float = 0.25
## 碎片收进梦奁后：停一拍 → 慢黑 → 切场景（醒来在 courtyard_04 演）。
const FAINT_DELAY_SECONDS: float = 0.48
const FAINT_FADE_OUT_SECONDS: float = 1.2

# --- 首次操作教学 ---
const LESSON_LOCK := &"hallway_lesson"
## 实测从裂缝左沿前约 42px 起跳能越过花冠。
const JUMP_LEAD: float = 42.0
const PLAQUE_LEAD: float = 165.0
## 玩家越过 A 右缘多少像素才算“过了 A”。
const PLAYER_CLEAR_MARGIN: float = 30.0
## 贴地倾斜在牌匾附近关掉、人物保持直立：牌匾左右各再留这么宽（2026-12-18 用户定）。
const PLAQUE_UPRIGHT_MARGIN: float = 120.0
## 牌匾匾身相对陷阱 A 中心的半宽（hallway_plaque_visual 的 BOARD_X0..X1 + TEX_OFFSET，再乘匾额缩放）。
const PLAQUE_HALF_WIDTH: float = 179.0 * PlaqueVisualScript.PLAQUE_SCALE
## 匾额落地震屏（像素, 秒）：玩家附近 / 匾额在画面里但离得远。
const PLAQUE_SHAKE_NEAR := Vector2(6.0, 0.3)
const PLAQUE_SHAKE_FAR := Vector2(3.0, 0.25)
## 追逐中先于家丁穿过匾额 = 胜负已定（2026-12-20 用户要求：再往左跑会掉进裂隙，节奏就乱了）。
## 锁输入，走到匾额左侧那块平地（击杀演出里丽娘替身站的位置，_kill_stand_x()）停下、
## 向右回头，再进击杀演出。
const VICTORY_LOCK := &"hallway_victory"
## 停稳回头后，进击杀演出前留的一拍（秒）。终调归用户。
const VICTORY_TURN_HOLD_SECONDS: float = 0.4
## 离停步点这么近（px）且停稳就算走到。
const VICTORY_MARK_TOLERANCE: float = 4.0
## 走向停步点最多走几秒（防卡死）。
const VICTORY_WALK_TIMEOUT: float = 3.0
## 胜负已定后家丁停在匾额右边，不在这一拍里抓人、也不被正在走的匾额砸：
## 原点离判定区右缘这么远，朝左时身子最左（BodyShape 约 −59）不进匾下。
const GHOST_HOLD_MARGIN: float = 60.0
## 教学段在 B 上失败后，落在 B 前几旅行秒。
const TRAP_B_CHECKPOINT_LEAD_SECONDS: float = 1.5
## 在 B 上（落水）失败几次后给一句提示。
const TRAP_B_HINT_AFTER_DEATHS: int = 2
## 在河岸边被挡住、没开神之力，呆站几秒后提示一句。
const TRAP_B_BANK_HINT_SECONDS: float = 4.0
## 离岸边多近算“站在岸边”（px）。
const TRAP_B_BANK_ZONE: float = 110.0
const LessonHint := preload("res://scripts/ui/hallway_lesson_hint.gd")
const TRAP_B_BANK_HINT := "水这样深……不知借着神之力，能否寻得一条路。"
const TRAP_B_HINT := "只怕还未到对岸，便要力竭了……河中央那根倒梁上，倒像是能歇一歇。"
const FADE_IN_SECONDS: float = 0.45
## 出生点离左端锁门的距离（px，不随速度缩放）。
const SPAWN_MARGIN: float = 150.0
## 鬼魂蛰伏位在窗户右侧的偏移（px）。
const GHOST_HOME_OFFSET: float = 60.0
## 首次、已看过花窗和失败重试共用起跑距离，避开家丁前伸的手臂。
const WINDOW_ESCAPE_OFFSET: float = 360.0
## 河面高度（世界 y）= 全关最低处。与 courtyard 关卡的地脚一致，背景 648 高、
## 相机 fixed_y 324。其余地面跟美术走（Route）。
const FLOOR_Y: float = 588.0
## 玩家落位比地面高多少（脚底悬空一点，下一帧落地）。
const STAND_LIFT: float = 28.0

# --- 表现参数（手感终调归用户）---
const CAM_CHASE_ZOOM: float = 0.88
const PRESSURE_RANGE_SECONDS: float = 1.5
const HIT_ZOOM: float = 0.78
const HIT_SECONDS: float = 1.25
## 拉远 / 收回各用多少秒（比受击本身慢，让玩家看清）。
const HIT_ZOOM_IN_SECONDS: float = 0.7
const HIT_ZOOM_OUT_SECONDS: float = 1.1
## 优先让丽娘和桩子保持可读。家丁跑出画面时由受击声音和字幕接手。
const HIT_ZOOM_MIN: float = 0.74
const POST_INK_SHADER := preload("res://assets/shaders/hallway_river_post.gdshader")
const POST_WARNING_SECONDS: float = 0.65
const POST_WARNING_SCATTER: float = 0.62
## 家丁离画面左右边缘至少留多少世界像素。
const HIT_FRAME_MARGIN: float = 150.0
const HURT_CAMERA_FOCUS := Vector2(-45.0, -190.0)
const KILL_FRAME_HEIGHT: float = 590.0
const KILL_ACTOR_OFFSET: float = -339.0
const KILL_FOCUS := Vector2(-124.0, -249.0)
const KILL_ZOOM: float = 1.19
const KILL_REACH_SECONDS: float = 2.05
const KILL_DISSOLVE_SECONDS: float = 1.24
const PLAQUE_KILL_HANG_SECONDS: float = 0.60
const PLAQUE_KILL_OVERLAP: float = 10.0
## 家丁头顶最高处相对原点的横向位置（原画朝向；BodyShape 最高点附近）。
const BOSS_HEAD_X: float = -40.0
const VIGNETTE_MAX_ALPHA: float = 0.55
const DOOR_COLOR_LOCKED := Color(0.3, 0.18, 0.14, 1.0)
const DOOR_COLOR_OPEN := Color(0.36, 0.52, 0.3, 1.0)
const WINDOW_COLOR := Color(0.45, 0.55, 0.75, 0.9)
const WINDOW_COLOR_DARK := Color(0.12, 0.1, 0.17, 1.0)

@export_group("Layout（旅行秒 × player.move_speed）")
@export_range(0.5, 10.0, 0.1) var spawn_to_trap_a_seconds: float = 3.0
## 必须长于陷阱 A 的安全窗，短于神之力单次满能量时长。
@export_range(0.2, 5.0, 0.1) var trap_a_width_seconds: float = 1.0

@export_group("Tutorial")
@export var jump_tutorial_enabled: bool = true
@export var dream_gap_tutorial_enabled: bool = true
@export var river_hints_enabled: bool = false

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
var _fragment_view: CanvasLayer = null
var _ambience: Node2D = null
var _plaque: Node2D = null
var _tutorial_hint: LessonHint
var _hit_left: float = 0.0
## 受击拉远的进度 0..1（家丁真正落水 / 被砸中才开始）；_base_zoom 是不含拉远的追逐倍率。
var _hit_reveal: float = 0.0
var _base_zoom: float = 1.0
var _return_zoom: float = 0.0
var _hurt_cry := AudioStreamPlayer.new()
var _chase_audio := ChaseAudio.new()
var _rope_warning: bool = false
var _lantern_dark: bool = false
var _lantern_tween: Tween
var _river_hit_sound: AudioStreamWAV
var _plain_hit_sound: AudioStreamWAV
var _post_materials: Array[ShaderMaterial] = []
var _post_scatter: float = -1.0
@onready var _art: Node2D = $Background/Art
@onready var _art_tint: Color = _art.modulate
@onready var _bars: FrameBars = $FrameBars
@onready var _normal_height: float = _bars.gameplay_height
@onready var _normal_top_bar: float = _bars.get_bar_height()
var _hurt_scene_active: bool = false
var _mother_shadow := MotherShadowScript.new()
var _candle := CandleScript.new()
var _lantern_flicker := LanternFlickerScript.new()
var _crack_pit := Area2D.new()
var _crack_respawn := Vector2.ZERO
var _kill_actor: AnimatedSprite2D
var _paused_before_kill: bool = false
## 最近一次计数的命中来自哪个陷阱：击毙那一下是匾额时走匾额击杀演出。
var _last_hit_trap: Node = null
## 先于家丁穿过了匾额（胜负已定）：之后不再计抓人和陷阱命中，家丁停在 _ghost_hold_x 右边。
var _victory_claimed: bool = false
var _ghost_hold_x: float = INF
## 教学进度：讲解只放一次（整关有效）；是否已过 A 决定教学段失败的落点。
var _lesson_action: StringName = &""
var _jump_intro_shown: bool = false
var _trap_a_intro_shown: bool = false
var _passed_trap_a: bool = false
var _energy_intro_shown: bool = false
var _energy_hint_left: float = 0.0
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
@onready var _sky = $Background/Art/Far/Sky
@onready var _trap_a = $TrapA
@onready var _trap_b = $TrapB
@onready var _ghost = $Ghost
@onready var _fade = $ScreenFade
@onready var _flower: FlowerVisual = $Background/Art/Main/FloatingFlower
@onready var _flower_hazard: Area2D = $FlowerHazard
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
@onready var _precepts_scroll: Node2D = $Background/Art/FrontText
@onready var _precepts_pillar: Sprite2D = $Background/Art/Front/FrontPillar
@onready var _return_lantern: Sprite2D = $Background/Art/Lanterns/Lantern07
@onready var _energy_panel: DreamGapMeter = $UI/EnergyPanel
@onready var _energy_panel_y: float = _energy_panel.position.y
@onready var _event: Label = $UI/MsgPanel/Rows/EventLabel
@onready var _msg_panel: Control = $UI/MsgPanel
@onready var _ui_layer: CanvasLayer = $UI


func _ready() -> void:
	# 布局必须先算好：LevelBase._ready() 按 SpawnPoint 放人。
	_apply_layout()
	super._ready()
	# 整关都用追逐战那套侧身待机（不只是追逐阶段）。
	var visual := _player.get_node_or_null("PlayerVisual")
	if visual != null and visual.has_method(&"set_always_chase_idle"):
		visual.set_always_chase_idle(true)
	if visual != null and visual.has_method(&"set_ground_tilt"):
		visual.set_ground_tilt(true)
		var a_mid := (_a_left + _a_right) * 0.5
		var zones: Array[Vector2] = [Vector2(
			minf(_a_left, a_mid - PLAQUE_HALF_WIDTH) - PLAQUE_UPRIGHT_MARGIN,
			maxf(_a_right, a_mid + PLAQUE_HALF_WIDTH) + PLAQUE_UPRIGHT_MARGIN)]
		visual.ground_tilt_upright_zones = zones
	_trap_b.set_player(_player)
	# 桩子踩下去正在沉时起跳，不让下沉速度吃掉跳高（回浮时也不额外加高）。
	_player.platform_on_leave = CharacterBody2D.PLATFORM_ON_LEAVE_DO_NOTHING
	_ghost.set_player(_player)
	_ghost.set_ground_height_provider(get_floor_y_at)
	_wire()
	_build_vignette()
	_build_tutorial_hint()
	_msg_panel.visible = false # 没有消息时不留一块空黑条
	_build_dream_exit()
	# 先指定受光材质，让线稿层继续为原节点绑定 PSD 裁切与波前。
	_candle.name = "Candle"
	_player.add_sibling(_candle)
	_candle.prepare(_art, $Player/PlayerVisual/Sprite)
	_setup_wall_depth()
	_lantern_flicker.name = "LanternFlicker"
	add_child(_lantern_flicker)
	_lantern_flicker.setup(_art.get_node("Lanterns"))
	_build_rewind_presentation()
	var near_wall: Sprite2D = _art.get_node("Mid/MidWall01")
	var far_wall: Sprite2D = _art.get_node("Mid/MidWall02")
	_mother_shadow.name = "MotherWallShadow"
	far_wall.add_sibling(_mother_shadow)
	_mother_shadow.setup($Player/PlayerVisual/Sprite, [near_wall, far_wall], get_floor_y_at)
	_precepts_scroll.setup(_player)
	_candle.attach_shadows(_mother_shadow, near_wall)
	_plain_hit_sound = _make_hurt_cry()
	_river_hit_sound = _make_hurt_cry(true)
	_hurt_cry.volume_db = -7.0
	add_child(_hurt_cry)
	_chase_audio.name = "ChaseAudio"
	add_child(_chase_audio)
	_flower_hazard.body_entered.connect(_on_flower_touched)
	_build_crack_pit()
	# 相机边界由布局给出（没有整幅背景图可推），再按新边界重算 limit。
	_camera.world_bounds = Rect2(0.0, 0.0, _length, 648.0)
	_camera.refresh_bounds()
	if StoryFlagManager.has_flag(FLAG_GHOST_DEFEATED):
		_leave_finished_hallucination()


## 家丁已死还进到这里（旧存档 / 回头走）：幻境已经结束，黑着屏直接转去
## 下一关，不重演教学和追逐，也不再演醒来。
func _leave_finished_hallucination() -> void:
	_phase = Phase.GHOST_DEAD
	_sky.set_mood(_sky.MOOD_DREAD, 0.0)
	_flower.vanish(0.0)
	_is_resetting = true
	if _fade != null:
		_fade.set_opaque(true)
	_player.lock_input(LOCK_SOURCE)
	go_to_next_level.call_deferred(_exit.target_scene)


func _process(delta: float) -> void:
	if _phase == Phase.CHASE:
		_chase_time += delta
	_update_camera(delta)
	# 去花窗和转身逃跑都会穿过断柱，靠近时让出丽娘和墙影。
	var pillar_x: float = _precepts_pillar.to_global(_precepts_pillar.get_rect().get_center()).x
	_precepts_pillar.self_modulate.a = lerpf(.28, 1.0,
			smoothstep(115.0, 235.0, absf(_player.global_position.x - pillar_x)))
	_update_pressure(delta)
	_update_tutorial(delta)
	_energy_panel.visible = not _dialogue.is_showing() or _dialogue.is_subtitle_active()
	_energy_panel.set_energy(WorldTimeManager.get_energy_ratio(), WorldTimeManager.is_slow_time_active())
	_update_post_ink()
	_update_audio(delta)
	_update_return_lantern()


# --- 布局 ---------------------------------------------------------------------

## 墙根与路面共用一行高度图，随建关生成一次。墙上花窗、墙影和河段各自保留原层序。
func _setup_wall_depth() -> void:
	var heights: Image = Image.create(ceili(_length), 1, false, Image.FORMAT_RH)
	# 裂隙只切开前面的石路。背墙跨过坑底，接到右侧第一个坡顶。
	# 同一条线也让坑内露出的岩壁保持暗面，避免在花茎旁多画一截亮路。
	var left_lip: Vector2 = Route.GROUND_0[-1]
	var right_lip: Vector2 = Route.GROUND_1[0]
	for point: Vector2 in Route.GROUND_1:
		if point.y > right_lip.y:
			break
		right_lip = point
	for x: int in heights.get_width():
		var sample_x: float = x + 0.5
		var depth_y: float = get_floor_y_at(sample_x)
		if sample_x > left_lip.x and sample_x < right_lip.x:
			var t: float = inverse_lerp(left_lip.x, right_lip.x, sample_x)
			depth_y = lerpf(left_lip.y, right_lip.y, t)
		heights.set_pixel(x, 0, Color(depth_y, 0.0, 0.0))
	var profile: ImageTexture = ImageTexture.create_from_image(heights)
	for wall: Sprite2D in [$Background/Art/Mid/MidWall01, $Background/Art/Mid/MidWall02]:
		var paint: ShaderMaterial = wall.material
		paint.set_shader_parameter(&"floor_profile", profile)
		paint.set_shader_parameter(&"wall_wash", true)
	# 03 是河中歇脚的斜梁。河中两截栏杆也不参与墙边的明暗处理。
	for index: int in [1, 2, 4]:
		var ground: Sprite2D = _art.get_node("Main/MainGround%02d" % index)
		var paint: ShaderMaterial = ground.material
		paint.set_shader_parameter(&"floor_profile", profile)
		paint.set_shader_parameter(&"path_surface", true)
	for rail: Sprite2D in [$Background/Art/Near/NearRailing01, $Background/Art/Near/NearRailing04]:
		var paint: ShaderMaterial = ShaderMaterial.new()
		paint.shader = CandleScript.SURFACE
		paint.set_shader_parameter(&"wall_rail", true)
		rail.material = paint


func _apply_layout() -> void:
	var body := get_node(player_path) as Player
	var v: float = body.move_speed
	var spawn_x := SPAWN_MARGIN
	_a_left = spawn_x + spawn_to_trap_a_seconds * v
	_a_right = _a_left + trap_a_width_seconds * v
	# 河、花窗、全长跟着美术走（陷阱 A 的位置本来就和匾额画对齐）。
	var river_from: float = Route.HEAD_POST_TOPS[0][0].x
	var river_to: float = Route.LOTUS_POST_TOPS[Route.LOTUS_POST_TOPS.size() - 1][-1].x
	_b_left = -INF
	_b_right = INF
	for seg in Route.GROUND_SEGMENTS:
		if seg[seg.size() - 1].x <= river_from:
			_b_left = maxf(_b_left, seg[seg.size() - 1].x)
		elif seg[0].x >= river_to:
			_b_right = minf(_b_right, seg[0].x)
	_window_x = ART_WINDOW_X
	_length = ART_LENGTH
	_build_terrain(v, spawn_x)

	_spawn.position = _stand_point(spawn_x)
	var a_mid := (_a_left + _a_right) * 0.5
	_trap_a.position = Vector2(a_mid, get_floor_y_at(a_mid))
	_trap_a.set_zone_width(_a_right - _a_left)
	_trap_b.position = Vector2((_b_left + _b_right) * 0.5, FLOOR_Y)
	_layout_river()
	_window.position = Vector2(_window_x, get_floor_y_at(_window_x))
	var home_x := _window_x + GHOST_HOME_OFFSET
	_ghost.set_home_position(Vector2(home_x, get_floor_y_at(home_x)))
	_left_door.position = Vector2(40.0, get_floor_y_at(40.0))
	_right_wall.position = Vector2(_length, get_floor_y_at(_length))
	var exit_x := _length - EXIT_INSET
	_exit.position = Vector2(exit_x, get_floor_y_at(exit_x))

	_build_ground()
	_hide_graybox()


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
	return lerpf(_terrain_y[i - 1], _terrain_y[i], t)


## 玩家在 x 处的落位点（脚底略高于地面）。
func _stand_point(x: float) -> Vector2:
	return Vector2(x, get_floor_y_at(x) - STAND_LIFT)


## 行走面：美术地面图层的上沿（Route.GROUND_SEGMENTS），两点之间线性插值；
## 河那一段是水面高度（家丁、落位、河的原点都问它），左右各往外延一截。
## 地面上的裂缝只断碰撞，这里按两边连起来（家丁从上面飘过去）。
func _build_terrain(_v: float, _spawn_x: float) -> void:
	var pts := PackedVector2Array()
	var first: PackedVector2Array = Route.GROUND_SEGMENTS[0]
	var last: PackedVector2Array = Route.GROUND_SEGMENTS[Route.GROUND_SEGMENTS.size() - 1]
	pts.append(Vector2(-400.0, first[0].y))
	for seg in Route.GROUND_SEGMENTS:
		if seg[0].x >= _b_right:
			pts.append(Vector2(_b_left + 1.0, FLOOR_Y))
			pts.append(Vector2(_b_right - 1.0, FLOOR_Y))
		for p in seg:
			if pts.size() == 0 or p.x > pts[pts.size() - 1].x:
				pts.append(p)
	pts.append(Vector2(_length + 400.0, last[last.size() - 1].y))
	_terrain_x = PackedFloat32Array()
	_terrain_y = PackedFloat32Array()
	for p in pts:
		_terrain_x.append(p.x)
		_terrain_y.append(p.y)


func _build_ground() -> void:
	for child in _ground.get_children():
		child.free()
	for child in _floor_visual.get_children():
		child.free()
	# 每段地面一块碰撞：普通地面贴美术，石像和太湖石下面走单独绘制的通行线。
	for seg in Route.GROUND_SEGMENTS:
		var shape := CollisionPolygon2D.new()
		# 用轮廓碰撞，避免实心多边形分解出的内部边卡住跑过曲线的人物。
		shape.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
		shape.polygon = _band(seg, GROUND_BOTTOM_Y)
		_ground.add_child(shape)
		var visual := Polygon2D.new()
		visual.color = _floor_visual.color
		visual.polygon = shape.polygon
		_floor_visual.add_child(visual)


## 上缘沿 top 走、下缘平到 bottom_y 的一条带。
func _band(top: PackedVector2Array, bottom_y: float) -> PackedVector2Array:
	var poly := PackedVector2Array(top)
	poly.append(Vector2(top[top.size() - 1].x, bottom_y))
	poly.append(Vector2(top[0].x, bottom_y))
	return poly


## 换上正式美术后，灰盒的墙、地面色带、栏杆、门和窗的色块都不画了
## （碰撞和触发区照旧）。倒放环境的色块占位（花瓣 / 灯笼 / 茶盏）也先藏起来，
## 时间轴照走，等对应的美术件接进来再换。
func _hide_graybox() -> void:
	_floor_visual.visible = false
	for child in _floor_visual.get_children():
		(child as CanvasItem).visible = false
	_wall.visible = false
	var railing := $Background/FrontParallax/Railing as Sprite2D
	if railing != null:
		railing.visible = false
	_left_door_visual.visible = false
	($Geometry/RightWall/Visual as CanvasItem).visible = false
	_window_visual.visible = false


## 河：左岸 → 三根人头桩（神之力下浮出）→ 倒下的梁（歇脚，一直在）→
## 三根莲花桩（神之力下浮出）→ 右岸假山脚。坐标换到河节点的本地（原点 = 水面）。
func _layout_river() -> void:
	var origin: Vector2 = _trap_b.position
	var seg1 := _to_local_lines(Route.HEAD_POST_TOPS, origin)
	var seg2 := _to_local_lines(get_lotus_post_tops(), origin)
	var ramp := PackedVector2Array()
	for p in Route.RAMP:
		ramp.append(p - origin)
	_trap_b.rest_stone_starts_solid = true
	_trap_b.set_custom_layout(_b_left - origin.x, _b_right - origin.x, seg1, ramp, seg2)
	for i in HEAD_POST_SPRITES.size():
		_trap_b.attach_visual(0,
			_post_sprite("head_post_%02d.png" % (i + 1), HEAD_POST_SPRITES[i] - origin), i)
	for i in LOTUS_POST_SPRITES.size():
		_trap_b.attach_visual(2,
			_post_sprite("lotus_post_%02d.png" % (i + 1),
				LOTUS_POST_SPRITES[i] + _lotus_post_offset(i) - origin), i)


## 第 i 根莲花桩相对美术原位的偏移（见 LOTUS_SPACING_SCALE）。
func _lotus_post_offset(i: int) -> Vector2:
	var base_x: float = Route.LOTUS_POST_TOPS[0][0].x
	var dx: float = (Route.LOTUS_POST_TOPS[i][0].x - base_x) * (LOTUS_SPACING_SCALE - 1.0)
	var dy: float = -LOTUS_LAST_RAISE if i == Route.LOTUS_POST_TOPS.size() - 1 else 0.0
	return Vector2(dx + LOTUS_SHIFT_X, dy)


## 莲花桩上沿（世界坐标），已含间距 / 平移 / 抬高的调整。测试也用它。
func get_lotus_post_tops() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for i in Route.LOTUS_POST_TOPS.size():
		var off := _lotus_post_offset(i)
		var line := PackedVector2Array()
		for p in Route.LOTUS_POST_TOPS[i]:
			line.append(p + off)
		out.append(line)
	return out


func _to_local_lines(lines: Array[PackedVector2Array], origin: Vector2) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for line in lines:
		var local := PackedVector2Array()
		for p in line:
			local.append(p - origin)
		out.append(local)
	return out


func _post_sprite(file: String, local_pos: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = load(ART_DIR + file)
	sprite.centered = false
	sprite.position = local_pos
	sprite.z_index = -1 # 和中景同层：在人物后面
	var material := ShaderMaterial.new()
	material.shader = POST_INK_SHADER
	sprite.material = material
	_post_materials.append(material)
	return sprite


# --- 表现层 -------------------------------------------------------------------

func _update_audio(delta: float) -> void:
	if _is_resetting:
		return
	var x := _player.global_position.x
	var warn: bool = absf(x - _trap_a.global_position.x) < 770.0 and _trap_a.is_telegraphing()
	if warn and not _rope_warning:
		_chase_audio.play_rope(_trap_a.global_position)
	_rope_warning = warn
	# 规训文字处原有的隔墙低语已删（2026-12-20 用户要求）。
	_chase_audio.track_steps(_player, delta, x > _b_left and x < _b_right)
	_chase_audio.track_pursuit(_player, _ghost, delta,
		_phase == Phase.CHASE and _hit_left == 0.0 and _ghost.is_chasing())
	_chase_audio.track_energy(_player.global_position, _energy_panel.is_low_energy_warning_active(), delta)


func _update_return_lantern() -> void:
	if _lantern_dark or _phase != Phase.CHASE or _is_resetting:
		return
	var ahead := _player.global_position.x - _return_lantern.global_position.x
	if ahead < 550.0 and ahead > -120.0:
		_lantern_dark = true
		_lantern_tween = create_tween()
		_lantern_tween.tween_property(_return_lantern, "self_modulate", Color(0.62, 0.47, 0.51), 0.08)
		_lantern_tween.tween_property(_return_lantern, "self_modulate", Color(0.92, 0.77, 0.84), 0.10)
		_lantern_tween.tween_property(_return_lantern, "self_modulate", Color(0.40, 0.32, 0.39), 0.32)


func _update_post_ink() -> void:
	var scatter := 0.0
	if not _trap_b.is_settled():
		if _trap_b.is_revealed():
			var remaining := WorldTimeManager.get_active_time_remaining()
			scatter = POST_WARNING_SCATTER * (1.0 - smoothstep(0.0, POST_WARNING_SECONDS, remaining))
		else:
			scatter = 1.0 # 已撤掉碰撞的桩，残影随原有的沉没淡出离场。
	if is_equal_approx(scatter, _post_scatter):
		return
	_post_scatter = scatter
	for material in _post_materials:
		material.set_shader_parameter(&"scatter", scatter)


## 追逐时相机只略拉远，始终以玩家为中心：不偏向鬼魂，
## 否则鬼魂落后太多时前方的陷阱会被挤出画面。
func _update_camera(delta: float) -> void:
	var target_zoom := 1.0
	if _phase == Phase.CHASE and not _ghost.is_dormant() and not _ghost.is_dead():
		target_zoom = CAM_CHASE_ZOOM
	_base_zoom = lerpf(_base_zoom, target_zoom, minf(delta * 3.0, 1.0))
	var was_revealing := _hit_reveal > 0.0
	var reveal_wanted := _hit_left > 0.0
	if reveal_wanted:
		_hit_reveal = move_toward(_hit_reveal, 1.0, delta / HIT_ZOOM_IN_SECONDS)
	else:
		_hit_reveal = move_toward(_hit_reveal, 0.0, delta / HIT_ZOOM_OUT_SECONDS)
	var z := _base_zoom
	if _phase == Phase.TUTORIAL:
		var pressure: float = _precepts_scroll.pressure
		z *= 1.0 + .05 * pressure
		_art.modulate = _art_tint.lerp(_art_tint * Color(.92, .92, .92), pressure)
	elif _phase == Phase.CHASE and _chase_time < .26:
		z += _return_zoom * (1.0 - smoothstep(0.0, .26, _chase_time))
	if _hit_reveal > 0.0:
		var far := clampf(minf(HIT_ZOOM, _zoom_to_frame_ghost()), HIT_ZOOM_MIN, HIT_ZOOM)
		z = lerpf(_base_zoom, far, smoothstep(0.0, 1.0, _hit_reveal))
		# 同步收边，避免拉远时露出长卷上下边缘。
		_set_hit_frame_height(_normal_height * minf(z / CAM_CHASE_ZOOM, 1.0))
	elif was_revealing:
		_set_hit_frame_height(_normal_height)
	if _hit_left > 0.0:
		_hit_left = maxf(0.0, _hit_left - delta)
		var elapsed := HIT_SECONDS - _hit_left
		var pulse := smoothstep(0.0, 0.06, elapsed) * (1.0 - smoothstep(0.06, 0.44, elapsed))
		_art.modulate = _art_tint.lerp(_art_tint * Color(0.82, 0.52, 0.52), pulse)
		if _hit_left == 0.0:
			_ghost.get_node("Visual").end_hurt()
	_camera.zoom = Vector2(z, z)


func _set_hit_frame_height(height: float) -> void:
	_bars.gameplay_height = height
	_energy_panel.position.y = _energy_panel_y + _bars.get_bar_height() - _normal_top_bar


## 以丽娘为中心时，能把家丁装进画面的最大倍率。
func _zoom_to_frame_ghost() -> float:
	var dx := absf(_ghost.global_position.x - _camera.get_screen_center_position().x)
	return get_viewport_rect().size.x * 0.5 / (dx + HIT_FRAME_MARGIN)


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


## 在玩家物理帧前检查，避免低帧率时一步跨过起跳点。空中不强行打断。
func _physics_process(_delta: float) -> void:
	_update_plaque_victory()
	if _phase != Phase.TUTORIAL or _is_resetting or _passed_trap_a or get_tree().paused:
		return
	if _player.is_input_locked() or not _player.is_on_floor() or _player.velocity.x <= 0.0:
		return
	var x: float = _player.global_position.x
	var lip: float = Route.GROUND_0[-1].x
	if jump_tutorial_enabled and not _jump_intro_shown and x >= lip - JUMP_LEAD and x < lip:
		if not Input.is_action_pressed(&"jump"):
			_jump_intro_shown = true
			_begin_lesson(&"jump")
	elif dream_gap_tutorial_enabled and not _trap_a_intro_shown and x >= _a_left - PLAQUE_LEAD and x < _a_left:
		if WorldTimeManager.can_request_slow_time() and not Input.is_action_pressed(&"slow_time"):
			_trap_a_intro_shown = true
			plaque_approached.emit()


func start_power_lesson() -> void:
	# 上升到八成时定格，保留神之力渐停所需的时间。
	_trap_a.set_cycle_time((_trap_a.safe_duration - _trap_a.telegraph_duration) * 0.6)
	_shake.stop()
	# 对白期间已按住 Shift 时，能力组件已记下按键，直接兑现这次施法。
	if Input.is_action_pressed(&"slow_time"):
		_player.get_node("DreamGapAbility").toggle()
	else:
		_begin_lesson(&"slow_time")


func _begin_lesson(action: StringName) -> void:
	_dialogue.clear_subtitle()
	_lesson_action = action
	var target := _player.get_global_transform_with_canvas().origin
	if action == &"slow_time":
		target = _trap_a.get_global_transform_with_canvas().origin
		_energy_panel.hide()
	_tutorial_hint.focus(action, target)
	_player.lock_input(LESSON_LOCK)
	get_tree().paused = true
	get_tree().physics_frame.connect(_poll_lesson)


## 暂停时仍能读按住状态。先解锁，同一拍让 Player / DreamGapAbility 自己处理按键。
func _poll_lesson() -> void:
	if not Input.is_action_pressed(_lesson_action):
		return
	if _lesson_action == &"jump" and Input.get_axis(&"move_left", &"move_right") <= 0.0:
		return
	_end_lesson()


func _end_lesson() -> void:
	get_tree().physics_frame.disconnect(_poll_lesson)
	_player.unlock_input(LESSON_LOCK)
	_tutorial_hint.remind("")
	_lesson_action = &""
	get_tree().paused = false


func _update_tutorial(delta: float) -> void:
	if _phase != Phase.TUTORIAL or _is_resetting:
		_energy_hint_left = 0.0
		_tutorial_hint.remind("")
		return
	var x: float = _player.global_position.x
	if not _passed_trap_a and x > _a_right + PLAYER_CLEAR_MARGIN:
		_passed_trap_a = true
		# 完成穿越后才讲蓄力。松开后留一段时间看真实的回充，不暂停世界。
		if dream_gap_tutorial_enabled and not _energy_intro_shown and _trap_a_intro_shown:
			_energy_intro_shown = true
			_energy_hint_left = 2.8
	var dialogue_open: bool = _dialogue != null and _dialogue.is_showing()
	var prompt := ""
	if not dialogue_open and not _player.is_input_locked():
		var lip: float = Route.GROUND_0[-1].x
		if _jump_intro_shown and x >= lip - 160.0 and x < lip and _player.is_on_floor():
			prompt = "向右跑，在裂隙边按空格起跳"
		elif _trap_a_intro_shown and not _passed_trap_a and x >= _a_left - PLAQUE_LEAD - 40.0:
			if WorldTimeManager.is_slow_time_active():
				prompt = "按住 Shift，向右穿过匾额" if not _trap_a.is_dangerous() else "松开 Shift，等匾额再次升起"
			else:
				prompt = "匾额开始升起时，按住 Shift"
	if _energy_hint_left > 0.0 and not dialogue_open and x > _a_right and x < _b_left - TRAP_B_BANK_ZONE:
		var using_power := WorldTimeManager.is_slow_time_active()
		_tutorial_hint.guide_energy(_energy_panel, using_power)
		if not using_power:
			_energy_hint_left = maxf(0.0, _energy_hint_left - delta)
	else:
		_energy_hint_left = 0.0
		_tutorial_hint.remind(prompt)
	if river_hints_enabled:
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
	_tutorial_hint = LessonHint.new()
	_tutorial_hint.name = "ActionHint"
	$FrameBars.add_child(_tutorial_hint)
	_tutorial_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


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
	# 落闸震屏接在匾额画面的 slammed 上（真正砸到地面那一刻），见 _build_rewind_presentation。
	_trap_a.ghost_passed_safely.connect(_on_ghost_passed_safely)
	_ghost.caught_player.connect(_on_player_caught)
	_ghost.hit_taken.connect(_on_ghost_wounded)
	_ghost.died.connect(_on_ghost_died)
	_window.body_entered.connect(_on_window_entered)
	var ability := _player.get_node_or_null("DreamGapAbility")
	if ability != null:
		ability.ability_denied.connect(_on_ability_denied)


## 没有可用能量时按 Shift，能量条闪红。
func _on_ability_denied() -> void:
	if _deny_tween != null:
		_deny_tween.kill()
	_energy_panel.modulate = Color(1.0, 0.45, 0.45)
	_deny_tween = create_tween()
	_deny_tween.tween_property(_energy_panel, "modulate", Color.WHITE, 0.3)


## 匾额砸到地面：玩家附近（1.5 旅行秒内）震得明显些；匾额还在画面里时整个场景
## 微微一震；离得更远就不震（周期 2 秒一次，满关都震会很吵）。
func _on_gate_slammed() -> void:
	plaque_landed.emit()
	var dist := absf(_player.global_position.x - _trap_a.global_position.x)
	var half_view := get_viewport_rect().size.x * 0.5 / maxf(_camera.zoom.x, 0.01)
	if dist < _player.move_speed * 1.5:
		_shake.shake(PLAQUE_SHAKE_NEAR.x, PLAQUE_SHAKE_NEAR.y)
		_chase_audio.play_impact(_trap_a.global_position, -7.0)
	elif dist < half_view + PLAQUE_HALF_WIDTH:
		_shake.shake(PLAQUE_SHAKE_FAR.x, PLAQUE_SHAKE_FAR.y)
		_chase_audio.play_impact(_trap_a.global_position, -16.0)


func _on_ghost_passed_safely(_ghost_node) -> void:
	_show("匾额被你定住了——它跟着过来了！")


func begin_precepts() -> void:
	_precepts_scroll.look_around()


func focus_on_precepts() -> void:
	_precepts_scroll.focus_on_precepts()
	_candle.flutter()


func _on_window_entered(body: Node2D) -> void:
	if not (body is Player) or _phase != Phase.TUTORIAL or _is_resetting:
		return
	_precepts_scroll.reset_pose()
	_art.modulate = _art_tint
	_chase_audio.hush()
	window_reached.emit()


func _chase_start_point() -> Vector2:
	var x := _window_x - WINDOW_ESCAPE_OFFSET
	return Vector2(x, get_floor_y_at(x))


func start_window_chase(transformed: bool = false) -> void:
	if _phase == Phase.TUTORIAL and not _is_resetting:
		_player.global_position = _chase_start_point()
		_start_chase(transformed)


func _start_chase(transformed: bool = false) -> void:
	_player.velocity = Vector2.ZERO
	_player.face(-1)
	_phase = Phase.CHASE
	_precepts_scroll.start_escape(transformed)
	_return_zoom = .42 if transformed else 0.0
	# 遇到家丁之后整幅画面从胭脂雾渐变成青绿梦境，之后不再变回（2026-12-18 用户定）。
	if _sky.get_mood() != _sky.MOOD_DREAD:
		_sky.set_mood(_sky.MOOD_DREAD)
		_candle.enter_nightmare()
	# 家丁追来时灯笼开始乱闪（2026-12-20 用户要求）；家丁死了或整轮复位才停。
	_lantern_flicker.set_active(true)
	_chase_time = 0.0
	_ghost.activate(transformed)
	if _window_tween != null:
		_window_tween.kill()
	_window_tween = create_tween()
	_window_tween.tween_property(_window_visual, "color", WINDOW_COLOR_DARK, 0.4)
	if not transformed:
		_shake.shake(7.0, 0.35)
	_msg_panel.hide()


## 家丁死后陷阱不再伤人：赢下的追逐不能因为回头踩闸被整关复位。
func _on_trap_player_hit(_hit_player: Player, trap) -> void:
	if _phase == Phase.GHOST_DEAD or _is_resetting:
		return
	if _phase == Phase.TUTORIAL and trap == _trap_b:
		_trap_b_deaths += 1
	_restart_after_failure()
	if trap == _trap_b:
		_chase_audio.play_splash(_player.global_position)


func _on_flower_touched(body: Node2D) -> void:
	if body != _player or _phase == Phase.GHOST_DEAD or _is_resetting:
		return
	_shake.shake(6.0, 0.2)
	_begin_reset(Restart.SPAWN, true)


## 裂缝里脚底低于左沿 CRACK_PIT_DEPTH 的那一块（左壁、右壁贴地面轮廓，底到 GROUND_BOTTOM_Y）。
func _build_crack_pit() -> void:
	var left: PackedVector2Array = Route.GROUND_SEGMENTS[0]
	var right: PackedVector2Array = Route.GROUND_SEGMENTS[1]
	var lip: Vector2 = left[left.size() - 1]
	var top := lip.y + CRACK_PIT_DEPTH
	# 右壁从坑底往上取到 top 那条线（最后一段插值），再往上走到右壁顶（不再升高为止）。
	var wall := PackedVector2Array([right[0]])
	var i := 1
	while i < right.size() and right[i].y >= top:
		wall.append(right[i])
		i += 1
	if i < right.size():
		var prev: Vector2 = right[i - 1]
		wall.append(prev.lerp(right[i], (prev.y - top) / maxf(prev.y - right[i].y, 0.001)))
	var crest: Vector2 = right[mini(i, right.size() - 1)]
	while i + 1 < right.size() and right[i + 1].y <= crest.y:
		i += 1
		crest = right[i]
	var poly := PackedVector2Array([Vector2(lip.x, top)])
	for j in range(wall.size() - 1, -1, -1):
		poly.append(wall[j])
	poly.append(Vector2(right[0].x, GROUND_BOTTOM_Y))
	poly.append(Vector2(lip.x, GROUND_BOTTOM_Y))
	var shape := CollisionPolygon2D.new()
	shape.polygon = poly
	_crack_pit.name = "CrackPit"
	_crack_pit.collision_layer = 0
	_crack_pit.monitorable = false
	_crack_pit.add_child(shape)
	add_child(_crack_pit)
	_crack_pit.body_entered.connect(_on_crack_pit_entered)
	_crack_respawn = _stand_point(crest.x + CRACK_RESPAWN_INSET)


## 只在家丁死后管：之前碰花先失败（_on_flower_touched）。
func _on_crack_pit_entered(body: Node2D) -> void:
	if body != _player or _phase != Phase.GHOST_DEAD or _is_resetting:
		return
	_respawn_from_crack()


## 家丁死后不能走全复位（会把陷阱、阶段都还原）：只黑屏挪回裂缝右侧。
func _respawn_from_crack() -> void:
	_is_resetting = true
	_player.lock_input(LOCK_SOURCE)
	_player.velocity = Vector2.ZERO
	if _fade != null:
		await _fade.fade_out(FADE_OUT_SECONDS)
	_player.global_position = _crack_respawn
	_player.velocity = Vector2.ZERO
	if _fade != null:
		await _fade.fade_in(FADE_IN_SECONDS)
	_player.unlock_input(LOCK_SOURCE)
	_is_resetting = false


func _on_player_caught(_caught_player: Player) -> void:
	if _is_resetting or _victory_claimed:
		return # 鬼魂每帧扫 overlap，黑幕期间会连发；胜负已定后不再抓人
	_caught_count += 1
	_shake.shake(10.0, 0.25)
	_show("被家丁抓住了。")
	_restart_after_failure()


func _on_trap_ghost_hit(ghost, trap) -> void:
	# 胜负已定后那一击由 _claim_plaque_victory() 自己补上，别让匾额提前砸中。
	if _counted_hits.has(trap) or _is_resetting or _victory_claimed:
		return
	_counted_hits[trap] = true
	_last_hit_trap = trap
	# 陷阱可以带自己的硬直时长（河里更久：玩家要在歇脚石上回能量）。
	var stun: float = -1.0
	if "ghost_stun_seconds" in trap:
		stun = trap.ghost_stun_seconds
	ghost.take_trap_hit(stun)


## 家丁硬直期间仍以丽娘为中心，受击表现用正常游戏时间。
func _on_ghost_wounded(_remaining_hp: int) -> void:
	var boss: Node = _ghost.get_node("Visual")
	var river_hit: bool = _last_hit_trap == _trap_b
	boss.play_hurt()
	if river_hit:
		boss.set_river_wounded(true)
	_chase_audio.hush()
	_hit_left = HIT_SECONDS
	_shake.shake(5.0, 0.18)
	_hurt_cry.stream = _river_hit_sound if river_hit else _plain_hit_sound
	_hurt_cry.play()
	if river_hit:
		ghost_trapped_in_river.emit()


func _clear_hit_feedback() -> void:
	_dialogue.clear_subtitle()
	_hurt_cry.stop()
	if _hit_left > 0.0:
		_hit_left = 0.0
		_art.modulate = _art_tint
		_set_hit_frame_height(_normal_height)
		_camera.zoom = Vector2.ONE * CAM_CHASE_ZOOM
		_ghost.get_node("Visual").end_hurt()
	if _hit_reveal > 0.0:
		_hit_reveal = 0.0
		_set_hit_frame_height(_normal_height)
		_camera.zoom = Vector2.ONE * _base_zoom


## 临时家丁嘶叫：失谐双声、下滑颤音与短回声。进关合成一次。
func _make_hurt_cry(river_hit: bool = false) -> AudioStreamWAV:
	const RATE := 22050
	var sound := AudioStreamWAV.new()
	sound.mix_rate = RATE
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	var pcm := PackedByteArray()
	pcm.resize(RATE * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 22
	var delay := int(RATE * 0.135)
	var water := 0.0
	for i in RATE:
		var t := float(i) / RATE
		var hz := 95.0 + 230.0 * exp(-3.2 * t) + 12.0 * sin(53.0 * t)
		phase += TAU * hz / RATE
		var voice := sin(phase + 1.4 * sin(phase * 2.0)) + 0.65 * sin(phase * 0.49)
		voice += 0.22 * sin(phase * 4.06) + rng.randf_range(-0.1, 0.1)
		var voice_t := t - 0.045 if river_hit else t
		var amp := smoothstep(0.0, 0.018, voice_t) * (1.0 - smoothstep(0.09, 0.78, voice_t))
		var sample := 0.62 * tanh(voice * 1.5) * amp
		if i >= delay:
			sample += 0.28 * pcm.decode_s16((i - delay) * 2) / 32768.0
		if river_hit and t < 0.38:
			var noise := rng.randf_range(-1.0, 1.0)
			water = lerpf(water, noise, 0.14)
			var splash := smoothstep(0.0, 0.012, t) * exp(-t * 12.0) * (1.0 - smoothstep(0.24, 0.38, t))
			sample += splash * (0.55 * water + 0.18 * (noise - water) + 0.16 * sin(TAU * (118.0 - 70.0 * t) * t))
		pcm.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0 * (1.0 - smoothstep(0.92, 1.0, t))))
	sound.data = pcm
	return sound


# --- 先于家丁过匾：胜负已定 ---------------------------------------------------

## 追逐中丽娘整个过了匾额左缘，家丁还在匾额右边、只差最后一击（河里那下已中）：
## 胜负已定，交给 _claim_plaque_victory()。之后每帧把家丁挡在 _ghost_hold_x 右边。
func _update_plaque_victory() -> void:
	if _phase != Phase.CHASE or _is_resetting or get_tree().paused:
		return
	if _victory_claimed:
		if _ghost.global_position.x < _ghost_hold_x:
			_place_ghost_at(_ghost_hold_x)
		return
	if _player.global_position.x >= _a_left - PLAYER_CLEAR_MARGIN:
		return
	if _ghost.is_dead() or _ghost.get_hp() != 1 or _ghost.global_position.x <= _a_left:
		return
	_claim_plaque_victory()


## 锁输入、收掉神之力 → 走到替身的站位停稳 → 向右回头 → 停一拍 → 补上匾额那一击，
## 走原来的匾额击杀演出；演出放完才还输入。
func _claim_plaque_victory() -> void:
	_victory_claimed = true
	_ghost_hold_x = minf(_a_right + GHOST_HOLD_MARGIN, _ghost.global_position.x)
	_player.lock_input(VICTORY_LOCK)
	WorldTimeManager.stop_slow_time()
	await _walk_player_to(_kill_stand_x())
	if not _victory_pending():
		return
	_player.face(1)
	await get_tree().create_timer(VICTORY_TURN_HOLD_SECONDS, false).timeout
	if not _victory_pending():
		return
	_counted_hits[_trap_a] = true
	_last_hit_trap = _trap_a
	_ghost.take_trap_hit()
	if not _ghost.is_dead():
		_victory_claimed = false # 兜底：没打死就把追逐还给玩家
	if _hurt_scene_active:
		await ghost_hurt_scene_finished
	_player.unlock_input(VICTORY_LOCK)


func _victory_pending() -> bool:
	return _victory_claimed and not _is_resetting and _phase == Phase.CHASE and is_inside_tree()


## 不靠输入把丽娘走到 target_x 停稳（输入须已锁住）：按减速距离提前松开，停下不打滑；
## 跳过头了就走回来。
func _walk_player_to(target_x: float) -> void:
	var tree := get_tree()
	var ticks: int = Engine.physics_ticks_per_second
	for i in int(VICTORY_WALK_TIMEOUT * ticks):
		await tree.physics_frame
		if not _victory_pending():
			break
		var dx: float = target_x - _player.global_position.x
		var vx: float = _player.velocity.x
		# 逐帧减速比连续公式多走大约一帧的位移。
		var braking: float = vx * vx / (2.0 * _player.deceleration) + absf(vx) / ticks
		var closing: bool = signf(vx) == signf(dx)
		if _player.is_on_floor() and (absf(dx) <= VICTORY_MARK_TOLERANCE or (closing and absf(dx) <= braking)):
			_player.set_scripted_direction(0.0)
			if absf(vx) < 1.0 and absf(dx) <= VICTORY_MARK_TOLERANCE:
				break
		else:
			_player.set_scripted_direction(signf(dx))
	_player.set_scripted_direction(0.0)


## 击杀演出里丽娘替身站的位置：匾额左边那段平地（Route.GROUND_1 的 844.5–878.5 都是 y 505），
## 人物直立。胜负已定时真人也走到这里停下，切进演出时替身正好接在她身上。
func _kill_stand_x() -> float:
	return _trap_a.global_position.x + KILL_ACTOR_OFFSET


func _on_ghost_died() -> void:
	StoryFlagManager.set_flag(FLAG_GHOST_DEFEATED)
	_phase = Phase.GHOST_DEAD
	_clear_hit_feedback()
	_chase_audio.hush()
	_lantern_flicker.set_active(false)
	# 家丁死了浮游花就淡出消失（2026-12-20 用户要求）；碰花判定本来就在鬼死阶段失效。
	_flower.vanish()
	# 左门不开（决策 28）：左边没有出口，只能往右走回匾额下。
	_dismiss_traps()
	_ambience.stop_loop()
	chase_won.emit()
	# 用时与被抓次数是调节奏的标尺（目标 20–40s），留在消息里。
	print("[LEVEL:hallway_chase] 追逐用时 %.1fs，被抓 %d 次" % [_chase_time, _caught_count])
	if _last_hit_trap == _trap_a:
		await _play_plaque_kill()
	else:
		_mother_shadow.finish()
	# 空墙留白结束后才让碎片显出。
	var frag: Vector2 = _plaque.get_glow_piece_ground_point()
	_dream_exit.place.call_deferred(Vector2(frag.x, get_floor_y_at(frag.x)))


func is_ghost_hurt_scene_active() -> bool:
	return _hurt_scene_active


## 硬切到匾下，只恢复演出前可见的层。
func _play_plaque_kill() -> void:
	_hurt_scene_active = true
	var tree := get_tree()
	_paused_before_kill = tree.paused
	tree.paused = true
	_shake.stop()
	var boss: Node2D = _ghost.get_node("Visual")
	var old_mode := boss.process_mode
	boss.process_mode = Node.PROCESS_MODE_ALWAYS
	var bars: FrameBars = $FrameBars
	var old_height := bars.gameplay_height
	var old_facing: float = _ghost.get_facing()
	var hidden_items: Array[CanvasItem] = []
	for item: CanvasItem in [_player, $Background/Art/Near/NearVines, $Background/Art/FrontText]:
		if item.visible:
			hidden_items.append(item)
			item.hide()
	var hidden_layers: Array[CanvasLayer] = []
	for child in get_children():
		if child is CanvasLayer and child != bars and child.visible:
			hidden_layers.append(child)
			child.hide()
	_ghost._set_facing(1.0)
	_place_ghost_at(_plaque_kill_target_x())
	_ghost.show()
	boss.modulate = Color.WHITE
	boss.position = Vector2.ZERO
	boss.plaque_staged = true
	_stage_kill_actor()
	_plaque.scripted_lift = 1.0
	# 正式跟随镜头继续保留自己的限位与缓动历史。
	var shot := Camera2D.new()
	shot.name = "PlaqueKillCamera"
	shot.process_mode = Node.PROCESS_MODE_ALWAYS
	shot.zoom = Vector2.ONE * KILL_ZOOM
	add_child(shot)
	shot.global_position = _trap_a.global_position + KILL_FOCUS
	shot.make_current()
	shot.force_update_scroll()
	var closing := _real_tween()
	closing.tween_property(bars, "gameplay_height", KILL_FRAME_HEIGHT, 0.22).set_trans(Tween.TRANS_SINE)
	var rest_lift := await _plaque_kill_slam(boss)
	await _plaque_shadow_grab(boss)
	await _plaque_kill_finish(boss, rest_lift)
	await tree.create_timer(0.38, true).timeout
	var reopen := _real_tween()
	reopen.tween_property(bars, "gameplay_height", old_height, 0.2).set_trans(Tween.TRANS_SINE)
	await reopen.finished
	_clear_kill_actor()
	boss.clear_plaque_grip()
	boss.call(&"end_hurt")
	boss.set(&"plaque_notice", 0.0)
	boss.process_mode = old_mode
	_ghost._set_facing(old_facing)
	_camera.make_current()
	_camera.force_update_scroll()
	shot.queue_free()
	for item in hidden_items:
		item.show()
	for layer in hidden_layers:
		layer.show()
	tree.paused = _paused_before_kill
	_hurt_scene_active = false
	ghost_hurt_scene_finished.emit()


func _stage_kill_actor() -> void:
	var source: AnimatedSprite2D = $Player/PlayerVisual/Sprite
	_kill_actor = AnimatedSprite2D.new()
	_kill_actor.name = "PlaqueKillLiniang"
	_kill_actor.sprite_frames = source.sprite_frames
	_kill_actor.animation = &"chase_idle_right"
	_kill_actor.scale = source.scale
	_kill_actor.offset = source.offset
	_player.add_sibling(_kill_actor)
	var x: float = _kill_stand_x()
	_kill_actor.global_position = Vector2(x, get_floor_y_at(x))
	_mother_shadow.stage(_kill_actor)
	_candle.follow(_kill_actor)


func _clear_kill_actor() -> void:
	if is_instance_valid(_kill_actor):
		_candle.follow($Player/PlayerVisual/Sprite)
		_kill_actor.hide()
		_kill_actor.queue_free()
		_kill_actor = null


func _plaque_shadow_grab(boss: Node2D) -> void:
	var waist: Vector2 = _mother_shadow.waist()
	var resting: Vector2 = boss.get_plaque_grip()
	var grab := _real_tween().set_parallel()
	grab.tween_method(_pose_shadow_grab.bind(boss, resting, waist), 0.0,
		KILL_REACH_SECONDS, KILL_REACH_SECONDS)
	grab.tween_callback(_chase_audio.play_shadow_sweep.bind(waist)).set_delay(0.34)
	grab.tween_callback(_chase_audio.play_shadow_grip.bind(waist, false)).set_delay(0.54)
	grab.tween_callback(_chase_audio.play_shadow_grip.bind(waist, true)).set_delay(0.91)
	grab.tween_callback(_chase_audio.play_shadow_grip.bind(waist, true)).set_delay(1.37)
	await grab.finished


func _pose_shadow_grab(t: float, boss: Node2D, resting: Vector2, waist: Vector2) -> void:
	var wrist_ready := smoothstep(0.24, 0.34, t)
	var extension := smoothstep(0.34, 0.54, t)
	var curl := smoothstep(0.54, 0.68, t)
	# 扣住后手钉在 PSD 参考层画的腰上不再拖拽，挣扎全由影子的逐帧动作表现。
	var target := resting.lerp(waist + Vector2(0.0, -5.0 * curl), extension)
	target.y -= 13.0 * wrist_ready * (1.0 - extension)
	boss.pose_plaque_grip(target, 0.23 * wrist_ready + 0.77 * extension, curl)
	var grip: Vector2 = waist.lerp(boss.get_plaque_grip(), curl)
	_mother_shadow.pose_struggle(t, grip)


## 暂停时也走的 tween（演出全程世界是暂停的）。
func _real_tween() -> Tween:
	return create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)


## 家丁身体中心对准匾额中线时，家丁原点的 x。
func _plaque_kill_target_x() -> float:
	return _trap_a.global_position.x - HURT_CAMERA_FOCUS.x * _ghost.get_facing()


func _place_ghost_at(x: float) -> void:
	_ghost.global_position = Vector2(x, get_floor_y_at(x))


## 悬停后加速下落，头顶接触后按匾额的实际位移压低身体。
func _plaque_kill_slam(boss: Node2D) -> float:
	_chase_audio.play_rope(_trap_a.global_position, true)
	_plaque.scripted_jitter = PlaqueVisualScript.TELEGRAPH_JITTER
	var notice := _real_tween()
	notice.tween_interval(0.11)
	notice.tween_property(boss, "plaque_notice", 1.0, 0.19).set_trans(Tween.TRANS_SINE)
	notice.tween_interval(PLAQUE_KILL_HANG_SECONDS - 0.30)
	await notice.finished
	_plaque.scripted_jitter = 0.0
	# 高度都按“离陷阱 A 地面多高”（世界像素）算。
	var facing: float = _ghost.get_facing()
	var ground_y: float = _trap_a.global_position.y
	var origin_h: float = ground_y - _ghost.global_position.y
	var body_top: float = _boss_top_height()
	var squash_y: float = float(boss.get(&"crush_squash_y"))
	var under: float = _plaque.get_bottom_height_at(_ghost.global_position.x + BOSS_HEAD_X * facing)
	var hang: float = _plaque.get_hang_height()
	var h_contact: float = minf(origin_h + body_top - under, hang)
	var h_final: float = maxf(origin_h + body_top * (1.0 - squash_y) - under - PLAQUE_KILL_OVERLAP, 0.0)
	var rest_lift: float = h_final / maxf(hang, 1.0)
	# 自由落体：离地比例 = 1 − u²，u 随时间匀速；落到 rest_lift 时 u = √(1 − rest_lift)。
	var u_end := sqrt(maxf(1.0 - rest_lift, 0.0))
	var fall := _real_tween()
	var hit_played := [false]
	fall.tween_method(func(u: float) -> void:
		var lift := 1.0 - u * u
		_plaque.scripted_lift = lift
		var h := lift * hang
		var crush := clampf((h_contact - h) / maxf(h_contact - h_final, 1.0), 0.0, 1.0)
		boss.set(&"crush", crush)
		boss.set(&"plaque_notice", 1.0 - smoothstep(0.0, 0.25, crush))
		if crush > 0.0 and not hit_played[0]:
			hit_played[0] = true
			_chase_audio.play_impact(_trap_a.global_position, -5.0, 0.89),
		0.0, u_end, PlaqueVisualScript.FALL_SECONDS * u_end)
	await fall.finished
	# 重物留在原位，仅作短促的衰减震动。
	boss.call(&"play_hurt")
	_plaque.scripted_jitter = PlaqueVisualScript.SHUDDER_JITTER
	var hit := _real_tween()
	hit.tween_property(_plaque, "scripted_jitter", 0.0, PlaqueVisualScript.SHUDDER_SECONDS)
	return rest_lift


## 家丁淡去后，匾额失去支撑落地。
func _plaque_kill_finish(boss: Node2D, rest_lift: float) -> void:
	var drop_seconds := PlaqueVisualScript.FALL_SECONDS * sqrt(maxf(rest_lift, 0.0))
	var fin := _real_tween().set_parallel()
	var final_grip: Vector2 = boss.get_plaque_grip()
	fin.tween_method(func(amount: float) -> void:
		boss.pose_plaque_grip(final_grip, 1.0, 1.0)
		_mother_shadow.pose_struggle(KILL_REACH_SECONDS + amount * KILL_DISSOLVE_SECONDS,
			boss.get_plaque_grip())
		boss.set_ink_dissolve(amount)
		_mother_shadow.set_dissolve(amount), 0.0, 1.0, KILL_DISSOLVE_SECONDS)
	fin.tween_property(_plaque, "scripted_lift", 0.0, drop_seconds) \
		.set_delay(maxf(KILL_DISSOLVE_SECONDS - drop_seconds, 0.0)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await fin.finished
	_plaque.scripted_lift = -1.0
	_plaque.scripted_jitter = 0.0
	_ghost.hide()
	_mother_shadow.finish()
	_chase_audio.play_impact(_trap_a.global_position, -8.0, 1.06)


## 家丁头顶离原点多高（世界像素），取身体碰撞多边形的最高点。
func _boss_top_height() -> float:
	var shape := _ghost.get_node_or_null("BodyShape") as CollisionPolygon2D
	if shape == null:
		return 360.0
	var top := 0.0
	for v in shape.polygon:
		top = maxf(top, -v.y)
	return top


## 复位时把演出改过的东西还原：家丁不压扁、匾额回到按相位画。
func _reset_kill_presentation() -> void:
	_clear_kill_actor()
	_mother_shadow.reset()
	var boss: Node2D = _ghost.get_node_or_null("Visual")
	if boss != null and &"crush" in boss:
		boss.set(&"crush", 0.0)
		boss.set(&"plaque_notice", 0.0)
		boss.set_ink_dissolve(0.0)
		boss.clear_plaque_grip()
	if _plaque != null:
		_plaque.scripted_lift = -1.0
		_plaque.scripted_jitter = 0.0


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
	_plaque.slammed.connect(_on_gate_slammed)
	# 匾额 z 1（在人物之前，砸中时盖住人物）。陷阱 A 挪到 Background 前面，这样同为 z 1 的
	# 前景栏杆 / 柱子在树里排在它后面，仍然挡在匾额前。
	move_child(_trap_a, $Background.get_index())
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
	_ambience.visible = false # 色块占位，见 _hide_graybox()
	# 线稿世界：世界之上、UI 之下。
	var line_art := LineArtLayerScript.new()
	line_art.name = "LineArtLayer"
	line_art.layer = _ui_layer.layer
	line_art.ramp_seconds = DREAMGAP_RAMP_SECONDS
	line_art.setup(_player, _art, _trap_b, _plaque, PlaqueVisualScript.PLAQUE_TEX, InkLayout.MAP)
	add_child(line_art)
	move_child(line_art, _ui_layer.get_index())


# --- 收尾：捡碎片离场 -------------------------------------------------------------

func _build_dream_exit() -> void:
	_dream_exit = DreamExitScript.new()
	_dream_exit.name = "DreamExit"
	# 紧跟墙面：画在墙前、栏杆前景和人物之后。
	_wall.add_sibling(_dream_exit)
	_dream_exit.fragment_reached.connect(_on_dream_fragment_reached)
	_fragment_view = LastFragmentViewScene.instantiate()
	add_child(_fragment_view)


## 捡起第四块碎片：锁输入 → 金光扫过空墙、淡去 → 画中画，确认收进梦奁 → 黑屏切关。
func _on_dream_fragment_reached(_body: Node2D) -> void:
	if _phase != Phase.GHOST_DEAD or _is_resetting:
		return
	_is_resetting = true
	_player.lock_input(LOCK_SOURCE)
	_player.velocity = Vector2.ZERO
	_plaque.take_glow_piece()
	await _dream_exit.play_reveal()
	await _collect_last_fragment()
	_faint_and_leave()


## 和前三块一样：画中画看清是箱子的哪一块 → 再按一下收进梦奁。
## Flag 和梦奁在确认时写，离关存档会带上。
func _collect_last_fragment() -> void:
	_fragment_view.open(LID_INSET)
	_dialogue.clear_subtitle()
	_dialogue.show_subtitle(FRAGMENT_TEXT, INF) # 挂到收下为止
	await _fragment_view.collect_requested
	StoryFlagManager.set_flag(FLAG_DREAM_FRAGMENT_TAKEN)
	if not MemoryManager.has_memory(MEMORY_TRUNK_FRAGMENT):
		MemoryManager.unlock_memory(MEMORY_TRUNK_FRAGMENT)
	MemoryManager.set_memory_stage(MEMORY_TRUNK_FRAGMENT, TRUNK_STAGE_DREAM)
	dream_fragment_taken.emit()
	_dialogue.clear_subtitle()
	_dialogue.show_subtitle(FRAGMENT_TAKEN_TEXT, FRAGMENT_TAKEN_SECONDS)
	await _fragment_view.close()
	await get_tree().create_timer(FRAGMENT_TAKEN_SECONDS, true, false, true).timeout


## 收下后停一拍，慢慢黑下去，黑着屏直接切到下一关的开头。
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


func _begin_reset(restart: Restart, flower_hit: bool = false) -> void:
	if _is_resetting:
		return
	_is_resetting = true
	_clear_hit_feedback()
	_do_full_reset(restart, flower_hit)


func _do_full_reset(restart: Restart, flower_hit: bool) -> void:
	var retry_chase := restart == Restart.CHASE_WINDOW
	_chase_audio.hush()
	_player.lock_input(LOCK_SOURCE)
	_player.velocity = Vector2.ZERO
	if flower_hit:
		_player.set_physics_process(false)
		await _flower.play_bloom()
	if _fade != null:
		await _fade.fade_out(FADE_OUT_SECONDS)
	var restart_position := get_default_spawn_position()
	match restart:
		Restart.CHASE_WINDOW:
			restart_position = _chase_start_point()
			_player.face(-1) # 淡入时就面向逃跑方向。
		Restart.TRAP_B:
			restart_position = _stand_point(
				_b_left - TRAP_B_CHECKPOINT_LEAD_SECONDS * _player.move_speed)
		Restart.SPAWN:
			_passed_trap_a = false
	_reset_run_state(restart_position)
	if flower_hit:
		_flower.reset_bloom()
		_player.set_physics_process(true)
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
	elif river_hints_enabled and restart == Restart.TRAP_B \
			and _trap_b_deaths >= TRAP_B_HINT_AFTER_DEATHS \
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
	_ghost.get_node("Visual").set_river_wounded(false)
	_reset_kill_presentation()
	_trap_a.reset_trap()
	_trap_b.reset_trap()
	_counted_hits.clear()
	_victory_claimed = false
	_ghost_hold_x = INF
	_player.set_scripted_direction(0.0)
	_player.unlock_input(VICTORY_LOCK)
	_restore_traps()
	_phase = Phase.TUTORIAL
	_precepts_scroll.reset_pose()
	_return_zoom = 0.0
	_precepts_pillar.self_modulate.a = 1.0
	_art.modulate = _art_tint
	_lantern_flicker.set_active(false, true)
	_flower.restore()
	_lantern_dark = false
	_rope_warning = false
	if _lantern_tween != null:
		_lantern_tween.kill()
	_return_lantern.self_modulate = Color.WHITE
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
	if _lesson_action != &"":
		_end_lesson()
	if _hurt_scene_active:
		get_tree().paused = _paused_before_kill
	# 黑幕中途卸载场景时把锁还掉（LevelBase 进关也会兜底清理）。
	if _is_resetting and _player != null:
		_player.unlock_input(LOCK_SOURCE)
	if _victory_claimed and _player != null:
		_player.unlock_input(VICTORY_LOCK)


func _show(message: String) -> void:
	_event.text = message
	_msg_panel.visible = not message.strip_edges().is_empty()
	print("[LEVEL:hallway_chase] ", message)
