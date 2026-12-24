extends "res://scripts/ui/keyframe_inset_view.gd"
## 箱盖画中画 + 缺口里的一点金光：第四块木头正好是盖子缺的那一角。
## 画是游廊捡到它时的那张画中画（箱盖缺角 + 悬着的金色碎片，`tools/render_last_fragment_inset.gd`
## 导出，用户 2026-12-24 要求两处同一张）；金光叠在缺口和碎片上，没有画放回去的样子（占位，等美术）。

## 缺口中心，贴图像素（830×652，和 inset_03.png 同尺寸）。
@export var gap_point: Vector2 = Vector2(584.0, 214.0)
## 光圈半径，贴图像素。
@export var gap_radius: float = 150.0
@export var gap_color: Color = Color(1.0, 0.76, 0.36, 1.0)

var _glow: TextureRect = null
var _glow_tween: Tween = null


## 金光亮到 `amount`（0..1）。可以 await。
func glow_to(amount: float, seconds: float) -> void:
	_ensure_glow()
	if _glow_tween != null and _glow_tween.is_valid():
		_glow_tween.kill()
	_glow_tween = create_tween()
	_glow_tween.tween_property(_glow, ^"modulate:a", amount, seconds).set_trans(Tween.TRANS_SINE)
	await _glow_tween.finished


func close() -> void:
	await super.close()
	if _glow != null and not is_open():
		_glow.modulate.a = 0.0


func _ensure_glow() -> void:
	if _glow != null:
		return
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 256
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow = TextureRect.new()
	_glow.name = "GapGlow"
	_glow.texture = texture
	_glow.material = additive
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.size = Vector2.ONE * gap_radius * 2.0 * source_scale
	_glow.position = _back.position + gap_point * source_scale - _glow.size * 0.5
	_glow.modulate = Color(gap_color, 0.0)
	_root.add_child(_glow)
