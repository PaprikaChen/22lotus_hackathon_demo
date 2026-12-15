extends Node2D
## 游廊追逐关的收尾（HALLWAY_CHASE_DESIGN 决策 28）：家丁死后，落地的匾额下
## 出现一块发光的箱子碎片。玩家走到即触发 `fragment_reached`；关卡锁输入后
## 调 `play_reveal()`：碎片的金光照到墙上，照出母亲的影子约 1 秒，然后淡去。
## 之后的黑屏、梦奁、切关都归关卡。
##
## 只管画面和触发，不写 Flag、不碰梦奁。挂在 Background 下（画在墙前、人后），
## 节点全部运行时生成。碎片本身是匾额碎块中的一块（2026-12-15 用户定），由
## 匾额画面画；这里只画它的光晕（use_external_fragment() 后自带的金色占位块隐藏）。
## 外观是灰盒：影子是一块深色的女人
## 剪影（发髻、长裙，和丽娘不一样），终稿归用户；正式的影子会复用第 0 步的
## 墙面影子层。

signal fragment_reached(player: Node2D)

## 家丁死后过多久碎片才浮现（秒）：先让家丁消散这一拍演完。
const APPEAR_DELAY_SECONDS: float = 1.0
const APPEAR_FADE_SECONDS: float = 0.6
## 金光亮起 → 影子显出 → 停留 → 一起淡去（秒）。停留约 1 秒是用户定的。
const LIGHT_UP_SECONDS: float = 0.35
const SHADOW_IN_SECONDS: float = 0.25
const SHADOW_HOLD_SECONDS: float = 1.0
const FADE_AWAY_SECONDS: float = 0.7
## 影子在碎片右侧多远、多高（px）。
const SHADOW_OFFSET_X: float = 150.0
const SHADOW_HEIGHT: float = 240.0
const SHADOW_ALPHA: float = 0.55
const FRAGMENT_COLOR := Color(0.95, 0.75, 0.3, 1.0)
const LIGHT_COLOR := Color(1.0, 0.82, 0.45, 0.85)
const SHADOW_COLOR := Color(0.16, 0.12, 0.12, 1.0)
## 触发区（以碎片为底边中点）。
const TRIGGER_SIZE := Vector2(90.0, 300.0)

var _fragment: Node2D = null
var _glow: Sprite2D = null
var _light: Sprite2D = null
var _shadow: Polygon2D = null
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


## 在 fragment_pos（地面上的点）放碎片；shadow_floor_y 是影子脚下的地面高度。
## 可能在物理回调里被调用：触发区的开关一律 deferred。
func place(fragment_pos: Vector2, shadow_floor_y: float) -> void:
	_kill_tween()
	_fragment.position = fragment_pos
	_light.position = fragment_pos + Vector2(SHADOW_OFFSET_X * 0.5, -SHADOW_HEIGHT * 0.45)
	_shadow.position = Vector2(fragment_pos.x + SHADOW_OFFSET_X, shadow_floor_y)
	_trigger.position = fragment_pos
	_fragment.modulate.a = 0.0
	_fragment.visible = true
	_tween = create_tween()
	_tween.tween_interval(APPEAR_DELAY_SECONDS)
	_tween.tween_property(_fragment, "modulate:a", 1.0, APPEAR_FADE_SECONDS)
	_tween.tween_callback(_arm)


## 金光照出母亲的影子约 1 秒，然后金光、影子、碎片一起淡去。await 它。
func play_reveal() -> void:
	_armed = false
	_trigger_shape.set_deferred("disabled", true)
	_kill_tween()
	_light.visible = true
	_light.modulate.a = 0.0
	_shadow.visible = true
	_shadow.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(_light, "modulate:a", 1.0, LIGHT_UP_SECONDS)
	_tween.tween_property(_shadow, "modulate:a", SHADOW_ALPHA, SHADOW_IN_SECONDS)
	_tween.tween_interval(SHADOW_HOLD_SECONDS)
	_tween.tween_property(_shadow, "modulate:a", 0.0, FADE_AWAY_SECONDS)
	_tween.parallel().tween_property(_light, "modulate:a", 0.0, FADE_AWAY_SECONDS)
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
	_shadow.visible = false
	_trigger_shape.set_deferred("disabled", true)


func is_fragment_visible() -> bool:
	return _fragment.visible and _fragment.modulate.a > 0.0


func is_armed() -> bool:
	return _armed


func get_fragment_position() -> Vector2:
	return _fragment.global_position


func is_shadow_showing() -> bool:
	return _shadow.visible and _shadow.modulate.a > 0.0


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

	# 影子画在最底下（墙上），金光盖在影子上，碎片最上。
	_shadow = Polygon2D.new()
	_shadow.name = "MotherShadow"
	_shadow.color = SHADOW_COLOR
	_shadow.polygon = _mother_silhouette(SHADOW_HEIGHT)
	add_child(_shadow)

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


## 灰盒女人剪影（原点 = 脚底中点）：发髻、窄肩、拖地长裙。
func _mother_silhouette(h: float) -> PackedVector2Array:
	var pts := [
		Vector2(0.00, -1.00), Vector2(0.07, -0.98), Vector2(0.09, -0.93), # 发髻
		Vector2(0.07, -0.88), Vector2(0.06, -0.80), Vector2(0.04, -0.77), # 后脑、脖子
		Vector2(0.12, -0.73), Vector2(0.15, -0.55), Vector2(0.20, -0.20), # 肩、袖
		Vector2(0.26, 0.00), Vector2(-0.24, 0.00),                         # 裙摆
		Vector2(-0.18, -0.25), Vector2(-0.13, -0.55), Vector2(-0.11, -0.73),
		Vector2(-0.04, -0.77), Vector2(-0.07, -0.82), Vector2(-0.07, -0.90),
		Vector2(-0.04, -0.97),
	]
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(p * h)
	return out
