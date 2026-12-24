class_name CollagePiece
extends Node2D
## 一块可拖到戏台上的皮影零件。
##
## 本脚本只保存零件身份、点击区和在素材栏里的外观；拖拽、吸附、
## 回栏全部由 CollageBoard 负责。外观就是本节点的子节点（Sprite2D /
## 灰盒色块都行），原点放在零件的视觉中心——吸附时原点对齐 CollageSlot。

## 零件身份，CollageSlot.accepts 用它来判断能不能落。
@export var piece_id: StringName = &""
## 预先摆好、拖不动（例如爸爸那一块）。必须同时给 `start_slot_path`。
@export var locked: bool = false
## 开场就摆在这个落点上（预放零件）。留空 = 开场在素材栏里。
@export var start_slot_path: NodePath
## 以原点为中心的点击区（本地坐标，未缩放）。
@export var hit_size: Vector2 = Vector2(120.0, 120.0)
## 待在素材栏里时的缩放；摆上戏台后恢复 1。
@export var tray_scale: float = 0.6
## 自由摆放：不找落点，松手在 CollageBoard.free_area 内哪里都算摆好。
## 用于位置不影响剧情的布景（石头、树）。
@export var free_place: bool = false
## 自由零件的"原位"（CollageBoard 坐标）：松手时原点离它不到 `home_spot_radius` 就轻轻对齐过去，
## 即使原位在 free_area 之外（例如被素材栏挡住的下沿）。放在别处照样算摆好。半径 0 = 不用。
@export var home_spot: Vector2 = Vector2.ZERO
@export var home_spot_radius: float = 0.0
## 子节点里的这个 Sprite2D 用于逐像素点击判定（点到透明处不算）；
## 留空或找不到时退回矩形 `hit_size`。
@export var hit_sprite_path: NodePath = ^"Sprite"

var slot: CollageSlot = null
## 自由摆放落定（与 slot 二选一）。
var free_placed: bool = false
## 在素材栏里的位置（素材栏本地坐标），CollageBoard 开场时记录。
var home_position: Vector2 = Vector2.ZERO
## 摆上戏台时的 z（开场时记录），素材栏里 / 拖动中会临时改 z。
var stage_z: int = 0


func is_placed() -> bool:
	return slot != null or free_placed


func is_near_home_spot() -> bool:
	return free_place and home_spot_radius > 0.0 \
		and position.distance_to(home_spot) <= home_spot_radius


func contains_global_point(point: Vector2) -> bool:
	if not Rect2(-hit_size * 0.5, hit_size).has_point(to_local(point)):
		return false
	var sprite: Sprite2D = get_node_or_null(hit_sprite_path) as Sprite2D
	if sprite == null or sprite.texture == null:
		return true
	return sprite.is_pixel_opaque(sprite.to_local(point))


func get_start_slot() -> CollageSlot:
	if start_slot_path.is_empty():
		return null
	return get_node_or_null(start_slot_path) as CollageSlot
