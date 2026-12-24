extends Node2D
## 一只会凭空出现、会被点燃的香炉（未点燃 / 点燃 / 烟雾横条，默认借 c01 香炉的素材）。
## 纯表现：不接输入、不写剧情状态；什么时候出现、什么时候点燃由 StoryDirector 调。
##
##     art.set_state(shown, lit)   # 读档恢复：静默摆到终态
##     await art.flash_in()        # 闪几下后定住
##     await art.light()           # 换成点燃的样子、炉口亮起、烟从头升起；升起后返回
##
## 坐标约定：本节点放在香炉左上角，scale 设成关卡美术倍率（0.6），子节点用 PSD 像素，
## 烟雾相对香炉的偏移照 c01 的 PSD（courtyard_01_ambient.json）。
##
## c01 的香炉是彩色的（蓝底红纹），放进黑白的屋里会跳出来：炉身两张图套
## `prop_grade.gdshader` 去色、压对比、乘纸色（Grade 组），只把点燃那根香头的
## 红火星原样留着（`ember_keep_rect`），再在香头挂一盏会微微跳动的小暖光（Ember Tip 组）。
## 烟本来就是灰白的，不调。
##
## 换成本来就是黑白的香炉（interior_01 用的「妈妈房内」PSD 里那只）：关掉 grade_enabled，两张图可以
## 填同一张（点燃时炉身不换图），画里没有红火星就用 `tip_dot_radius` 在香头补一粒。
## 不挂全局类名：新 class_name 对 headless 运行不可见（见 AGENTS.md）。

const STRIP_ANIMATION := preload("res://scripts/components/strip_animation.gd")
const GRADE_SHADER := preload("res://assets/shaders/prop_grade.gdshader")

@export var unlit_texture: Texture2D = preload("res://assets/art/sprites/ambient/courtyard_01/censer_unlit.png")
@export var lit_texture: Texture2D = preload("res://assets/art/sprites/ambient/courtyard_01/censer_lit.png")
@export var smoke_texture: Texture2D = preload("res://assets/art/sprites/ambient/courtyard_01/censer_smoke.png")
@export_range(1, 32) var smoke_frames: int = 7
## 烟雾横条左上角相对香炉左上角（PSD 像素）：c01 里烟 (7401,446)、香炉 (7439,793)。
@export var smoke_offset: Vector2 = Vector2(-38.0, -347.0)
## 烟先升起（0 → loop_from_frame-1）再在后几帧循环。
@export_range(0.1, 30.0, 0.1, "suffix:fps") var smoke_fps: float = 2.0
@export_range(0, 32) var smoke_loop_from_frame: int = 4

@export_group("Ember")
## 点燃后炉口的一点暖光（屋里有 CanvasModulate 压暗，不加光看不出点着了）。
@export var ember_offset: Vector2 = Vector2(73.0, 30.0)
@export var ember_color: Color = Color(1.0, 0.72, 0.42, 1.0)
@export_range(0.0, 4.0, 0.05) var ember_energy: float = 0.9
## 光圈半径（世界像素）。
@export_range(10.0, 400.0, 1.0, "suffix:px") var ember_radius: float = 90.0

@export_group("Grade")
## 关掉 = 用原图的颜色（c01 原样）。
@export var grade_enabled: bool = true
@export_range(0.0, 1.0, 0.01) var grade_saturation: float = 0.08
@export_range(0.0, 1.5, 0.01) var grade_contrast: float = 0.78
@export_range(0.0, 2.0, 0.01) var grade_brightness: float = 0.82
@export var grade_tint: Color = Color(0.9, 0.87, 0.81, 1.0)
## 点燃图里香头红火星所在的方块（贴图像素），这块不调色。
@export var ember_keep_rect: Rect2 = Rect2(70.0, 12.0, 11.0, 9.0)

