extends Node2D
## 游廊追逐正式关（scenes/levels/hallway_chase.tscn）的接线冒烟测试。
##
## 只验证"关卡骨架接对了"：布局次序、相机边界、窗户触发、击杀去重、
## 开门收尾、黑幕全复位。机制本身的全量断言在 tests/chase_whitebox/，
## 这里不重复（基础系统不在正式关里测——tests/README.md）。
##
## headless 自动跑并退出（退出码 = 失败数）；开窗运行则直接加载关卡
## 当观察房用。瞬移玩家后等物理帧再查相位（Area 重叠要下一帧才算）。

const LEVEL_SCENE := "res://scenes/levels/hallway_chase.tscn"

var _level = null
var _body = null
var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	WorldTimeManager.reset_state()
	var packed := load(LEVEL_SCENE) as PackedScene
	_level = packed.instantiate()
	add_child(_level)
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	await _wait_frames(3)
	_body = _level.get_node("Player")
	var ghost = _level.get_node("Ghost")
	var trap_a = _level.get_node("TrapA")
	var trap_b = _level.get_node("TrapB")
	var door_shape: CollisionShape2D = _level.get_node("Geometry/LeftDoor/CollisionShape2D")
	var camera: Camera2D = _level.get_node("FollowCamera2D")

	# --- 1. 初始状态与布局 ---
	_check(_level._phase == 0, "进关处于教学段")
	_check(not door_shape.disabled, "左门初始锁死")
	_check(ghost.is_dormant() and not ghost.visible, "鬼魂初始蛰伏且隐藏")
	_check(_level._a_left > _level._spawn.position.x, "陷阱A在出生点右侧")
	_check(_level._b_left > _level._a_right, "陷阱B在A右侧")
	_check(_level._window_x > _level._b_right, "窗户在B右侧")
	_check(_level._length > _level._window_x, "右墙在窗户右侧")
	_check(camera.limit_left == 0 and camera.limit_right == int(_level._length),
		"相机边界 = 布局全长")
	_check(absf(trap_a.global_position.x - (_level._a_left + _level._a_right) * 0.5) < 1.0,
		"陷阱A落位正确")
	_check(absf(trap_b.global_position.x - (_level._b_left + _level._b_right) * 0.5) < 1.0,
		"陷阱B落位正确")
	# 栏杆前景（原段 + 自动平铺的拷贝）必须盖满全长。
	var railing_right := 0.0
	for child in _level.get_node("Background/FrontParallax").get_children():
		var sprite := child as Sprite2D
		if sprite != null and sprite.texture != null:
			railing_right = maxf(railing_right,
				sprite.position.x + sprite.texture.get_size().x * sprite.scale.x)
	_check(railing_right >= _level._length - 1.0, "栏杆前景平铺覆盖全长")

	# --- 2. 窗户触发追逐 ---
	_place(_level._window_x - 10.0)
	var triggered: bool = await _until(func() -> bool: return _level._phase == 1)
	_check(triggered, "进窗区切到追逐段")
	_check(not ghost.is_dormant(), "鬼魂被激活")
	var emerged: bool = await _until(ghost.is_chasing, 300)
	_check(emerged, "前摇结束进入追击")

	# --- 3. 击杀链：两个陷阱各计一次，同陷阱去重 ---
	_level._on_trap_ghost_hit(ghost, trap_a)
	_check(ghost.get_hp() == 1, "第一次命中扣到 1 HP")
	_level._on_trap_ghost_hit(ghost, trap_a)
	_check(ghost.get_hp() == 1, "同一陷阱第二次命中被去重")
	var recovered: bool = await _until(ghost.is_chasing, 300)
	_check(recovered, "硬直结束恢复追击")
	_level._on_trap_ghost_hit(ghost, trap_b)
	_check(ghost.is_dead(), "另一陷阱命中后死亡")
	_check(_level._phase == 2, "切到鬼死阶段")
	await _wait_frames(2) # set_deferred 落地
	_check(door_shape.disabled, "鬼死后左门碰撞解除")

	# --- 4. 收尾：走回门口报完成 ---
	_place(_level._spawn.position.x)
	var finished: bool = await _until(func() -> bool: return _level._finish_shown)
	_check(finished, "走到门口报段落完成")

	# --- 5. 黑幕全复位 ---
	_level._begin_full_reset()
	await _level.run_reset
	await _wait_frames(2)
	_check(_level._phase == 0, "复位回教学段")
	_check(ghost.is_dormant() and not ghost.visible, "复位后鬼魂回蛰伏")
	_check(not door_shape.disabled, "复位后左门重新锁死")
	_check(absf(_body.global_position.x - _level._spawn.position.x) < 2.0,
		"复位后玩家回出生点")
	_check(not _level._finish_shown and is_zero_approx(_level._chase_time),
		"复位清掉完成标记与计时")

	print("[TEST:hallway_chase] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


# --- 工具 ----------------------------------------------------------------------

func _place(x: float) -> void:
	_body.global_position = Vector2(x, 558.0)
	_body.velocity = Vector2.ZERO


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:hallway_chase] %s  %s" % ["PASS" if condition else "FAIL", label])


func _until(cond: Callable, max_frames: int = 600) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return bool(cond.call())


func _wait_frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
