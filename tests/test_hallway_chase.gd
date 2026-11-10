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
const FLAG_GHOST_DEFEATED := &"hallway_chase.ghost_defeated"

var _level = null
var _body = null
var _pass_count := 0
var _fail_count := 0
var _turn_count := 0


func _ready() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.clear_flag(FLAG_GHOST_DEFEATED)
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

	# --- 1b. 神之力教学：A 前讲解 + 常驻提示；B 自己发现 ---
	var dialogue = _level.get_node("DialogueBox")
	var hint: Label = _level._tutorial_hint
	_check(not hint.visible and not dialogue.is_showing(), "开讲前没有教学提示")
	_place(_level._a_left - 0.5 * _body.move_speed)
	var intro: bool = await _until(func() -> bool: return dialogue.is_showing())
	_check(intro and dialogue.get_current_text() == _level.TRAP_A_INTRO.get_slice("\n", 0),
		"走近陷阱A时讲解神之力")
	_check(not hint.visible, "讲解期间不叠按键提示")
	dialogue.hide_box()
	var hint_shown: bool = await _until(func() -> bool: return hint.visible, 60)
	_check(hint_shown, "讲解后常驻按键提示")
	_level._on_trap_player_hit(_body, trap_a)
	await _level.run_reset
	await _wait_frames(2)
	_check(absf(_body.global_position.x - _level._spawn.position.x) < 2.0,
		"没过A就失败回出生点")
	_check(not dialogue.is_showing() and hint.visible, "重来不再重讲，提示仍在")
	_place(_level._a_right + 60.0)
	await _wait_frames(2)
	_check(_level._passed_trap_a and not hint.visible, "穿过A后提示消失")
	var checkpoint_x: float = _level._b_left \
		- _level.TRAP_B_CHECKPOINT_LEAD_SECONDS * _body.move_speed
	_level._on_trap_player_hit(_body, trap_b)
	await _level.run_reset
	await _wait_frames(2)
	_check(absf(_body.global_position.x - checkpoint_x) < 2.0, "在B上失败回到B前")
	_check(not dialogue.is_showing(), "第一次在B上失败不提示")
	_level._on_trap_player_hit(_body, trap_b)
	await _level.run_reset
	await _wait_frames(2)
	_check(absf(_body.global_position.x - checkpoint_x) < 2.0, "再次在B上失败仍回B前")
	_check(dialogue.is_showing() and dialogue.get_current_text() == _level.TRAP_B_HINT,
		"在B上失败两次后轻轻提示")
	dialogue.hide_box()

	# --- 1c. 家丁没死，出口不放行 ---
	var exit_gate = _level.get_node("ToCourtyard04")
	var early_left: Array[String] = []
	_level.level_left.connect(func(target: String) -> void: early_left.append(target))
	_check(not exit_gate.is_open(), "家丁没死出口锁着")
	_place(_level._length - _level.EXIT_INSET)
	await _wait_frames(5)
	_check(early_left.is_empty() and _level._phase == 0, "家丁没死走进出口也走不了")

	# --- 2. 窗户触发追逐 ---
	_place(_level._window_x - 10.0)
	var triggered: bool = await _until(func() -> bool: return _level._phase == 1)
	_check(triggered, "进窗区切到追逐段")
	_check(not ghost.is_dormant(), "鬼魂被激活")
	var emerged: bool = await _until(ghost.is_chasing, 300)
	_check(emerged, "前摇结束进入追击")
	_check(is_zero_approx(camera.look_offset_x), "追逐时镜头不偏向家丁")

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
	_check(trap_a.process_mode == Node.PROCESS_MODE_DISABLED
		and trap_b.process_mode == Node.PROCESS_MODE_DISABLED, "鬼死后两个陷阱停用")
	var traps_gone: bool = await _until(
		func() -> bool: return not trap_a.visible and not trap_b.visible, 120)
	_check(traps_gone, "鬼死后两个陷阱淡出消失")
	_check(_level._is_resetting, "鬼死后进入吓晕黑屏")
	var wake_x: float = _level._window_x - _level.CHASE_RETRY_OFFSET
	var arrived: bool = await _until(
		func() -> bool: return absf(_body.global_position.x - wake_x) < 2.0, 600)
	_check(arrived, "吓晕后回到右端窗前")
	_turn_count = 0
	_body.direction_changed.connect(_on_body_turned)
	var woke: bool = await _until(func() -> bool: return not _level._is_resetting, 900)
	_body.direction_changed.disconnect(_on_body_turned)
	_check(woke, "吓晕后醒来")
	_check(_turn_count >= 3, "醒来后左右张望（转身 %d 次）" % _turn_count)
	_check(absf(_body.global_position.x - wake_x) < 80.0, "张望只挪几步，仍在窗前")
	_check(_level._phase == 2 and ghost.is_dead(), "醒来后仍是家丁已死")
	_check(dialogue.is_showing() and dialogue.get_current_text() == _level.WAKE_LINE
		and dialogue._speaker_label.text == _level.WAKE_SPEAKER,
		"醒来由丽娘说出是不是做梦")
	_check(not _body.get_input_lock_sources().has(_level.LOCK_SOURCE), "醒来后关卡锁已还")
	dialogue.hide_box()

	# --- 4. 收尾：走回门口报完成 ---
	_place(_level._spawn.position.x)
	var finished: bool = await _until(func() -> bool: return _level._finish_shown)
	_check(finished, "走到门口报段落完成")
	_level._on_trap_player_hit(_body, trap_a)
	await _wait_frames(2)
	_check(not _level._is_resetting and _level._phase == 2 and door_shape.disabled,
		"家丁死后踩陷阱不再复位")

	# --- 5. 黑幕全复位 ---
	_level._begin_full_reset()
	await _level.run_reset
	await _wait_frames(2)
	_check(_level._phase == 0, "复位回教学段")
	_check(ghost.is_dormant() and not ghost.visible, "复位后鬼魂回蛰伏")
	_check(not door_shape.disabled, "复位后左门重新锁死")
	_check(trap_a.visible and trap_b.visible
		and is_equal_approx(trap_a.modulate.a, 1.0)
		and is_equal_approx(trap_b.modulate.a, 1.0)
		and trap_a.process_mode == Node.PROCESS_MODE_INHERIT
		and trap_b.process_mode == Node.PROCESS_MODE_INHERIT, "复位后两个陷阱恢复")
	_check(absf(_body.global_position.x - _level._spawn.position.x) < 2.0,
		"复位后玩家回出生点")
	_check(not _level._finish_shown and is_zero_approx(_level._chase_time),
		"复位清掉完成标记与计时")

	# --- 6. 追逐中被抓：窗前重开 ---
	var retry_x: float = _level._window_x - _level.CHASE_RETRY_OFFSET
	_place(_level._window_x - 10.0)
	triggered = await _until(func() -> bool: return _level._phase == 1)
	_check(triggered, "重新进窗区切到追逐段")
	_level._on_trap_ghost_hit(ghost, trap_a)
	_check(ghost.get_hp() == 1, "重开前家丁已受伤")
	var caught_before: int = _level._caught_count
	_level._on_player_caught(_body)
	var in_blackout: bool = await _until(func() -> bool: return _level._phase == 0)
	_check(in_blackout and _level._is_resetting and ghost.is_dormant(),
		"黑幕期间鬼魂保持蛰伏")
	await _level.run_reset
	await _wait_frames(2)
	_check(_level._phase == 1, "被抓后回到追逐段")
	_check(not ghost.is_dormant(), "被抓重开后鬼魂重新激活")
	_check(ghost.get_hp() == ghost.max_hp, "被抓重开后家丁血量恢复")
	_check(absf(_body.global_position.x - retry_x) < 2.0, "被抓后玩家在窗前重开")
	_check(not door_shape.disabled, "重开时左门保持锁死")
	_check(_level._counted_hits.is_empty(), "重开清空陷阱命中去重")
	_check(_level._caught_count == caught_before + 1, "被抓次数加一")

	# --- 7. 追逐中踩陷阱：同样窗前重开 ---
	var caught_after: int = _level._caught_count
	_level._on_trap_player_hit(_body, trap_b)
	await _level.run_reset
	await _wait_frames(2)
	_check(_level._phase == 1, "追逐中踩陷阱后回到追逐段")
	_check(absf(_body.global_position.x - retry_x) < 2.0, "追逐中踩陷阱后在窗前重开")
	_check(_level._caught_count == caught_after, "踩陷阱不计入被抓次数")

	# --- 8. 教学段踩陷阱：回最左端 ---
	_level._begin_full_reset()
	await _level.run_reset
	await _wait_frames(2)
	_level._on_trap_player_hit(_body, trap_a)
	await _level.run_reset
	await _wait_frames(2)
	_check(_level._phase == 0, "教学段踩陷阱后仍在教学段")
	_check(ghost.is_dormant(), "教学段踩陷阱后鬼魂蛰伏")
	_check(absf(_body.global_position.x - _level._spawn.position.x) < 2.0,
		"教学段踩陷阱后回出生点")

	# --- 9. 出口：家丁死后放行，走进去前往 courtyard_04 ---
	var exit_node = _level.get_node("ToCourtyard04")
	_check(StoryFlagManager.has_flag(FLAG_GHOST_DEFEATED) and exit_node.is_open(),
		"家丁死后出口放行")
	_check(exit_node.global_position.x > _level._window_x + 60.0
		and exit_node.global_position.x < _level._length, "出口在窗户右侧、右墙之前")
	var left: Array[String] = []
	_level.level_left.connect(func(target: String) -> void: left.append(target))
	_place(_level._length - _level.EXIT_INSET)
	var exited: bool = await _until(func() -> bool: return left.size() == 1, 120)
	_check(exited and left[0].ends_with("courtyard_04.tscn"), "走进出口前往 courtyard_04")

	# --- 10. 读档 / 重进关卡：家丁已死就不重演 ---
	_level.queue_free()
	await _wait_frames(2)
	_level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(_level)
	await _wait_frames(3)
	_body = _level.get_node("Player")
	ghost = _level.get_node("Ghost")
	trap_a = _level.get_node("TrapA")
	trap_b = _level.get_node("TrapB")
	door_shape = _level.get_node("Geometry/LeftDoor/CollisionShape2D")
	_check(_level._phase == 2, "带着 Flag 进关直接是家丁已死")
	_check(not trap_a.visible and not trap_b.visible
		and trap_a.process_mode == Node.PROCESS_MODE_DISABLED
		and trap_b.process_mode == Node.PROCESS_MODE_DISABLED, "重进关卡陷阱不在")
	_check(door_shape.disabled, "重进关卡左门是开的")
	_check(_level.get_node("ToCourtyard04").is_open(), "重进关卡出口放行")
	_place(_level._window_x - 10.0)
	await _wait_frames(5)
	_check(_level._phase == 2 and ghost.is_dormant() and not ghost.visible,
		"重进关卡走到窗前不再触发追逐")
	_check(not _level._tutorial_hint.visible, "重进关卡没有教学提示")
	StoryFlagManager.clear_flag(FLAG_GHOST_DEFEATED)

	print("[TEST:hallway_chase] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


# --- 工具 ----------------------------------------------------------------------

func _on_body_turned(_facing: int) -> void:
	_turn_count += 1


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
