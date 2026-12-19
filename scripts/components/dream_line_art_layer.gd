extends CanvasLayer
## 只驱动地图材质和 UI 下的波前。两套图共用节点，保留原有视差、遮挡、骨骼与机关判定。

const WAVE := preload("res://assets/shaders/dream_line_art.gdshader")
const PAINT := preload("res://assets/shaders/dream_map_item.gdshader")

@export_range(0.0, 2.0, 0.05) var ramp_seconds: float = 0.6
@export_range(0.0, 2.0, 0.05) var fade_out_seconds: float = 0.35

var _player: Node2D
var _materials: Array[ShaderMaterial] = []
var _rim := ColorRect.new()
var _amount: float = 0.0
var _active: bool = false
var _from: float = 0.0
var _started_msec: int = 0


## 裁切数据以原 PSD 像素为单位。只在建关时绑定，之后由同一个 UV 驱动两套图。
func setup(player: Node2D, art: Node2D, river: Node2D, plaque: Node2D,
		plaque_texture: Texture2D, layout: Dictionary) -> void:
	_player = player
	for root: Node in [art, river]:
		for sprite: Sprite2D in root.find_children("*", "Sprite2D", true, false):
			if sprite.texture != null and sprite.name != &"WindowServant":
				_bind(sprite, sprite.texture, layout)
	for mesh: Polygon2D in art.find_children("*", "Polygon2D", true, false):
		if mesh.texture != null:
			_bind(mesh, mesh.texture, layout)
	_bind(plaque, plaque_texture, layout)
	# 匾额画面自己会染色（预告偏橙、收尾碎片金光），线稿世界里只留明暗。
	var plaque_mat := plaque.material as ShaderMaterial
	if plaque_mat != null:
		plaque_mat.set_shader_parameter(&"ink_mono_tint", true)
	# 彩稿独有的天空、雾与光柱随波前退场，露出 PSD 的实底远景。
	for effect: ColorRect in art.find_children("*", "ColorRect", true, false):
		if effect.material is ShaderMaterial:
			_materials.append(effect.material)


func _bind(item: CanvasItem, source: Texture2D, layout: Dictionary) -> void:
	var path := source.resource_path
	var key := path.get_file().get_basename()
	if not layout.has(key):
		push_warning("线稿缺少对应项：" + path)
		return
	var entry: Array = layout[key]
	var sheet := load(path.get_base_dir() + "/line_art/" + entry[0] + ".png") as Texture2D
	if sheet == null:
		return
	var pixels: Rect2 = entry[1]
	var start := pixels.position / sheet.get_size()
	var span := pixels.size / sheet.get_size()
	var mat := item.material as ShaderMaterial
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = PAINT
		item.material = mat
	mat.set_shader_parameter(&"ink_sheet", sheet)
	mat.set_shader_parameter(&"ink_rect", Vector4(start.x, start.y, span.x, span.y))
	mat.set_shader_parameter(&"ink_clip_tear", key.begins_with("mid_tears_"))
	_materials.append(mat)


func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = WAVE
	_rim.material = mat
	_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rim)
	_materials.append(mat)
	visibility_changed.connect(_publish)
	WorldTimeManager.slow_time_started.connect(_transition.bind(true))
	WorldTimeManager.slow_time_ended.connect(_transition.bind(false))
	_active = WorldTimeManager.is_slow_time_active()
	_amount = 1.0 if _active else 0.0
	set_process(false)
	_publish()


func get_amount() -> float:
	return _amount


func _transition(active: bool) -> void:
	_active = active
	_from = _amount
	_started_msec = Time.get_ticks_msec()
	(_rim.material as ShaderMaterial).set_shader_parameter(&"returning", not active)
	set_process(true)


func _process(_delta: float) -> void:
	# 与 DreamAffected 同用真实时钟。半途松手、重新按下时从当前半径接续。
	var target := 1.0 if _active else 0.0
	var duration := (ramp_seconds if _active else fade_out_seconds) * absf(target - _from)
	var elapsed := (Time.get_ticks_msec() - _started_msec) * 0.001
	var t := clampf(elapsed / maxf(0.001, duration), 0.0, 1.0)
	_amount = lerpf(_from, target, t * (2.0 - t) if _active else t * t)
	if t >= 1.0:
		_amount = target
		set_process(false)
	_publish()


func _publish() -> void:
	var amount := _amount if visible else 0.0
	_rim.visible = amount > 0.0 and amount < 1.0
	var size := get_viewport().get_visible_rect().size
	var center := (_player.get_global_transform_with_canvas() * Vector2(0, -110)) / size
	var wave := Vector4(center.x, center.y, amount, size.aspect())
	for mat in _materials:
		mat.set_shader_parameter(&"dream_wave", wave)
