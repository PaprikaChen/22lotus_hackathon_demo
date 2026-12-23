extends Node2D
## RiverCrossing 的桩子踩沉：落上去沉一下再浮回，站着 / 走动不重复触发，复位清零。

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const POST_TOP_Y: float = -100.0

var _fail_count: int = 0


func _ready() -> void:
	var river := RiverCrossing.new()
	river.show_carving = false
	river.rest_stone_starts_solid = true
	add_child(river)
	var seg1: Array[PackedVector2Array] = [_top(-300.0), _top(-100.0)]
	var seg2: Array[PackedVector2Array] = [_top(500.0)]
	river.set_custom_layout(-400.0, 700.0, seg1, _top(200.0), seg2)
	river.settle()
	var player: Player = PLAYER_SCENE.instantiate()
	add_child(player)
	player.move_speed = 100.0
	player.platform_on_leave = CharacterBody2D.PLATFORM_ON_LEAVE_DO_NOTHING
	river.set_player(player)
	player.global_position = Vector2(-300.0, POST_TOP_Y - 60.0)
	while not player.is_on_floor():
		await get_tree().physics_frame
	var first := await _sample(river, 90)
	_check(first.x > 12.0 and first.x < 16.0, "踩上去下沉约 14px（%.1f）" % first.x)
	_check(absf(river._post_sink[0]) < 0.5, "约 1.5 秒内浮回原位（%.2f）" % river._post_sink[0])
	_check(first.y < 0.01, "旁边的桩子不动")
	player.lock_input(&"test")
	player.set_scripted_direction(1.0)
	var walk := await _sample(river, 15)
	player.set_scripted_direction(0.0)
	_check(walk.x < 1.0 and player.is_on_floor(), "站着、走动不会再次下沉（%.2f）" % walk.x)
	player.scripted_jump()
	await get_tree().physics_frame
	await get_tree().physics_frame
	while not player.is_on_floor():
		await get_tree().physics_frame
	var again := await _sample(river, 9)
	_check(again.x > 12.0, "跳起再落下会再沉一次（%.1f）" % again.x)
	river.reset_trap()
	_check(river._post_sink[0] == 0.0, "复位后下沉清零")
	print("[TEST:river_post_sink] %s" % ("ALL PASS" if _fail_count == 0 else "%d FAIL" % _fail_count))
	if DisplayServer.get_name() == "headless":
		get_tree().quit(_fail_count)


func _top(center_x: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(center_x - 60.0, POST_TOP_Y), Vector2(center_x + 60.0, POST_TOP_Y)])


## 返回（0 号桩最大下沉，1 号桩最大偏移）。
func _sample(river: RiverCrossing, frames: int) -> Vector2:
	var peak := Vector2.ZERO
	for i in frames:
		await get_tree().physics_frame
		peak.x = maxf(peak.x, river._post_sink[0])
		peak.y = maxf(peak.y, absf(river._post_sink[1]))
	return peak


func _check(condition: bool, label: String) -> void:
	if not condition:
		_fail_count += 1
	print("[TEST:river_post_sink] %s  %s" % ["PASS" if condition else "FAIL", label])
