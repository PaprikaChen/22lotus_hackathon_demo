class_name PeriodicHazard
extends Node2D
## 周期性杀伤机关（追逐段的陷阱 A，"时停"面）：一道按固定周期起落的石闸。
##
## 危险性是**相位的二值函数**：周期开头 `safe_duration` 秒闸门抬起（安全），
## 其余时间落下（致命）。杀伤区宽度 > 玩家在安全窗内能走过的距离时，
## 自然状态下无论何时进入都必死；神之力把它**原地冻结**——按下时相位在哪
## 就停在哪（子节点 `DreamAffected` 的 `custom_time_scale = 0.0`，本脚本不做
## 任何特殊处理）：安全窗内冻住才过得去，落下时冻住只是白费能量，所以要
## 看预告拍等窗口。收力后相位从冻结处**继续**起落，刻意不回跳——
## 否则"落闸时松手"等于白捡一次开门。
##
## 命中后果不归它管：玩家命中发 `player_hit`、鬼魂命中发 `ghost_hit`，
## 重置 / 扣血 / 去重全部由编排方（白盒房脚本 / 将来的 StoryDirector）决定。
## 危险段**每帧**扫 overlap（不是只靠 entered 信号）：站在区内等闸落下也算命中。
## 识别约定：玩家 = `body is Player`；鬼魂 = group `&"chase_ghost"` 的 Area2D。

signal player_hit(player: Player)
signal ghost_hit(ghost: Area2D)
## 安全→危险的落闸沿（每周期一次）。编排方拿去做近距离震屏/音效。
signal gate_slammed
## 神之力钉住闸门（非危险 + 激活中）期间，鬼魂进入杀伤区——"开门给自己，
## 也开门给了鬼"。每次进区只发一次，离区后才允许再发。
signal ghost_passed_safely(ghost: Area2D)

## 整周期秒数（安全 + 危险）。
@export_range(0.5, 10.0, 0.05) var cycle_period: float = 2.0
## 周期开头的安全窗口秒数，其余时间致命。必须 < cycle_period。
@export_range(0.1, 5.0, 0.05) var safe_duration: float = 0.5
## 初始相位（秒），复位时也回到这里。
@export var start_offset: float = 0.0
## 落闸前的预告拍时长（安全窗最后这段：闸门抖动 + 警告色）。
@export_range(0.0, 1.0, 0.05) var telegraph_duration: float = 0.25

@export_group("Whitebox Visual")
## 杀伤区（也是闸门视觉）的高度。
@export var zone_height: float = 150.0
## 闸门抬起时离地的高度。
@export var gate_raise_height: float = 360.0

## 可选：危险相位里判"砸中"用的区域（玩家 / 鬼魂命中都看它）。为空时用 KillZone。
## 画面上的东西要花时间落下来时（游廊的匾额），由画面节点给一块跟着画面走的
## 区域，免得"还没碰到就死"。KillZone 仍负责 ghost_passed_safely 的进区检测。
var hit_area: Area2D = null

var _cycle_t: float = 0.0
## stop_fallen() 之后为 true：停用生效前的那几帧也不再动、不再判定。
var _stopped: bool = false
var _zone_width: float = 300.0
var _was_dangerous: bool = false
## 当前在区内的鬼魂（Area2D → true），ghost_passed_safely 的去重依据。
var _ghosts_in_zone: Dictionary = {}

@onready var _dream: DreamAffectedComponent = get_node_or_null("DreamAffected")
@onready var _zone: Area2D = $KillZone
@onready var _zone_shape: CollisionShape2D = $KillZone/CollisionShape2D
@onready var _gate: Polygon2D = $GateVisual

const GATE_COLOR_SAFE := Color(0.55, 0.55, 0.6, 1.0)
const GATE_COLOR_DANGER := Color(0.62, 0.2, 0.2, 1.0)
const GATE_COLOR_WARN := Color(0.78, 0.55, 0.22, 1.0)
## 预告拍的抖动幅度（px）。
const TELEGRAPH_JITTER: float = 3.0
## 闸门视觉的起落速度（px/s）。纯表现：命中判定只看相位，不看这块多边形。
const GATE_VISUAL_SPEED: float = 3600.0


func _ready() -> void:
	_cycle_t = fposmod(start_offset, cycle_period)
	_apply_zone_size()
	_gate.position.y = 0.0 if is_dangerous() else -gate_raise_height
	# 冻结/恢复完全由 DreamAffected 的零时标完成（scaled delta = 0 → 相位和
	# 视觉都原地钉住），这里刻意不接 slow_time_started/ended 做任何相位改写。


