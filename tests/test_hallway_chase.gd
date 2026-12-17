extends Node2D
## 游廊追逐正式关（scenes/levels/hallway_chase.tscn）的接线冒烟测试。
##
## 只验证"关卡骨架接对了"：布局次序、地形起伏、相机边界、窗户触发、
## 击杀去重、开门收尾、黑幕全复位，以及陷阱 B（断桥渡河）的规则。机制本身的全量断言在 tests/chase_whitebox/，
## 这里不重复（基础系统不在正式关里测——tests/README.md）。
##
## headless 自动跑并退出（退出码 = 失败数）；开窗运行则直接加载关卡
## 当观察房用。瞬移玩家后等物理帧再查相位（Area 重叠要下一帧才算）。

const LEVEL_SCENE := "res://scenes/levels/hallway_chase.tscn"
const FLAG_GHOST_DEFEATED := &"hallway_chase.ghost_defeated"
const TEST_LOCK := &"test_hallway_chase"

var _level = null
var _body = null
var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.clear_flag(FLAG_GHOST_DEFEATED)
	StoryFlagManager.clear_flag(&"hallway_chase.dream_fragment_taken")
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

	# --- 1a. 匾额、倒放循环、渐慢与线稿世界（灰盒表现）---
	var ambience = _level.get_node("Background/RewindAmbience")
	var line_art = _level.get_node("LineArtLayer")
	_check(trap_a.has_node("PlaqueVisual") and not trap_a.get_node("GateVisual").visible,
		"陷阱 A 画成匾额，方块闸门隐藏")
	_check(line_art.get_index() < _level.get_node("UI").get_index(), "线稿层在 UI 之下")
	# 正放慢、倒带快：周期时间映射到正放进度（默认周期 2、安全 0.5、预告 0.25、倒带尾 0.25）。
	trap_a.set_cycle_time(0.6)
	var ph0: float = ambience.get_phase()
	_check(not ambience.is_rewinding() and ph0 > 0.0 and ph0 < 0.2, "匾额砸下后环境开始正放（%.2f）" % ph0)
	await _wait_frames(20)
	_check(ambience.is_looping() and ambience.get_phase() > ph0, "环境在正放")
	trap_a.set_cycle_time(1.8)
	var ph_rw: float = ambience.get_phase()
	_check(ambience.is_rewinding() and ph_rw > 0.8, "周期末尾开始倒带（%.2f）" % ph_rw)
	trap_a.set_cycle_time(0.1)
	_check(ambience.is_rewinding() and ambience.get_phase() < ph_rw, "匾额升回时倒带接近起点")
	trap_a.set_cycle_time(0.3)
	_check(is_equal_approx(ambience.get_phase(), 0.0), "匾额挂着预告时停在起点")
	var fwd: float = ambience.get_forward_seconds()
	_check(fwd > 2.0 * (0.25 + 0.25), "正放比倒带慢一倍以上（正放 %.2f 秒）" % fwd)
	trap_a.set_cycle_time(1.0)
	WorldTimeManager.request_slow_time()
	await _wait_frames(3)
	var t_early: float = trap_a.get_cycle_time()
	_check(t_early > 1.02, "刚开神之力匾额还在动，不是一下定住（%.3f）" % t_early)
	await _wait_frames(45)
	var t_late: float = trap_a.get_cycle_time()
	await _wait_frames(5)
	_check(is_equal_approx(trap_a.get_cycle_time(), t_late), "不到一秒匾额完全定住")
	_check(line_art.get_amount() > 0.99, "线稿世界已完全淡入")
	var ph1: float = ambience.get_phase()
	await _wait_frames(10)
	_check(is_equal_approx(ambience.get_phase(), ph1), "神之力下倒放循环暂停")
	var keeper = _level.get_node("ColourKeeper")
	_check(keeper.is_showing() and keeper.get_index() > line_art.get_index()
		and keeper.get_index() < _level.get_node("UI").get_index(), "丽娘的彩色副本盖在线稿之上、UI 之下")
	WorldTimeManager.reset_state()
	await _wait_frames(30)
	_check(line_art.get_amount() == 0.0, "收招后颜色恢复")
	_check(not keeper.is_showing(), "收招后彩色副本隐藏")
	_check(not is_equal_approx(ambience.get_phase(), ph1), "收招后倒放循环继续")
	trap_a.reset_trap()
	_check(camera.limit_left == 0 and camera.limit_right == int(_level._length),
		"相机边界 = 布局全长")
	_check(absf(trap_a.global_position.x - (_level._a_left + _level._a_right) * 0.5) < 1.0,
		"陷阱A落位正确")
	_check(absf(trap_b.global_position.x - (_level._b_left + _level._b_right) * 0.5) < 1.0,
		"陷阱B落位正确")
	# 画面：正式美术在 Background/Art 下，灰盒的墙 / 地面色带 / 栏杆贴图都藏起来。
	_check(_level.get_node("Background/Art/Far").get_child_count() > 0
		and _level.get_node("Background/Art/Near").get_child_count() > 0
		and not _level.get_node("Background/FrontParallax/Railing").visible
		and not _level.get_node("Background/Wall").visible
		and not _level.get_node("Geometry/FloorVisual").visible,
		"正式美术就位，灰盒画面藏起来")
	_check(_body.jump_enabled and not _body.is_chase_mode(), "整关都能跳（教学段不开追逐模式）")
	var river_y: float = _level.get_floor_y_at((_level._b_left + _level._b_right) * 0.5)
	_check(is_equal_approx(river_y, _level.FLOOR_Y), "河在全关最低处")
	_check(_level.get_floor_y_at(_level._window_x) < river_y - 100.0, "花窗在高台上")
	var a_flat: bool = absf(_level.get_floor_y_at(_level._a_left)
		- _level.get_floor_y_at(_level._a_right)) < 3.0
	_check(a_flat and absf(trap_a.global_position.y
		- _level.get_floor_y_at(trap_a.global_position.x)) < 0.5, "陷阱A在平地上贴地")
	# 地面碰撞就是美术地面图层的上沿：每段一块碰撞，图上没画的地方（裂缝、河）是空的。
	var ground: Node = _level.get_node("Geometry/Ground")
	_check(ground.get_child_count() == _level.Route.GROUND_SEGMENTS.size(), "每段地面一块碰撞")
	var space: PhysicsDirectSpaceState2D = _level.get_world_2d().direct_space_state
	var probe := PhysicsPointQueryParameters2D.new()
	probe.collision_mask = 1
	var art_ok := true
	for seg: PackedVector2Array in _level.Route.GROUND_SEGMENTS:
		for k in range(1, seg.size()):
			var edge: Vector2 = seg[k] - seg[k - 1]
			if absf(edge.y) > absf(edge.x) * 0.5:
				continue # 陡边（崖壁、裂缝口）上下探不出上沿
			var mid: Vector2 = (seg[k - 1] + seg[k]) * 0.5
			probe.position = mid + Vector2(0.0, 2.0)
			var below_hit: bool = _hits(space, probe, ground)
			probe.position = mid + Vector2(0.0, -2.0)
			var above_hit: bool = _hits(space, probe, ground)
			if not below_hit or above_hit:
				art_ok = false
	_check(art_ok, "碰撞上缘贴着美术地面的上沿")
	probe.position = Vector2((_level.Route.GROUND_SEGMENTS[0][-1].x
		+ _level.Route.GROUND_SEGMENTS[1][0].x) * 0.5, 600.0)
	_check(not _hits(space, probe, ground), "地面裂缝里没有碰撞")
	_check(_level.has_node("FlowerHazard"), "裂缝里有浮游花的判定区")
	var landed: bool = await _until(_body.is_on_floor, 60)
	_check(landed and absf(_body.global_position.y
		- _level.get_floor_y_at(_body.global_position.x)) < 2.0, "玩家站在起伏地面上")
	await _wait_frames(3)
	var idle_anim := String((_body.get_node("PlayerVisual/Sprite") as AnimatedSprite2D).animation)
	_check(not _body.is_chase_mode() and idle_anim.begins_with("chase_idle"),
		"教学段也用追逐战的侧身待机（%s）" % idle_anim)

	# --- 1b. 神之力教学：A 前讲解 + 常驻提示；B 自己发现 ---
	var dialogue = _level.get_node("DialogueBox")
	var hint: Label = _level._tutorial_hint
	_check(not hint.visible and not dialogue.is_showing(), "开讲前没有教学提示")
	_place(_level._a_left - 0.5 * _body.move_speed)
	var intro: bool = await _until(func() -> bool: return dialogue.is_showing())
	_check(intro and dialogue.get_current_text() == _level.TRAP_A_INTRO.get_slice("\n", 0),
		"走近陷阱A时讲解神之力")
	_check(not hint.visible, "讲解期间不叠按键提示")
	await get_tree().process_frame
	await get_tree().process_frame
	var adv: Label = _level._advance_hint
	_check(adv.visible and adv.text.contains("空格") and adv.text.contains("1 / 4"),
		"对话开着时醒目提示按空格继续（%s）" % adv.text)
	_check(not _level._msg_panel.visible, "没有消息时不显示空的消息条")
	dialogue.hide_box()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not adv.visible, "对话关掉后翻页提示隐藏")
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

	# --- 1c'. 浮游花：裂缝必须跳过去，掉进去碰到花 = 失败 ---
	var hz: Rect2 = _level.FLOWER_HAZARD
	# （站在两侧尖顶上安全由走查验证：这里一站上去就进了 A 的讲解触发距离。）
	_check(hz.position.y > 445.0 + 4.0, "花的判定区在两侧尖顶以下")
	_place_at(hz.get_center() + Vector2(0.0, -hz.size.y * 0.5 + 30.0))
	var flower_hit: bool = await _until(func() -> bool: return _level._is_resetting, 30)
	_check(flower_hit, "掉进裂缝碰到浮游花 = 失败")
	if flower_hit:
		await _level.run_reset
		await _wait_frames(2)
	_check(_body.global_position.x > hz.end.x + 100.0, "碰到花后回到检查点（已过 A：B 前）")

	# --- 1d. 河：挡路不杀人；桩子只在神之力下浮出；倒梁一直能歇；落水回 B 前 ---
	var v: float = _body.move_speed
	var rest_range: Vector2 = trap_b.get_rest_range() + Vector2.ONE * trap_b.global_position.x
	_check(trap_b.get_span() > 3.0 * v, "河宽超过一条能量（一口气过不去）")
	_check(rest_range.x - _level._b_left < 3.0 * v and _level._b_right - rest_range.y < 3.0 * v,
		"每组桩子一条能量过得完")
	_check(not trap_b.is_crossable() and trap_b.is_rest_stone_solid()
		and not trap_b.is_carving_visible(), "平时只看得见水和倒梁：没有桩子、墙上没有记号")
	var rest_mid: float = (rest_range.x + rest_range.y) * 0.5
	_check(absf(trap_b.global_position.x + trap_b.get_carving_position().x - rest_mid) < 1.0
		and trap_b.get_node_or_null("WallPaintings") == null, "墙上只有一处记号，就在倒梁上方")
	_place(_level._b_left - 60.0)
	await _wait_frames(3)
	_body.lock_input(TEST_LOCK)
	_body.set_scripted_direction(1.0)
	await _wait_frames(45)
	_check(_body.global_position.x < _level._b_left and _body.is_on_floor()
		and not _level._is_resetting, "没开神之力走到岸边被挡住，不会掉下去")
	var bank_hint: bool = await _until(func() -> bool: return dialogue.is_showing(), 300)
	_check(bank_hint and dialogue.get_current_text() == _level.TRAP_B_BANK_HINT,
		"在岸边呆站够久提示一句")
	dialogue.hide_box()
	_body.set_scripted_direction(0.0)
	WorldTimeManager.request_slow_time()
	await _wait_frames(2)
	_check(trap_b.is_crossable() and trap_b.is_rest_stone_solid(), "开神之力后桩子浮出")
	var carved: bool = await _until(trap_b.is_carving_visible, 20)
	_check(carved, "开神之力后倒梁上方的刻痕显出来")
	var head: PackedVector2Array = _level.Route.HEAD_POST_TOPS[1]
	var head_x: float = (head[0].x + head[head.size() - 1].x) * 0.5
	_place_at(Vector2(head_x, _top_y(head, head_x) - 30.0))
	await _wait_frames(12)
	var on_head: bool = _body.is_on_floor()
	_check(on_head and absf(_body.global_position.y - _top_y(head, head_x, 30.0)) < 3.0
		and not _level._is_resetting, "神之力下能站在人头桩上")
	var lotus: PackedVector2Array = _level.Route.LOTUS_POST_TOPS[0]
	var lotus_x: float = (lotus[0].x + lotus[lotus.size() - 1].x) * 0.5
	_place_at(Vector2(lotus_x, _top_y(lotus, lotus_x) - 30.0))
	await _wait_frames(12)
	var on_lotus: bool = _body.is_on_floor()
	_check(on_lotus and absf(_body.global_position.y - _top_y(lotus, lotus_x, 30.0)) < 3.0,
		"神之力下能站在莲花桩上")
	var ramp_x: float = rest_mid
	_place_at(Vector2(ramp_x, _ramp_y(ramp_x) - 30.0))
	await _wait_frames(12)
	WorldTimeManager.stop_slow_time()
	await _wait_frames(20)
	_check(not trap_b.is_crossable() and trap_b.is_rest_stone_solid(), "神之力结束后倒梁还在")
	_check(not trap_b.is_carving_visible(), "收力后刻痕跟着隐去")
	_body.set_scripted_direction(1.0)
	await _wait_frames(90)
	_check(not _level._is_resetting and _body.is_on_floor()
		and _body.global_position.x < rest_range.y, "倒梁上安全，走到上端被挡住")
	_body.set_scripted_direction(-1.0)
	await _wait_frames(150)
	_check(not _level._is_resetting and _body.is_on_floor()
		and _body.global_position.x > rest_range.x, "倒梁下端也被挡住")
	_body.set_scripted_direction(0.0)
	WorldTimeManager.reset_state()
	var deaths_before: int = _level._trap_b_deaths
	WorldTimeManager.request_slow_time()
	await _wait_frames(2)
	_place_at(Vector2(head_x, _top_y(head, head_x) - 30.0))
	await _wait_frames(12)
	WorldTimeManager.stop_slow_time()
	_body.unlock_input(TEST_LOCK)
	var fell: bool = await _until(func() -> bool: return _level._is_resetting, 120)
	_check(fell, "神之力在桩子上结束 = 落水失败")
	if fell:
		await _level.run_reset
		await _wait_frames(2)
	_check(absf(_body.global_position.x - checkpoint_x) < 2.0
		and _level._trap_b_deaths == deaths_before + 1, "落水回到B前，计一次失败")
	_check(not trap_b.is_crossable() and trap_b.is_rest_stone_solid(),
		"重来后河恢复原样（桩子沉着，倒梁还在）")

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
	_check(_body.is_chase_mode() and _body.jump_enabled, "追逐段开追逐模式：能跳、换跑步动作")
	_check(not ghost.is_dormant(), "鬼魂被激活")
	var emerged: bool = await _until(ghost.is_chasing, 300)
	_check(emerged, "前摇结束进入追击")
	_check(is_zero_approx(camera.look_offset_x), "追逐时镜头不偏向家丁")
	_check(absf(ghost.global_position.y - _level.get_floor_y_at(ghost.global_position.x)) < 0.5,
		"家丁贴着起伏的地面飘")

	# --- 3. 黑幕全复位 ---
	_level._begin_full_reset()
	await _level.run_reset
	await _wait_frames(2)
	_check(_level._phase == 0, "复位回教学段")
	_check(not _body.is_chase_mode() and _body.jump_enabled, "复位后关掉追逐模式（整关仍能跳）")
	_check(ghost.is_dormant() and not ghost.visible, "复位后鬼魂回蛰伏")
	_check(not door_shape.disabled, "复位后左门重新锁死")
	_check(trap_a.visible and is_equal_approx(trap_a.modulate.a, 1.0)
		and trap_a.process_mode == Node.PROCESS_MODE_INHERIT
		and not trap_b.is_settled() and trap_b.is_lethal_to_player()
		and not trap_b.is_crossable(), "复位后两个陷阱恢复")
	_check(absf(_body.global_position.x - _level._spawn.position.x) < 2.0,
		"复位后玩家回出生点")
	_check(is_zero_approx(_level._chase_time), "复位清掉追逐计时")

	# --- 4. 追逐中被抓：窗前重开 ---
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

	# --- 5. 追逐中踩陷阱：同样窗前重开 ---
	var caught_after: int = _level._caught_count
	_level._on_trap_player_hit(_body, trap_b)
	await _level.run_reset
	await _wait_frames(2)
	_check(_level._phase == 1, "追逐中踩陷阱后回到追逐段")
	_check(absf(_body.global_position.x - retry_x) < 2.0, "追逐中踩陷阱后在窗前重开")
	_check(_level._caught_count == caught_after, "踩陷阱不计入被抓次数")

	# --- 6. 教学段踩陷阱：回最左端 ---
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

	# --- 7. 击杀链：两个陷阱各计一次，同陷阱去重；河里硬直更久 ---
	_place(_level._window_x - 10.0)
	triggered = await _until(func() -> bool: return _level._phase == 1)
	emerged = await _until(ghost.is_chasing, 300)
	_check(triggered and emerged, "第三次进窗区，家丁冒出开追")
	_level._on_trap_ghost_hit(ghost, trap_b)
	_check(ghost.get_hp() == 1, "第一次命中扣到 1 HP")
	_level._on_trap_ghost_hit(ghost, trap_b)
	_check(ghost.get_hp() == 1, "同一陷阱第二次命中被去重")
	await _wait_frames(int(ghost.stun_duration * 60.0) + 15)
	_check(ghost.is_stunned(), "河里的硬直比普通硬直长（%.1fs > %.1fs）"
		% [trap_b.ghost_stun_seconds, ghost.stun_duration])
	var recovered: bool = await _until(ghost.is_chasing, 300)
	_check(recovered, "硬直结束恢复追击")
	var left: Array[String] = []
	_level.level_left.connect(func(target: String) -> void: left.append(target))
	_level._on_trap_ghost_hit(ghost, trap_a)
	_check(ghost.is_dead(), "另一陷阱命中后死亡")
	_check(_level._phase == 2 and StoryFlagManager.has_flag(FLAG_GHOST_DEFEATED),
		"切到鬼死阶段并记下家丁已死")
	_check(not _body.is_chase_mode() and _body.jump_enabled, "家丁死后关掉追逐模式")
	await _wait_frames(2) # set_deferred 落地
	_check(trap_a.process_mode == Node.PROCESS_MODE_DISABLED, "鬼死后闸门停用")
	_check(trap_b.is_settled() and trap_b.is_crossable() and not trap_b.is_lethal_to_player(),
		"鬼死后河平静下来：石头留下、水不再致命")
	_check(trap_a.visible and trap_a.get_node("GateVisual").position.y == 0.0,
		"鬼死后匾额停在落地的样子，不再升起")
	_check(not door_shape.disabled, "鬼死后左门仍锁死，只能往右走")
	_check(not _level._is_resetting, "鬼死后不直接黑屏")
	_check(not _level.get_node("Background/RewindAmbience").is_looping(), "鬼死后倒放循环停止")
	_check(not _level._exit.is_open(), "捡碎片前右端出口不放行")
	_level._on_trap_player_hit(_body, trap_a)
	await _wait_frames(2)
	_check(_level._phase == 2, "家丁死后踩陷阱不再复位")

	# --- 8. 收尾：走回匾额下捡碎片 → 金光照出母亲的影子 → 黑屏切去 courtyard_04 ---
	var dream_exit = _level.get_node("Background/DreamExit")
	var armed: bool = await _until(dream_exit.is_armed, 180)
	_check(armed and dream_exit.is_fragment_visible(), "匾额下浮现发光的碎片")
	var frag_x: float = dream_exit.get_fragment_position().x
	var plaque = trap_a.get_node("PlaqueVisual")
	_check(absf(frag_x - plaque.get_glow_piece_ground_point().x) < 1.0
		and frag_x > _level._a_left - 80.0 and frag_x < _level._a_right + 80.0,
		"发光碎片是匾身上的一块，就在匾额落地的地方")
	_check(plaque.is_down() and not plaque.is_glow_piece_taken(), "匾额落在地上，发光那块还在")
	var fade = _level.get_node("ScreenFade")
	var saw_shadow: Array[bool] = [false]
	_place(frag_x - 200.0)
	await _wait_frames(3)
	_check(not StoryFlagManager.has_flag(_level.FLAG_DREAM_FRAGMENT_TAKEN), "没走到碎片前不触发")
	_place(frag_x)
	var taken: bool = await _until(func() -> bool:
		return StoryFlagManager.has_flag(_level.FLAG_DREAM_FRAGMENT_TAKEN), 60)
	_check(taken, "走到碎片处即捡起")
	_check(plaque.is_glow_piece_taken(), "捡起后那块碎片从匾上缺掉")
	_check(MemoryManager.get_current_stage(&"travel_trunk_fragment") == 3, "梦奁【箱子碎片】到阶段 3")
	_check(_body.get_input_lock_sources().has(_level.LOCK_SOURCE), "捡起后锁输入")
	_check(not StoryFlagManager.has_flag(_level.FLAG_WAKE_PENDING), "影子演出前还没交接醒来")
	var exited: bool = await _until(func() -> bool:
		if dream_exit.is_shadow_showing():
			saw_shadow[0] = true
		return left.size() == 1, 400)
	_check(saw_shadow[0], "金光照出了墙上母亲的影子")
	_check(not dream_exit.is_shadow_showing(), "影子淡去后才离场")
	_check(exited and left[0].ends_with("courtyard_04.tscn"), "黑屏后切去 courtyard_04")
	_check(fade.is_opaque(), "切场景时屏幕是黑的")
	_check(StoryFlagManager.has_flag(_level.FLAG_WAKE_PENDING), "交接 Flag 已写下，醒来在下一关演")
	_check(_body.get_input_lock_sources().has(_level.LOCK_SOURCE),
		"离场时保持锁输入，不在本关醒来")
	StoryFlagManager.clear_flag(_level.FLAG_WAKE_PENDING)

	# --- 9. 读档 / 重进关卡：家丁已死，幻境不再出现 ---
	_level.queue_free()
	await _wait_frames(2)
	_level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(_level)
	var forwarded: Array[String] = []
	_level.level_left.connect(func(target: String) -> void: forwarded.append(target))
	ghost = _level.get_node("Ghost")
	_check(_level._phase == 2 and _level.get_node("ScreenFade").is_opaque(),
		"带着 Flag 进关：直接是家丁已死，屏幕黑着")
	var skipped: bool = await _until(func() -> bool: return forwarded.size() == 1, 30)
	_check(skipped and forwarded[0].ends_with("courtyard_04.tscn"), "带着 Flag 进关直接转去 courtyard_04")
	_check(ghost.is_dormant() and not ghost.visible, "重进关卡不重演追逐")
	_check(not StoryFlagManager.has_flag(_level.FLAG_WAKE_PENDING), "重进关卡不会再演一次醒来")
	StoryFlagManager.clear_flag(FLAG_GHOST_DEFEATED)
	StoryFlagManager.clear_flag(_level.FLAG_DREAM_FRAGMENT_TAKEN)

	print("[TEST:hallway_chase] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


# --- 工具 ----------------------------------------------------------------------

func _place_at(pos: Vector2) -> void:
	_body.global_position = pos
	_body.velocity = Vector2.ZERO


func _ramp_y(x: float) -> float:
	return _top_y(_level.Route.RAMP, x)


func _place(x: float) -> void:
	_body.global_position = Vector2(x, _level.get_floor_y_at(x) - 30.0)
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


## 折线 line 在 x 处的高度；half_width > 0 时取 [x - w, x + w] 里最高的一点
## （玩家碰撞箱是平底的，站在最高处）。
func _top_y(line: PackedVector2Array, x: float, half_width: float = 0.0) -> float:
	var best := INF
	for k in range(1, line.size()):
		var a := line[k - 1]
		var b := line[k]
		if b.x < x - half_width or a.x > x + half_width:
			continue
		for sx in [maxf(a.x, x - half_width), minf(b.x, x + half_width)]:
			var t := clampf((sx - a.x) / maxf(b.x - a.x, 0.001), 0.0, 1.0)
			best = minf(best, lerpf(a.y, b.y, t))
	return best


## 点 probe 是否落在 body 的碰撞里（不管别的物体，比如站在那儿的玩家）。
func _hits(space: PhysicsDirectSpaceState2D, probe: PhysicsPointQueryParameters2D, body: Node) -> bool:
	for hit: Dictionary in space.intersect_point(probe):
		if hit.collider == body:
			return true
	return false
