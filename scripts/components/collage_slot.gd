class_name CollageSlot
extends Marker2D
## 拼贴戏台上的一个合法落点（皮影零件拖到附近就吸附过来）。
##
## 只描述三件事：接受哪些零件、吸附半径、对应哪种演出变体。
## 不读输入、不知道演出内容——摆放结果由 CollageBoard 汇报给关卡，
## 关卡再按 `variant` 决定这一幕怎么演。

## 本幕内唯一，用于汇报摆法（piece_id → slot_id）。
@export var slot_id: StringName = &""
## 能落进这里的零件 `piece_id` 列表。
@export var accepts: Array[StringName] = []
## 吸附半径（本节点所在坐标系的像素，随父节点缩放）。
@export var snap_radius: float = 90.0
## 演出变体标记；空 = 用 slot_id 本身。
@export var variant: StringName = &""

var occupant: CollagePiece = null


func can_accept(piece: CollagePiece) -> bool:
	return piece != null and occupant == null and accepts.has(piece.piece_id)


func get_variant() -> StringName:
	return variant if variant != &"" else slot_id


## 换算到全局坐标后的吸附半径。
func get_global_snap_radius() -> float:
	return snap_radius * absf(global_scale.x)
