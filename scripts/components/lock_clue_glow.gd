extends Node2D
## 三重旋锁的线索提示：门口的瓶 / 花 / 灯笼按组**一个一个**亮起来，带玩家数数。
## 只管表现；什么时候开、什么时候关由 StoryDirector 决定。
##
## 位置 = 中景原图像素 × 0.6（和 `Background/Backdrop` 同一套坐标），
## 发光图在 `interactables/courtyard_01/lock_clues/`，都是白色，颜色在这里给。
## 三种颜色和锁背板圆孔的灯一致（`rotary_lock_plate.gdshader`）；夜景里太暗看不见，
## 所以瓶的深紫提亮了一档。

@export var vase_color: Color = Color(0.56, 0.26, 0.95)
@export var flower_color: Color = Color(0.95, 0.92, 1.0)
@export var lantern_color: Color = Color(0.62, 0.52, 1.0)

@export_group("Timing")
## 同一组里相邻两个亮起的间隔。
@export var item_interval: float = 0.5
@export var rise_seconds: float = 0.4
## 一组全亮之后停多久再退。
@export var group_hold: float = 0.9
@export var fade_seconds: float = 0.7
## 一轮结束到下一轮的间隔。
@export var loop_gap: float = 1.2

@export_group("Strength")
## 刚亮起时的峰值，和随后留着的亮度。
@export var peak_alpha: float = 0.95
@export var rest_alpha: float = 0.55

var _elapsed: float = 0.0


func _ready() -> void:
	for pair in [[^"Vases", vase_color], [^"Flowers", flower_color], [^"Lanterns", lantern_color]]:
		(get_node(pair[0]) as Node2D).modulate = pair[1]
	set_active(false)


## 开 / 关。重复开不会从头播；关掉再开从第一个瓶重新数。
func set_active(value: bool) -> void:
	if value and visible:
		return
	visible = value
	set_process(value)
	_elapsed = 0.0
	_apply()


func is_active() -> bool:
	return visible


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= get_loop_seconds():
		_elapsed = 0.0
	_apply()


func get_loop_seconds() -> float:
	var total := loop_gap
	for group in get_children():
		total += _group_seconds(group)
	return total


func _group_seconds(group: Node) -> float:
	return item_interval * group.get_child_count() + group_hold + fade_seconds


func _apply() -> void:
	var start := 0.0
	for group in get_children():
		var length := _group_seconds(group)
		var t := _elapsed - start
		var group_fade := clampf((length - t) / fade_seconds, 0.0, 1.0)
		for i in group.get_child_count():
			(group.get_child(i) as CanvasItem).self_modulate.a = \
				_item_alpha(t - i * item_interval) * smoothstep(0.0, 1.0, group_fade)
		start += length


## 单个亮起：升到峰值，再缓缓落到留着的亮度。
func _item_alpha(t: float) -> float:
	if t <= 0.0:
		return 0.0
	if t < rise_seconds:
		return peak_alpha * smoothstep(0.0, rise_seconds, t)
	return lerpf(peak_alpha, rest_alpha, smoothstep(0.0, rise_seconds * 1.5, t - rise_seconds))
