extends ColorRect
## 游廊河段的天空与整体色调（2026-12-18 用户定，最终先 C 后 B）：遇到家丁之前用 C「胭脂雾」，
## 家丁从窗户里冒出来之后渐变到 B「青绿梦境」，之后一直是 B（被抓重开也不回 C）。
##
## 一处管齐整幅画面的颜色：天空（本节点的 hallway_sky 材质）、几层河雾的明暗色、
## 远景空气透视的雾色、顶上黑色压暗图的浓淡。每层的原始颜色在 _ready 记下，
## 按配色往天空的地平线 / 低空色上靠，两套之间用 _blend 插值。

const MOOD_CALM := 0 ## C 胭脂雾
const MOOD_DREAD := 1 ## B 青绿梦境

## 每套：天空四段色、光晕、云、地平线雾；雾层往 horizon / lower 靠；压暗图浓淡。
const PALETTES: Array[Dictionary] = [
	{
		"color_top": Color(0.24, 0.18, 0.30), "color_upper": Color(0.48, 0.32, 0.46),
		"color_lower": Color(0.80, 0.56, 0.60), "color_horizon": Color(0.96, 0.82, 0.76),
		"glow_color": Color(1.0, 0.80, 0.76), "glow_strength": 0.35,
		"cloud_light": Color(0.98, 0.86, 0.86), "cloud_shadow": Color(0.50, 0.36, 0.50),
		"horizon_mist": Color(0.90, 0.80, 0.80), "darken": 0.5,
	},
	{
		"color_top": Color(0.16, 0.24, 0.30), "color_upper": Color(0.28, 0.42, 0.46),
		"color_lower": Color(0.56, 0.68, 0.64), "color_horizon": Color(0.84, 0.88, 0.80),
		"glow_color": Color(0.95, 0.96, 0.84), "glow_strength": 0.3,
		"cloud_light": Color(0.90, 0.94, 0.90), "cloud_shadow": Color(0.36, 0.48, 0.52),
		"horizon_mist": Color(0.80, 0.86, 0.82), "darken": 0.5,
	},
]
const SKY_KEYS: Array[String] = ["color_top", "color_upper", "color_lower", "color_horizon",
	"glow_color", "glow_strength", "cloud_light", "cloud_shadow", "horizon_mist"]
## 雾层亮部往地平线色靠、暗部往低空色靠的比例；远景雾色往低空色靠的比例。
const MIST_LIGHT_TINT: float = 0.35
const MIST_SHADOW_TINT: float = 0.3
const HAZE_TINT: float = 0.6
## 佛像打光的颜色往光晕色靠的比例。
const LIGHT_TINT: float = 0.5
## 遇到家丁时变色用的秒数。
const DREAD_FADE_SECONDS: float = 2.5

## 几层河雾（hallway_volume_mist 材质的 ColorRect）。
@export var mist_paths: Array[NodePath] = []
## 远景空气透视（hallway_distant_art 材质的 Sprite2D）。
@export var haze_paths: Array[NodePath] = []
## 打了光的远景（hallway_buddha_light 材质）：光的颜色跟着配色的光晕色走。
@export var lit_paths: Array[NodePath] = []
## 只给线稿中的佛泪和河水换色，正常世界沿用原画。
@export var ink_water_paths: Array[NodePath] = []
## 顶上那张黑色压暗图。
@export var darken_path: NodePath

var _sky: ShaderMaterial
var _mists: Array[ShaderMaterial] = []
var _mist_base: Array[Array] = [] ## 每层 [亮部, 暗部] 原色
var _hazes: Array[ShaderMaterial] = []
var _haze_base: Array[Color] = []
var _lits: Array[ShaderMaterial] = []
var _lit_base: Array[Color] = []
var _darken: CanvasItem
var _blend: float = 0.0
var _mood: int = MOOD_CALM
var _tween: Tween


func _ready() -> void:
	_sky = material as ShaderMaterial
	for path in mist_paths:
		var m := (get_node(path) as CanvasItem).material as ShaderMaterial
		_mists.append(m)
		_mist_base.append([m.get_shader_parameter(&"light_color"), m.get_shader_parameter(&"shadow_color")])
	for path in haze_paths:
		var m := (get_node(path) as CanvasItem).material as ShaderMaterial
		if m in _hazes:
			continue # 几张远景共用一个材质
		_hazes.append(m)
		var base: Variant = m.get_shader_parameter(&"haze_color")
		_haze_base.append(base if base is Color else Color(0.42, 0.50, 0.53))
	for path in lit_paths:
		var m := (get_node(path) as CanvasItem).material as ShaderMaterial
		_lits.append(m)
		var base: Variant = m.get_shader_parameter(&"light_color")
		_lit_base.append(base if base is Color else Color(1.0, 0.86, 0.80))
	_darken = get_node_or_null(darken_path) as CanvasItem
	_apply()


func get_mood() -> int:
	return _mood


## 0 = 全是 C，1 = 全是 B（测试与渐变中途用）。
func get_blend() -> float:
	return _blend


## 换配色。seconds <= 0 立刻换。
func set_mood(mood: int, seconds: float = DREAD_FADE_SECONDS) -> void:
	_mood = mood
	for path in ink_water_paths:
		var water := (get_node(path) as CanvasItem).material as ShaderMaterial
		water.set_shader_parameter(&"ink_teal_water", mood == MOOD_DREAD)
		water.set_shader_parameter(&"ink_sky_upper", PALETTES[mood]["color_upper"])
		water.set_shader_parameter(&"ink_sky_lower", PALETTES[mood]["color_lower"])
		water.set_shader_parameter(&"ink_sky_horizon", PALETTES[mood]["color_horizon"])
	var target := float(mood)
	if _tween != null:
		_tween.kill()
		_tween = null
	if seconds <= 0.0:
		_set_blend(target)
		return
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_set_blend, _blend, target, seconds)


func _set_blend(value: float) -> void:
	_blend = value
	_apply()


func _value(key: String) -> Variant:
	var a: Variant = PALETTES[0][key]
	var b: Variant = PALETTES[1][key]
	if a is Color:
		return (a as Color).lerp(b, _blend)
	return lerpf(a, b, _blend)


func _apply() -> void:
	if _sky != null:
		for key in SKY_KEYS:
			_sky.set_shader_parameter(key, _value(key))
	var horizon: Color = _value("color_horizon")
	var lower: Color = _value("color_lower")
	for i in _mists.size():
		_mists[i].set_shader_parameter(&"light_color", (_mist_base[i][0] as Color).lerp(horizon, MIST_LIGHT_TINT))
		_mists[i].set_shader_parameter(&"shadow_color", (_mist_base[i][1] as Color).lerp(lower, MIST_SHADOW_TINT))
	for i in _hazes.size():
		_hazes[i].set_shader_parameter(&"haze_color", _haze_base[i].lerp(lower, HAZE_TINT))
	var glow: Color = _value("glow_color")
	for i in _lits.size():
		_lits[i].set_shader_parameter(&"light_color", _lit_base[i].lerp(glow, LIGHT_TINT))
	if _darken != null:
		_darken.modulate.a = _value("darken")
