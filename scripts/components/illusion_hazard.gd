class_name IllusionHazard
extends Area2D
## 幻象杀伤区（追逐段的陷阱 B，"看破虚妄"面）：平时伪装成一段无害的地面，
## 踩上去致命；神之力激活期间显形（露出真身），**对玩家**暂时无害。
##
## 显形驱动：子节点 `DreamAffected`（VISUAL_REVEAL，`auto_apply_reveal = false`
## ——auto 会在 _ready 隐藏整个父节点，这里要的是"换一张脸"不是"整体隐身"），
## 本脚本监听 `reveal_changed` 切换伪装/真身两套视觉与对玩家的杀伤开关。
## 注意组件 _ready 先于本节点执行，初始事件接不到：初始状态在本节点
## _ready 里直接向 WorldTimeManager 查询。
##
## 对鬼魂（group `&"chase_ghost"` 的 Area2D）**恒杀伤**，与显形无关——
## 看破虚妄保护的是人，真身的危害物理上一直在，鬼魂径直撞上去。
## 命中后果（重置 / 扣血 / 去重）归编排方，这里只发信号；危险时**每帧**扫
## overlap，玩家站在区内幻象合拢（DreamGap 到期）也算命中。
## 不开关碰撞（monitoring 常开）：鬼魂通道要一直活着，杀伤与否在回调里判断。

signal player_hit(player: Player)
signal ghost_hit(ghost: Area2D)

@export_group("Whitebox Visual")
## 杀伤区高度（真身尖刺的判定高度）。
@export var zone_height: float = 150.0
## 真身尖刺的视觉高度。
@export var spike_height: float = 46.0
## 伪装盖的"违和感"动态：轻微呼吸 + 偶发闪变。看破应当是洞察——
## 给仔细观察的玩家一个不靠撞死也能发现的提示。
@export var uncanny_flicker: bool = true

var _revealed: bool = false
var _zone_width: float = 300.0
var _uncanny_t: float = 0.0

@onready var _dream: DreamAffectedComponent = get_node_or_null("DreamAffected")
@onready var _shape: CollisionShape2D = $CollisionShape2D
@onready var _disguise: Polygon2D = $DisguiseVisual
@onready var _true_form: Polygon2D = $TrueFormVisual


func _ready() -> void:
	_revealed = WorldTimeManager.is_slow_time_active()
	if _dream != null:
		_dream.reveal_changed.connect(_on_reveal_changed)
	_apply_zone_size()
	_apply_visuals()


func _physics_process(delta: float) -> void:
	if not _revealed:
		_update_uncanny(delta)
		for body in get_overlapping_bodies():
			if body is Player:
				player_hit.emit(body)
	for area in get_overlapping_areas():
		if area.is_in_group(&"chase_ghost"):
			ghost_hit.emit(area)


# --- 状态 API（编排 / 测试用）----------------------------------------------------

func is_revealed() -> bool:
	return _revealed


func is_lethal_to_player() -> bool:
	return not _revealed


## 黑幕全复位时由编排方调用：把表现重新对齐当前显形状态
## （复位前编排方应已调 WorldTimeManager.reset_state()，此时必然未显形）。
func reset_trap() -> void:
	_revealed = WorldTimeManager.is_slow_time_active()
	_apply_visuals()


## 杀伤区宽度由编排方按"旅行秒 × 玩家速度"下发。
func set_zone_width(width: float) -> void:
	_zone_width = maxf(width, 10.0)
	if is_node_ready():
		_apply_zone_size()


func get_zone_width() -> float:
	return _zone_width


# --- 内部 ---------------------------------------------------------------------

func _on_reveal_changed(revealed: bool) -> void:
	_revealed = revealed
	_apply_visuals()


func _apply_visuals() -> void:
	_disguise.visible = not _revealed
	_true_form.visible = _revealed
	_disguise.modulate = Color.WHITE


## 伪装盖的违和感：缓慢呼吸（alpha 微波动）+ 每隔几秒一次短促闪变。
## 用真实 delta：伪装态只在神之力未激活时存在，减速与否无关紧要。
func _update_uncanny(delta: float) -> void:
	if not uncanny_flicker:
		return
	_uncanny_t += delta
	var breath := 0.92 + 0.08 * sin(_uncanny_t * 2.1)
	# 每 ~3.7s 一次 0.12s 的闪变（相位取模，无需额外计时器）。
	if fmod(_uncanny_t, 3.7) < 0.12:
		breath = 0.72
	_disguise.modulate.a = breath


func _apply_zone_size() -> void:
	var rect := _shape.shape as RectangleShape2D
	rect.size = Vector2(_zone_width, zone_height)
	_shape.position = Vector2(0.0, -zone_height * 0.5)
	var half := _zone_width * 0.5
	# 伪装：一块盖板。颜色刻意与正常地面"差一点点"——看破应当是洞察，
	# 细微的违和感是给观察者的提示（正式美术阶段再换贴图表达）。
	_disguise.polygon = PackedVector2Array([
		Vector2(-half, -18.0), Vector2(half, -18.0),
		Vector2(half, 0.0), Vector2(-half, 0.0),
	])
	# 真身：一排锯齿尖刺。
	var teeth := maxi(3, int(_zone_width / 60.0))
	var step := _zone_width / float(teeth)
	var points := PackedVector2Array()
	points.append(Vector2(-half, 0.0))
	for i in teeth:
		points.append(Vector2(-half + step * (float(i) + 0.5), -spike_height))
		points.append(Vector2(-half + step * float(i + 1), 0.0))
	_true_form.polygon = points
