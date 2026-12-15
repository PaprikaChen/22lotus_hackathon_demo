extends CanvasLayer
## 线稿世界里保留某个人物的颜色（2026-12-15 用户定：丽娘本身保持彩色）。
##
## 做法：线稿是屏幕后处理，会把它下面画的一切都变成墨线。这一层排在线稿层
## 之上、UI 之下，并跟随相机（follow_viewport），在原处画一个和目标
## AnimatedSprite2D 一模一样的彩色副本盖上去。只在线稿可见时画。
## 副本永远画在最上面：灰盒里没有挡在人物前面的前景，以后有了要另想办法。
##
## 刻意不标 class_name（新全局类名在编辑器扫描前对 headless 不可见）。

var _source: AnimatedSprite2D = null
var _mirror: AnimatedSprite2D = null
## 返回 0..1 的线稿强度；> 0 时才显示副本。
var _amount_getter: Callable


func setup(source: AnimatedSprite2D, amount_getter: Callable) -> void:
	_source = source
	_amount_getter = amount_getter


func _ready() -> void:
	follow_viewport_enabled = true
	_mirror = AnimatedSprite2D.new()
	_mirror.name = "Mirror"
	_mirror.visible = false
	add_child(_mirror)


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


static func _chain_modulate(item: CanvasItem) -> Color:
	var c := Color.WHITE
	var n: Node = item
	while n is CanvasItem:
		c *= (n as CanvasItem).modulate
		n = n.get_parent()
	return c
