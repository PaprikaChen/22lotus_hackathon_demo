extends Cutscene
## 被家丁发现并抓住（c01 学猫叫选错、c03 没躲进暗处）。
##
## 灰盒占位：一个深色家丁剪影从画面东侧跑进来 → 停在丽娘身边伸手一抓 →
## 把她往东拖几步 → 黑屏。**演完停在全黑**，让 Director 趁黑把人送回关卡开头，
## 再自己亮起来。家丁节点演出时现建、演完即删。
##
## 只管表现（Cutscene 规则）：不写 Flag，不挪关卡状态。动作、时长终稿归用户。

@export var fade_path: NodePath
## 家丁从丽娘东侧多远跑进来（画面外）。
@export var guard_start_offset: float = 720.0
@export var run_seconds: float = 0.9
## 抓住之后停一下。
@export var grab_hold_seconds: float = 0.45
## 拖走的距离和时长。
@export var drag_distance: float = 140.0
@export var drag_seconds: float = 0.8
@export var fade_out_seconds: float = 0.6

const GUARD_COLOR := Color(0.08, 0.07, 0.07, 0.95)
## 家丁停在丽娘东侧多远（伸手刚好够到）。
const GRAB_GAP := 58.0

var _guard: Node2D = null


func _perform() -> void:
	var player := _get_player() as Node2D
	if player == null:
		finish()
		return
	_guard = _build_guard()
	player.get_parent().add_child(_guard)
	_guard.global_position = player.global_position + Vector2(guard_start_offset, 0.0)
	if player.has_method("face"):
		player.call("face", 1)  # 回头看向追来的方向
	var run := create_tween()
	run.tween_property(_guard, "global_position:x", player.global_position.x + GRAB_GAP, run_seconds) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await run.finished
	if not is_playing():
		return
	(_guard.get_node(^"Arm") as CanvasItem).visible = true
	await get_tree().create_timer(grab_hold_seconds).timeout
	if not is_playing():
		return
	var drag := create_tween().set_parallel(true)
	drag.tween_property(_guard, "global_position:x", _guard.global_position.x + drag_distance, drag_seconds)
	drag.tween_property(player, "global_position:x", player.global_position.x + drag_distance, drag_seconds)
	var fade := get_node_or_null(fade_path)
	if fade != null:
		await fade.fade_out(fade_out_seconds)
	# 拖拽必须先停：不然 Director 把人送回开头之后，这个 Tween 还会接着改她的 x。
	if drag.is_running():
		await drag.finished
	if not is_playing():
		return
	_teardown()
	finish()


func skip() -> void:
	_teardown()
	super.skip()


func _build_guard() -> Node2D:
	var root := Node2D.new()
	root.name = "CaughtGuard"
	root.z_index = 2
	var body := Polygon2D.new()
	body.color = GUARD_COLOR
	body.polygon = PackedVector2Array([
		Vector2(-30, 0), Vector2(-34, -150), Vector2(-20, -190), Vector2(20, -190),
		Vector2(34, -150), Vector2(30, 0)])
	root.add_child(body)
	var head := Polygon2D.new()
	head.color = GUARD_COLOR
	var points := PackedVector2Array()
	for i in 16:
		var angle := TAU * float(i) / 16.0
		points.append(Vector2(0, -214) + Vector2(cos(angle), sin(angle)) * 22.0)
	head.polygon = points
	root.add_child(head)
	var arm := Polygon2D.new()  # 伸出去抓人的那只手
	arm.name = "Arm"
	arm.visible = false
	arm.color = GUARD_COLOR
	arm.polygon = PackedVector2Array([
		Vector2(-20, -150), Vector2(-62, -128), Vector2(-62, -116), Vector2(-20, -134)])
	root.add_child(arm)
	return root


func _teardown() -> void:
	if _guard != null:
		_guard.queue_free()
		_guard = null
