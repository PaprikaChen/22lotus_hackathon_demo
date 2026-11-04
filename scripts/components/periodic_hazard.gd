class_name PeriodicHazard
extends Node2D
## 周期性杀伤机关（追逐段的陷阱 A，"时停"面）：一道按固定周期起落的石闸。
##
## 危险性是**相位的二值函数**：周期开头 `safe_duration` 秒闸门抬起（安全），
## 其余时间落下（致命）。杀伤区宽度 > 玩家在安全窗内能走过的距离时，
## 自然状态下无论何时进入都必死；神之力把闸"钉住"（子节点 `DreamAffected`
## 的 `custom_time_scale = 0.0`，激活时相位完全冻结）才开得出通过窗口。
##
## 命中后果不归它管：玩家命中发 `player_hit`、鬼魂命中发 `ghost_hit`，
## 重置 / 扣血 / 去重全部由编排方（白盒房脚本 / 将来的 StoryDirector）决定。
## 危险段**每帧**扫 overlap（不是只靠 entered 信号）：站在区内等闸落下也算命中。
## 识别约定：玩家 = `body is Player`；鬼魂 = group `&"chase_ghost"` 的 Area2D。

signal player_hit(player: Player)
signal ghost_hit(ghost: Area2D)

## 整周期秒数（安全 + 危险）。
@export_range(0.5, 10.0, 0.05) var cycle_period: float = 2.0
## 周期开头的安全窗口秒数，其余时间致命。必须 < cycle_period。
@export_range(0.1, 5.0, 0.05) var safe_duration: float = 0.5
## 初始相位（秒），复位时也回到这里。
@export var start_offset: float = 0.0

@export_group("Whitebox Visual")
## 杀伤区（也是闸门视觉）的高度。
@export var zone_height: float = 150.0
## 闸门抬起时离地的高度。
@export var gate_raise_height: float = 360.0

var _cycle_t: float = 0.0
var _zone_width: float = 300.0

@onready var _dream: DreamAffectedComponent = get_node_or_null("DreamAffected")
@onready var _zone: Area2D = $KillZone
@onready var _zone_shape: CollisionShape2D = $KillZone/CollisionShape2D
@onready var _gate: Polygon2D = $GateVisual

const GATE_COLOR_SAFE := Color(0.55, 0.55, 0.6, 1.0)
const GATE_COLOR_DANGER := Color(0.62, 0.2, 0.2, 1.0)
## 闸门视觉的起落速度（px/s）。纯表现：命中判定只看相位，不看这块多边形。
const GATE_VISUAL_SPEED: float = 3600.0


func _ready() -> void:
	_cycle_t = fposmod(start_offset, cycle_period)
	_apply_zone_size()
	_gate.position.y = 0.0 if is_dangerous() else -gate_raise_height


func _physics_process(delta: float) -> void:
	var scaled := _dream.get_scaled_delta(delta) if _dream != null else delta
	_cycle_t = fposmod(_cycle_t + scaled, cycle_period)
	_update_gate_visual(scaled)
	if not is_dangerous():
		return
	for body in _zone.get_overlapping_bodies():
		if body is Player:
			player_hit.emit(body)
	for area in _zone.get_overlapping_areas():
		if area.is_in_group(&"chase_ghost"):
			ghost_hit.emit(area)


# --- 相位 API（编排 / 测试用）----------------------------------------------------

func is_dangerous() -> bool:
	return _cycle_t >= safe_duration


func set_cycle_time(t: float) -> void:
	_cycle_t = fposmod(t, cycle_period)


func get_cycle_time() -> float:
	return _cycle_t


func reset_trap() -> void:
	set_cycle_time(start_offset)


## 杀伤区宽度由编排方按"旅行秒 × 玩家速度"下发，场景里的初始尺寸只是占位。
func set_zone_width(width: float) -> void:
	_zone_width = maxf(width, 10.0)
	if is_node_ready():
		_apply_zone_size()


func get_zone_width() -> float:
	return _zone_width


# --- 内部 ---------------------------------------------------------------------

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
	_gate.color = GATE_COLOR_DANGER if is_dangerous() else GATE_COLOR_SAFE