@export_group("Ember Tip")
## 香头火星的位置（PSD 像素，点燃图里那粒红点的中心）。
@export var tip_offset: Vector2 = Vector2(75.0, 16.5)
@export var tip_color: Color = Color(1.0, 0.45, 0.2, 1.0)
@export_range(0.0, 8.0, 0.05) var tip_energy: float = 2.2
## 小光圈半径（世界像素）：只照亮香头一圈，像火星自己在发光。
@export_range(2.0, 80.0, 0.5, "suffix:px") var tip_radius: float = 9.0
## 在香头画一粒火星，半径用 PSD 像素。0 = 不画（点燃图里已经画了红点的不用）。
@export_range(0.0, 20.0, 0.5) var tip_dot_radius: float = 0.0
## 火星明暗跳动的幅度（0 = 不跳）和快慢。炉口那盏大光跟着跳一半。
@export_range(0.0, 1.0, 0.01) var flicker_amount: float = 0.35
@export_range(0.1, 10.0, 0.1) var flicker_speed: float = 2.4

@export_group("Timing")
@export_range(0, 6) var flash_count: int = 2
@export_range(0.01, 1.0, 0.01, "suffix:s") var flash_on_seconds: float = 0.07
@export_range(0.01, 1.0, 0.01, "suffix:s") var flash_off_seconds: float = 0.12
## 闪完之后从半透明定住到全显的用时。
@export_range(0.0, 3.0, 0.05, "suffix:s") var settle_seconds: float = 0.5
## 未点燃 → 点燃 的交叉淡化用时。
@export_range(0.0, 3.0, 0.05, "suffix:s") var light_seconds: float = 0.5
## 点燃之后等烟升起来多久，`light()` 才返回。
@export_range(0.0, 10.0, 0.1, "suffix:s") var rise_seconds: float = 1.8

var _unlit: Sprite2D = null
var _lit: Sprite2D = null
var _smoke: Sprite2D = null
var _ember: PointLight2D = null
var _tip: PointLight2D = null
var _tip_dot: Sprite2D = null
var _shown: bool = false
var _is_lit: bool = false
## 点燃程度 0..1：点燃时由 Tween 推上去，两盏光的亮度 = 这个 × 跳动。
var _glow: float = 0.0
var _flicker_time: float = 0.0


func _ready() -> void:
	_build()
	set_state(false, false)


func is_shown() -> bool:
	return _shown


func is_lit() -> bool:
	return _is_lit


func is_smoking() -> bool:
	return _smoke.get(&"playing")


func is_graded() -> bool:
	return _unlit.material is ShaderMaterial


func _process(delta: float) -> void:
	if not _is_lit:
		return
	_flicker_time += delta * flicker_speed
	# 两个不成整数比的正弦叠一起，跳得不规律但很软，不会一闪一闪。
	var wave := 0.6 * sin(_flicker_time * 2.3) + 0.4 * sin(_flicker_time * 5.1 + 1.7)
	var flicker := 1.0 + flicker_amount * wave
	_tip.energy = tip_energy * _glow * flicker
	_set_tip_dot(_glow * minf(flicker, 1.0))
	_ember.energy = ember_energy * _glow * (1.0 + 0.5 * flicker_amount * wave)


## 静默摆到终态（读档恢复用）：点着的就直接是烟在循环的样子。
func set_state(shown: bool, lit: bool) -> void:
	_shown = shown
	_is_lit = lit and shown
	visible = shown
	modulate.a = 1.0
	_unlit.modulate.a = 0.0 if _is_lit and not _is_same_body() else 1.0
	_lit.modulate.a = 1.0 if _is_lit else 0.0
	_glow = 1.0 if _is_lit else 0.0
	_ember.energy = ember_energy if _is_lit else 0.0
	_ember.enabled = _is_lit
	_tip.energy = tip_energy if _is_lit else 0.0
	_tip.enabled = _is_lit
	_set_tip_dot(_glow)
	if _is_lit:
		_smoke.call(&"restart")
		# 跳过升起段，直接进循环。
		_smoke.set(&"_elapsed", float(smoke_loop_from_frame))
	else:
		_smoke.set(&"playing", false)


## 凭空闪现：亮灭几下，再从半透明定住。已经在了就什么都不做。
func flash_in() -> void:
	if _shown:
		return
	set_state(true, false)
	for i in flash_count:
		modulate.a = 1.0
		await get_tree().create_timer(flash_on_seconds).timeout
		modulate.a = 0.0
		await get_tree().create_timer(flash_off_seconds).timeout
		if not is_inside_tree():
			return
	modulate.a = 0.35
	if settle_seconds > 0.0:
		var tween := create_tween()
		tween.tween_property(self, ^"modulate:a", 1.0, settle_seconds).set_trans(Tween.TRANS_SINE)
		await tween.finished
	modulate.a = 1.0


