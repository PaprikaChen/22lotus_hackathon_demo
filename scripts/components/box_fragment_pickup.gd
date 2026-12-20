extends Interactable
## 地上的箱子碎片：按 E（或鼠标左键点地上那块）→ 弹出这块碎片的画中画 →
## 再按一下 / 点一下 → 收下。点击和按 E 同一套条件：丽娘站在旁边、交互提示正对着
## 这一块、她没被锁着；离得远点了不算。
##
## 职责边界：只管“地上那块怎么画、画中画怎么开关、开着时锁住玩家”。收下之后
## 只发 `collected`，并把自己收起；写 Flag、推进梦奁【箱子碎片】、说台词都是
## 关卡 StoryDirector 的事（读档时也由 Director 按 Flag / 梦奁决定它在不在）。
##
## 美术：`ground_texture` 是地上那块（PSD「墙边木头」图层），`inset_texture` 是
## 画中画（PSD「画中画」图层），都按关卡美术的 0.6 缩放。地上那块的底边对齐本节点原点。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

signal collected(player: Node)

## 地上那块碎片的贴图。
@export var ground_texture: Texture2D: set = _set_ground_texture
## 画中画贴图。
@export var inset_texture: Texture2D
## PSD 画布像素 → 关卡像素（关卡美术都是 0.6）。
@export var texture_scale: float = 0.6: set = _set_texture_scale
## 鼠标左键点地上那块也能打开画中画。
@export var click_to_open: bool = true
## 点击判定比贴图外框四边各放宽多少（关卡像素），细长的木板也好点中。
@export var click_padding: float = 12.0

const INPUT_LOCK := &"box_fragment_inset"

@onready var _visual: Sprite2D = $Visual
@onready var _inset_view: CanvasLayer = $InsetView

var _player: Node = null


func _ready() -> void:
	_apply_visual()
	_inset_view.connect(&"collect_requested", _on_collect_requested)


func get_inset_view() -> CanvasLayer:
	return _inset_view


func is_inset_open() -> bool:
	return _inset_view != null and bool(_inset_view.call("is_open"))


## 藏起来（还没出现 / 已经收下）时不算调查目标：碰撞的开关不一定会让玩家的
## 交互检测补发 area_exited，靠这一条保证提示跟着消失。
func can_interact(player: Node) -> bool:
	return super.can_interact(player) and is_visible_in_tree() and not is_inset_open()


## `viewport_point`（视口坐标，和鼠标事件的 position 一样）是否点在地上那块上。
func is_point_on_visual(viewport_point: Vector2) -> bool:
	if _visual == null or _visual.texture == null or not is_visible_in_tree():
		return false
	var local := (_visual.get_global_transform_with_canvas()).affine_inverse() * viewport_point
	var pad := click_padding / maxf(absf(_visual.global_scale.x), 0.01)
	return _visual.get_rect().grow(pad).has_point(local)


func _unhandled_input(event: InputEvent) -> void:
	if not click_to_open:
		return
	var mouse := event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	if not is_point_on_visual(mouse.position):
		return
	var player := _player_in_range()
	if player == null or not can_interact(player):
		return
	get_viewport().set_input_as_handled()
	interact(player)


## 交互提示正对着这一块、而且没被锁着的那个玩家；没有就是 null。
func _player_in_range() -> Node:
	if not monitoring:
		return null
	for area in get_overlapping_areas():
		var detector := area as InteractionDetector
		if detector == null or detector.get_current_target() != self:
			continue
		var player := detector.get_parent()
		if player != null and player.has_method("is_input_locked") and bool(player.call("is_input_locked")):
			return null
		return player
	return null


func _on_interact(player: Node) -> void:
	_player = player
	if _player != null and _player.has_method("lock_input"):
		_player.call("lock_input", INPUT_LOCK)
	_inset_view.call("open", inset_texture)


func _on_collect_requested() -> void:
	# 先把自己收起来，免得同一次按键又被交互检测当成新的一次调查。
	visible = false
	set_deferred(&"monitoring", false)
	set_deferred(&"monitorable", false)
	await _inset_view.call("close")
	var player := _player
	_player = null
	if player != null and is_instance_valid(player) and player.has_method("unlock_input"):
		player.call("unlock_input", INPUT_LOCK)
	collected.emit(player)


func _set_ground_texture(value: Texture2D) -> void:
	ground_texture = value
	_apply_visual()


func _set_texture_scale(value: float) -> void:
	texture_scale = value
	_apply_visual()


func _apply_visual() -> void:
	if not is_node_ready():
		return
	_visual.texture = ground_texture
	_visual.scale = Vector2.ONE * texture_scale
	_visual.centered = true
	var h := ground_texture.get_size().y if ground_texture != null else 0.0
	_visual.offset = Vector2(0.0, -h * 0.5)
