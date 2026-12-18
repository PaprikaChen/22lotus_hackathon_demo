extends Node
## 游廊追逐关返程（往左跑）的跳桩冒烟测试：神之力下从右岸起，
## 莲花桩 3 → 2 → 1 → 斜梁 → 人头桩 3 → 2 → 1 → 左岸，每一跳都真按键跳一次。
## 莲花桩是从左往右一级比一级低的台阶（2026-12-18 用户定），右岸靠水那头很低，
## 要从坡上一点起跳。headless 自动跑并退出（退出码 = 失败数）。

const LEVEL_SCENE := "res://scenes/levels/hallway_chase.tscn"
## 人物最多跳 91px；落水判定线（世界 y）。
const KILL_LINE_Y: float = 612.0

var _level = null
var _body: Player = null
var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	_level = load(LEVEL_SCENE).instantiate()
	add_child(_level)
	_body = _level.get_node("Player") as Player
	await get_tree().create_timer(0.5).timeout
	var lotus: Array = _level.get_lotus_post_tops()
	var heads: Array = _level.Route.HEAD_POST_TOPS
	var seg1: PackedVector2Array = _level.Route.GROUND_SEGMENTS[1]
	for k in range(1, lotus.size()):
		_check(_top(lotus[k]) > _top(lotus[k - 1]) + 20.0,
			"莲花桩 %d 比 %d 低（台阶往右下）" % [k + 1, k])
	var bank_x := 4840.0
	await _expect(Vector2(bank_x, _level.get_floor_y_at(bank_x)), lotus[2], "右岸坡上 → 莲花桩 3")
	await _expect(_edge(lotus[2]), lotus[1], "莲花桩 3 → 2")
	await _expect(_edge(lotus[1]), lotus[0], "莲花桩 2 → 1")
	await _expect(_edge(lotus[0]), _level.Route.RAMP, "莲花桩 1 → 斜梁")
	await _expect(Vector2(3900.0, 560.0), heads[2], "斜梁下端 → 人头桩 3")
	await _expect(_edge(heads[2]), heads[1], "人头桩 3 → 2")
	await _expect(_edge(heads[1]), heads[0], "人头桩 2 → 1")
	await _expect(_edge(heads[0]),
		PackedVector2Array([Vector2(seg1[-1].x - 400.0, 0.0), seg1[-1]]), "人头桩 1 → 左岸")
	WorldTimeManager.reset_state()
	print("[TEST:hallway_return_hops] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _top(line: PackedVector2Array) -> float:
	var best := INF
	for p in line:
		best = minf(best, p.y)
	return best


## 往左跳：站在这块的左端附近起跳。
func _edge(line: PackedVector2Array) -> Vector2:
	return Vector2(line[0].x + 40.0, _top(line))


func _expect(from: Vector2, target: PackedVector2Array, label: String) -> void:
	await _ensure_slow_time()
	_body.global_position = from + Vector2(0.0, -20.0)
	_body.velocity = Vector2.ZERO
	await _frames(30)
	Input.action_press(&"move_left")
	Input.action_press(&"jump")
	await _frames(4)
	Input.action_release(&"jump")
	var landed := false
	for i in 90:
		await get_tree().physics_frame
		if i > 5 and _body.is_on_floor():
			landed = true
			break
	Input.action_release(&"move_left")
	var p := _body.global_position
	_check(landed and p.x >= target[0].x - 30.0 and p.x <= target[-1].x + 30.0
		and p.y < KILL_LINE_Y, "%s（落在 %.0f, %.0f）" % [label, p.x, p.y])


## 每跳前把神之力重新开满（桩子只在神之力下浮出）。
func _ensure_slow_time() -> void:
	WorldTimeManager.stop_slow_time()
	WorldTimeManager.reset_state()
	await _frames(3)
	WorldTimeManager.request_slow_time()
	await _frames(20)
	if not WorldTimeManager.is_slow_time_active():
		WorldTimeManager.request_slow_time()
		await _frames(20)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:hallway_return_hops] %s  %s" % ["PASS" if condition else "FAIL", label])