## 点燃：换图、炉口亮起、烟从头升起；等烟升起来再返回。已经点着就直接返回。
func light() -> void:
	if _is_lit:
		return
	if not _shown:
		set_state(true, false)
	_is_lit = true
	_ember.enabled = true
	_tip.enabled = true
	_smoke.call(&"restart")
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_lit, ^"modulate:a", 1.0, maxf(light_seconds, 0.01))
	# 两张图是同一张时炉身不淡出：交叉淡化到一半会透出后面的墙。
	if not _is_same_body():
		tween.tween_property(_unlit, ^"modulate:a", 0.0, maxf(light_seconds, 0.01))
	tween.tween_property(self, ^"_glow", 1.0, maxf(light_seconds, 0.01))
	if rise_seconds > 0.0:
		await get_tree().create_timer(rise_seconds).timeout


# --- 内部 ----------------------------------------------------------------------

func _is_same_body() -> bool:
	return unlit_texture == lit_texture


func _set_tip_dot(alpha: float) -> void:
	if _tip_dot != null:
		_tip_dot.modulate.a = alpha


func _build() -> void:
	_unlit = _make_sprite("Unlit", unlit_texture)
	_lit = _make_sprite("Lit", lit_texture)
	if grade_enabled:
		# 两张图同尺寸、同位置，共用一份材质即可（keep_rect 在未点燃图里是空的）。
		var grade := ShaderMaterial.new()
		grade.shader = GRADE_SHADER
		grade.set_shader_parameter(&"saturation", grade_saturation)
		grade.set_shader_parameter(&"contrast", grade_contrast)
		grade.set_shader_parameter(&"brightness", grade_brightness)
		grade.set_shader_parameter(&"tint", grade_tint)
		grade.set_shader_parameter(&"keep_rect", Vector4(ember_keep_rect.position.x,
			ember_keep_rect.position.y, ember_keep_rect.size.x, ember_keep_rect.size.y))
		_unlit.material = grade
		_lit.material = grade
	_smoke = Sprite2D.new()
	_smoke.name = "Smoke"
	_smoke.centered = false
	_smoke.texture = smoke_texture
	_smoke.hframes = smoke_frames
	_smoke.position = smoke_offset
	_smoke.set_script(STRIP_ANIMATION)
	_smoke.set(&"fps", smoke_fps)
	_smoke.set(&"loop_from_frame", smoke_loop_from_frame)
	_smoke.set(&"hide_when_stopped", true)
	_smoke.set(&"playing", false)
	add_child(_smoke)
	_ember = PointLight2D.new()
	_ember.name = "EmberLight"
	_ember.position = ember_offset
	_ember.color = ember_color
	_ember.texture = _make_glow_texture()
	# 光的贴图 128 px 宽；节点被 0.6 缩放过，这里换算回世界半径。
	_ember.texture_scale = ember_radius * 2.0 / 128.0 / maxf(absf(global_scale.x), 0.001)
	add_child(_ember)
	_tip = PointLight2D.new()
	_tip.name = "EmberTip"
	_tip.position = tip_offset
	_tip.color = tip_color
	_tip.texture = _ember.texture
	_tip.texture_scale = tip_radius * 2.0 / 128.0 / maxf(absf(global_scale.x), 0.001)
	add_child(_tip)
	if tip_dot_radius > 0.0:
		_tip_dot = Sprite2D.new()
		_tip_dot.name = "TipDot"
		_tip_dot.position = tip_offset
		_tip_dot.texture = _ember.texture
		_tip_dot.scale = Vector2.ONE * (tip_dot_radius * 2.0 / 128.0)
		_tip_dot.self_modulate = tip_color
		# 火星自己发光：不受屋里 CanvasModulate 压暗。
		var glow := CanvasItemMaterial.new()
		glow.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_tip_dot.material = glow
		add_child(_tip_dot)


func _make_sprite(node_name: String, texture: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = node_name
	sprite.centered = false
	sprite.texture = texture
	add_child(sprite)
	return sprite


func _make_glow_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture
