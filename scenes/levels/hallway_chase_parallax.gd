extends Node2D
## 游廊美术的横向视差，以实际画面中心为准。

const FAR_SPEED: float = 0.72
## 两颗佛头分在略有前后的两层（2026-12-18 用户定，差别不要太大）：右边那颗更远、
## 移得更慢，左边那颗近一点；中间隔一层雾（BuddhaGapMist）。泪痕跟着各自的头走。
const BUDDHA_FAR_SPEED: float = 0.69
const BUDDHA_NEAR_SPEED: float = 0.75
const MID_SPEED: float = 0.90
## 倒在河上的大木头（连同流在它上面的那段眼泪）：在佛像和人物之间，
## 比佛像快、比中景石头慢（2026-12-18 用户定）。
const BEAM_SPEED: float = 0.78
const FRONT_SPEED: float = 1.26
## 石佛、泪痕与泪水流过的横木共用锚点：相机在锚点时和画稿对齐；横木更近、
## 移得更快，走动时相对佛像错开，读出纵深。
const RIVER_BACKDROP_ANCHOR_X: float = 3900.0
## 右边（远的）佛头单独对齐：玩家站在中间那根莲花桩上时，它和画稿里的位置一致
## （眼睛和泪痕在画面中间偏左，鼻子靠着右岸假山，2026-12-18 用户给的参考）。
const FAR_BUDDHA_ANCHOR_X: float = 4540.0
const LANTERN_ANCHOR_X: float = 1950.0
const TEXT_ANCHOR_X: float = 5990.0

class LayerItem:
	var node: Node2D
	var original_x: float
	var anchor_x: float
	var speed: float

var _items: Array[LayerItem] = []


func _ready() -> void:
	_add_item($Far/FarBase, FAR_SPEED, RIVER_BACKDROP_ANCHOR_X)
	for sprite: Sprite2D in [$Far/FarBuddhaRight, $Far/FarTears02]:
		_add_item(sprite, BUDDHA_FAR_SPEED, FAR_BUDDHA_ANCHOR_X)
	for sprite: Sprite2D in [$Far/FarBuddhaLeft, $Far/FarTears01, $Far/MidTearsFace]:
		_add_item(sprite, BUDDHA_NEAR_SPEED, RIVER_BACKDROP_ANCHOR_X)
	for sprite: Sprite2D in [$Beam/MidFallenPillar, $Beam/MidTearsWood]:
		_add_item(sprite, BEAM_SPEED, RIVER_BACKDROP_ANCHOR_X)
	# 两组断木（MidBrokenWood01/02）和墙一样不加视差，钉在墙面深度（2026-12-18 用户定）。
	for sprite: Sprite2D in [$Mid/MidRocks201, $Mid/MidRocks202, $Mid/MidRock]:
		_add_sprite(sprite, MID_SPEED)
	_add_item($Lanterns, MID_SPEED, LANTERN_ANCHOR_X)
	for prop: Node in $Front.get_children():
		_add_sprite(prop as Sprite2D, FRONT_SPEED)
	_add_sprite($Near/NearVines, FRONT_SPEED)
	_add_item($FrontText, FRONT_SPEED, TEXT_ANCHOR_X)


func _process(_delta: float) -> void:
	var camera_center: Vector2 = get_global_transform_with_canvas().affine_inverse() \
		* get_viewport_rect().get_center()
	for item: LayerItem in _items:
		item.node.position.x = item.original_x + (camera_center.x - item.anchor_x) * (1.0 - item.speed)


func _add_sprite(sprite: Sprite2D, speed: float) -> void:
	_add_item(sprite, speed, sprite.position.x + sprite.get_rect().get_center().x)


func _add_item(node: Node2D, speed: float, anchor_x: float) -> void:
	var item := LayerItem.new()
	item.node = node
	item.original_x = node.position.x
	item.anchor_x = anchor_x
	item.speed = speed
	_items.append(item)
