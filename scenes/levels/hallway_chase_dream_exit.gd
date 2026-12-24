extends Node2D
## 游廊追逐关的收尾（HALLWAY_CHASE_DESIGN 决策 28）：家丁死后，落地的匾额下
## 出现一块发光的箱子碎片。玩家走到即触发 `fragment_reached`；关卡锁输入后
## 调 `play_reveal()`：碎片的金光擦过空墙，然后淡去。
## 之后的画中画、梦奁、黑屏、切关都归关卡。
##
## 只管画面和触发，不写 Flag、不碰梦奁。挂在 Background 下（画在墙前、人后），
## 节点全部运行时生成。碎片本身是匾额碎块中的一块（2026-12-15 用户定），由
## 匾额画面画；这里只画它的光晕（use_external_fragment() 后自带的金色占位块隐藏）。

signal fragment_reached(player: Node2D)

## 家丁死后过多久碎片才浮现（秒）：先让家丁消散这一拍演完。
const APPEAR_DELAY_SECONDS: float = 1.0
const APPEAR_FADE_SECONDS: float = 0.6
const LIGHT_UP_SECONDS: float = 0.35
const LIGHT_HOLD_SECONDS: float = 0.35
const FADE_AWAY_SECONDS: float = 0.45
const FRAGMENT_COLOR := Color(0.95, 0.75, 0.3, 1.0)
const LIGHT_COLOR := Color(1.0, 0.82, 0.45, 0.85)
## 触发区（以碎片为底边中点）。
const TRIGGER_SIZE := Vector2(90.0, 300.0)

var _fragment: Node2D = null
var _glow: Sprite2D = null
var _light: Sprite2D = null
var _trigger: Area2D = null
var _trigger_shape: CollisionShape2D = null
var _tween: Tween = null
var _pulse_t: float = 0.0
var _armed: bool = false
var _board: Polygon2D = null


func _ready() -> void:
	_build()
	reset()


func _process(delta: float) -> void:
	if not _fragment.visible:
		return
	_pulse_t += delta
	_glow.modulate.a = 0.55 + 0.25 * sin(_pulse_t * 3.0)


## 在 fragment_pos（地面上的点）放碎片。
## 可能在物理回调里被调用：触发区的开关一律 deferred。
func place(fragment_pos: Vector2) -> void:
	_kill_tween()
	_fragment.position = fragment_pos
	_light.position = fragment_pos - Vector2(20.0, 78.0)
	_trigger.position = fragment_pos
	_fragment.modulate.a = 0.0
	_fragment.visible = true
	_tween = create_tween()
	_tween.tween_interval(APPEAR_DELAY_SECONDS)
	_tween.tween_property(_fragment, "modulate:a", 1.0, APPEAR_FADE_SECONDS)
	_tween.tween_callback(_arm)


func play_reveal() -> void:
	_armed = false
	_trigger_shape.set_deferred("disabled", true)
	_kill_tween()
	_light.visible = true
	_light.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(_light, "modulate:a", 1.0, LIGHT_UP_SECONDS)
	_tween.parallel().tween_property(_light, "position", _light.position - Vector2(76, 24), LIGHT_UP_SECONDS + LIGHT_HOLD_SECONDS)
	_tween.tween_property(_light, "modulate:a", 0.0, FADE_AWAY_SECONDS)
	_tween.parallel().tween_property(_fragment, "modulate:a", 0.0, FADE_AWAY_SECONDS)
	await _tween.finished


## 碎片由别处画（匾额碎块），这里只留光晕、金光、影子和触发区。
func use_external_fragment() -> void:
	_board.visible = false


## 碎片当前的亮度 0..1（浮现淡入、捡起后淡出），给画碎片的那边用。
func get_fragment_alpha() -> float:
	return _fragment.modulate.a if _fragment.visible else 0.0


func reset() -> void:
	_kill_tween()
	_armed = false
	_fragment.visible = false
	_light.visible = false
	_trigger_shape.set_deferred("disabled", true)


func is_fragment_visible() -> bool:
	return _fragment.visible and _fragment.modulate.a > 0.0


func is_armed() -> bool:
	return _armed


func get_fragment_position() -> Vector2:
	return _fragment.global_position


func is_light_showing() -> bool:
	return _light.visible and _light.modulate.a > 0.0


# --- 内部 ---------------------------------------------------------------------

func _arm() -> void:
	_armed = true
	_trigger_shape.set_deferred("disabled", false)


func _on_body_entered(body: Node2D) -> void:
	if _armed and body is Player:
		_armed = false
		fragment_reached.emit(body)


func _kill_tween() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null


func _build() -> void:
	var glow_tex := GradientTexture2D.new()
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	glow_tex.gradient = grad
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.5)
	glow_tex.fill_to = Vector2(0.5, 0.0)
	glow_tex.width = 128
	glow_tex.height = 128
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_light = Sprite2D.new()
	_light.name = "GoldLight"
	_light.texture = glow_tex
	_light.material = additive
	_light.modulate = LIGHT_COLOR
	_light.scale = Vector2(4.2, 3.6)
	add_child(_light)

	_fragment = Node2D.new()
	_fragment.name = "Fragment"
	add_child(_fragment)
	_glow = Sprite2D.new()
	_glow.texture = glow_tex
	_glow.material = additive
	_glow.self_modulate = LIGHT_COLOR
	_glow.scale = Vector2(1.1, 0.8)
	_glow.position = Vector2(0, -24)
	_fragment.add_child(_glow)
	_board = Polygon2D.new()
	_board.color = FRAGMENT_COLOR
	_board.polygon = PackedVector2Array([Vector2(-26, -10), Vector2(22, -15), Vector2(26, 0), Vector2(-24, 0)])
	_fragment.add_child(_board)

	_trigger = Area2D.new()
	_trigger.name = "Trigger"
	_trigger.monitorable = false
	_trigger_shape = CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = TRIGGER_SIZE
	_trigger_shape.shape = rect
	_trigger_shape.position = Vector2(0, -TRIGGER_SIZE.y * 0.5)
	_trigger.add_child(_trigger_shape)
	add_child(_trigger)
	_trigger.body_entered.connect(_on_body_entered)
