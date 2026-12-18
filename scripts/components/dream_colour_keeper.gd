extends CanvasLayer
## 线稿世界里保留某个人物的颜色（2026-12-15 用户定：丽娘本身保持彩色）。
##
## 做法：线稿是屏幕后处理，会把它下面画的一切都变成墨线。这一层排在线稿层
## 之上、UI 之下，并跟随相机（follow_viewport），在原处画一个和目标
## AnimatedSprite2D 一模一样的彩色副本盖上去。只在线稿可见时画。
## 地图有挡住人物的前景时，沿前景贴图的透明度裁掉对应的彩色副本。
## 传入的前景是相互分开的整张贴图，使用和人物相同的世界坐标。
##
## 刻意不标 class_name（新全局类名在编辑器扫描前对 headless 不可见）。

const FOREGROUND_MASK := preload("res://assets/shaders/dream_foreground_mask.gdshader")

var _source: AnimatedSprite2D = null
var _mirror: AnimatedSprite2D = null
var _foreground: Array[Sprite2D] = []
var _foreground_mask: ShaderMaterial = null
## 返回 0..1 的线稿强度；> 0 时才显示副本。
var _amount_getter: Callable


func setup(source: AnimatedSprite2D, amount_getter: Callable,
		foreground: Array[Sprite2D] = []) -> void:
	_source = source
	_amount_getter = amount_getter
	_foreground = foreground


func _ready() -> void:
	follow_viewport_enabled = true
	_mirror = AnimatedSprite2D.new()
	_mirror.name = "Mirror"
	_mirror.visible = false
	add_child(_mirror)
	_foreground_mask = ShaderMaterial.new()
	_foreground_mask.shader = FOREGROUND_MASK


func is_showing() -> bool:
	return _mirror != null and _mirror.visible


func _process(_delta: float) -> void:
	var show := _source != null and is_instance_valid(_source) \
		and _source.is_visible_in_tree() \
		and _amount_getter.is_valid() and float(_amount_getter.call()) > 0.0
	_mirror.visible = show
	if not show:
		return
	if _mirror.sprite_frames != _source.sprite_frames:
		_mirror.sprite_frames = _source.sprite_frames
	if _mirror.animation != _source.animation:
		_mirror.animation = _source.animation
	_mirror.frame = _source.frame
	_mirror.flip_h = _source.flip_h
	_mirror.flip_v = _source.flip_v
	_mirror.centered = _source.centered
	_mirror.offset = _source.offset
	_mirror.global_transform = _source.get_global_transform()
	_mirror.modulate = _chain_modulate(_source)
	_mirror.self_modulate = _source.self_modulate
	_update_foreground_mask()


func _update_foreground_mask() -> void:
	var frame_texture: Texture2D = _source.sprite_frames.get_frame_texture(_source.animation, _source.frame)
	var frame_rect := Rect2(_source.offset, frame_texture.get_size())
	if _source.centered:
		frame_rect.position -= frame_rect.size * 0.5
	var player_bounds: Rect2 = _source.global_transform * frame_rect
	for sprite: Sprite2D in _foreground:
		if not sprite.is_visible_in_tree():
			continue
		var bounds: Rect2 = sprite.global_transform * sprite.get_rect()
		if player_bounds.intersects(bounds):
			_foreground_mask.set_shader_parameter(&"foreground_texture", sprite.texture)
			_foreground_mask.set_shader_parameter(&"foreground_rect",
				Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))
			_mirror.material = _foreground_mask
			return
	_mirror.material = null


static func _chain_modulate(item: CanvasItem) -> Color:
	var c := Color.WHITE
	var n: Node = item
	while n is CanvasItem:
		c *= (n as CanvasItem).modulate
		n = n.get_parent()
	return c