func _physics_process(delta: float) -> void:
	if _stopped:
		return
	var scaled := _dream.get_scaled_delta(delta) if _dream != null else delta
	_cycle_t = fposmod(_cycle_t + scaled, cycle_period)
	_update_gate_visual(scaled)
	var dangerous := is_dangerous()
	if dangerous and not _was_dangerous:
		gate_slammed.emit()
	_was_dangerous = dangerous
	_track_ghosts_in_zone(dangerous)
	if not dangerous:
		return
	var hit_zone := hit_area if hit_area != null else _zone
	for body in hit_zone.get_overlapping_bodies():
		if body is Player:
			player_hit.emit(body)
	for area in hit_zone.get_overlapping_areas():
		if area.is_in_group(&"chase_ghost"):
			ghost_hit.emit(area)


# --- 相位 API（编排 / 测试用）----------------------------------------------------

func is_dangerous() -> bool:
	return _cycle_t >= safe_duration


## 落闸前的"咔哒"预告窗口：安全窗的最后 telegraph_duration 秒。
func is_telegraphing() -> bool:
	return not is_dangerous() \
		and _cycle_t >= maxf(safe_duration - telegraph_duration, 0.0)


func set_cycle_time(t: float) -> void:
	_cycle_t = fposmod(t, cycle_period)
	# 手写相位不算"落闸"：对齐沿检测基线，防止下一帧误发 gate_slammed。
	_was_dangerous = is_dangerous()


func get_cycle_time() -> float:
	return _cycle_t


func is_stopped() -> bool:
	return _stopped


func reset_trap() -> void:
	_stopped = false
	set_cycle_time(start_offset)
	_ghosts_in_zone.clear()


## 循环停止：闸（匾额）落到底后不再升起，也不再判定（HALLWAY_CHASE_DESIGN
## 决策 26）。停用要 deferred——调用方常在陷阱自己的物理回调里。
## 恢复：把 process_mode 设回 INHERIT 再 reset_trap()，视觉会按相位自己回位。
func stop_fallen() -> void:
	_stopped = true
	set_deferred("process_mode", Node.PROCESS_MODE_DISABLED)
	_gate.position = Vector2.ZERO
	_gate.color = GATE_COLOR_SAFE


## 杀伤区宽度由编排方按"旅行秒 × 玩家速度"下发，场景里的初始尺寸只是占位。
func set_zone_width(width: float) -> void:
	_zone_width = maxf(width, 10.0)
	if is_node_ready():
		_apply_zone_size()


func get_zone_width() -> float:
	return _zone_width


# --- 内部 ---------------------------------------------------------------------

## 钉闸放鬼检测：每帧维护"谁在区内"，新进入者在（安全 + 神之力激活）时
## 发一次 ghost_passed_safely。危险相位进入的鬼魂走正常 ghost_hit 路径。
func _track_ghosts_in_zone(dangerous: bool) -> void:
	var inside: Dictionary = {}
	for area in _zone.get_overlapping_areas():
		if not area.is_in_group(&"chase_ghost"):
			continue
		inside[area] = true
		if not _ghosts_in_zone.has(area) and not dangerous \
				and WorldTimeManager.is_slow_time_active():
			ghost_passed_safely.emit(area)
	_ghosts_in_zone = inside


func _apply_zone_size() -> void:
	var rect := _zone_shape.shape as RectangleShape2D
	rect.size = Vector2(_zone_width, zone_height)
	_zone_shape.position = Vector2(0.0, -zone_height * 0.5)
	var half := _zone_width * 0.5
	_gate.polygon = PackedVector2Array([
		Vector2(-half, -zone_height), Vector2(half, -zone_height),
		Vector2(half, 0.0), Vector2(-half, 0.0),
	])


## 闸门视觉朝相位决定的目标位置快速移动。用 scaled delta：神之力冻结相位时，
## 画面上的闸也钉在原处，所见即判定。
func _update_gate_visual(scaled_delta: float) -> void:
	var target_y := 0.0 if is_dangerous() else -gate_raise_height
	_gate.position.y = move_toward(_gate.position.y, target_y, GATE_VISUAL_SPEED * scaled_delta)
	if is_dangerous():
		_gate.color = GATE_COLOR_DANGER
		_gate.position.x = 0.0
	elif is_telegraphing() and scaled_delta > 0.0:
		# 落闸前的"咔哒"拍：抖动 + 警告色。冻结期间（scaled=0）不抖——
		# 被钉住的闸就该纹丝不动。
		_gate.color = GATE_COLOR_WARN
		_gate.position.x = randf_range(-TELEGRAPH_JITTER, TELEGRAPH_JITTER)
	else:
		_gate.color = GATE_COLOR_SAFE
		_gate.position.x = 0.0
