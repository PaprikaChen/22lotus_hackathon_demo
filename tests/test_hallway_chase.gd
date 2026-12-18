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
	_check(is_equal_approx(WorldTimeManager.get_active_time_remaining(), 4.0),
		"神之力满能量可用 4 秒")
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
	await _check_plaque_hit_fairness(trap_a)
	await _check_boss_hitbox(ghost)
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
	var probe := PhysicsRayQueryParameters2D.new()
	probe.collision_mask = 1
	var art_ok := true
	for seg: PackedVector2Array in _level.Route.GROUND_SEGMENTS:
		for k in range(1, seg.size()):
			var edge: Vector2 = seg[k] - seg[k - 1]
			if absf(edge.y) > absf(edge.x) * 0.5:
				continue # 陡边（崖壁、裂缝口）上下探不出上沿
			var mid: Vector2 = (seg[k - 1] + seg[k]) * 0.5
			probe.from = mid - Vector2(0.0, 2.0)
			probe.to = mid + Vector2(0.0, 2.0)
			var hit := space.intersect_ray(probe)
			if hit.get("collider") != ground or not (hit.position as Vector2).is_equal_approx(mid):
				art_ok = false
	_check(art_ok, "实际碰撞与关卡地面曲线吻合")
	var gap_x: float = (_level.Route.GROUND_SEGMENTS[0][-1].x
		+ _level.Route.GROUND_SEGMENTS[1][0].x) * 0.5
	probe.from = Vector2(gap_x, 420.0)
	probe.to = Vector2(gap_x, 760.0)
	_check(space.intersect_ray(probe).get("collider") != ground, "地面裂缝里没有碰撞")
	_check(_level.has_node("FlowerHazard"), "裂缝里有浮游花的判定区")
	var landed: bool = await _until(_body.is_on_floor, 60)
	_check(landed and absf(_body.global_position.y
		- _level.get_floor_y_at(_body.global_position.x)) < 2.0, "玩家站在起伏地面上")
	await _wait_frames(3)
	var idle_anim := String((_body.get_node("PlayerVisual/Sprite") as AnimatedSprite2D).animation)
	_check(not _body.is_chase_mode() and idle_anim.begins_with("chase_idle"),
		"教学段也用追逐战的侧身待机（%s）" % idle_anim)
	# 贴地倾斜：在出生那段地面（陷阱 A 引导区之前）找最陡的一处站上去，画面要朝坡的方向歪、不超过上限。
	var visual := _body.get_node("PlayerVisual") as PlayerVisual
	_check(visual.ground_tilt_enabled, "追逐关打开了贴地倾斜")
	var seg: PackedVector2Array = _level.Route.GROUND_SEGMENTS[0]
	var steep_x := 0.0
	var steep_slope := 0.0
	var sx := seg[0].x + 60.0
	while sx < minf(seg[-1].x, 580.0) - 60.0:
		var sl: float = (_level.get_floor_y_at(sx + 25.0) - _level.get_floor_y_at(sx - 25.0)) / 50.0
		if absf(sl) > absf(steep_slope):
			steep_slope = sl
			steep_x = sx
		sx += 10.0
	_place(steep_x)
	await _wait_frames(45)
	var tilt := visual.get_ground_tilt()
	_check(_body.is_on_floor() and absf(tilt) > 0.05 and signf(tilt) == signf(steep_slope)
		and absf(tilt) <= deg_to_rad(visual.ground_tilt_max_degrees) + 0.001,
		"站在斜坡上画面跟着坡歪（坡 %.2f，歪 %.1f°）" % [steep_slope, rad_to_deg(tilt)])
	_check(absf(visual.position.y - 30.5 * absf(tan(tilt))) < 0.01,
		"歪的时候画面往下压到坡面上")
	_place_at(_body.global_position + Vector2(0.0, -200.0))
	await _wait_frames(8)
	_check(absf(visual.get_ground_tilt()) < absf(tilt), "离地后慢慢回正")
	var upright: Vector2 = visual.ground_tilt_upright_zones[0]
	_check(upright.x < _level._a_left and upright.y > _level._a_right,
		"牌匾附近划为直立区（%.0f..%.0f）" % [upright.x, upright.y])
	_check(not visual._in_upright_zone(steep_x)
		and visual._in_upright_zone((_level._a_left + _level._a_right) * 0.5),
		"直立区判断：斜坡那处不在、牌匾正下方在")
	_place(_level._spawn.position.x)
	await _wait_frames(30)

	# --- 1b. 暂停神之力教学，保留 A/B 检查点 ---
	var dialogue = _level.get_node("DialogueBox")
	var hint: Label = _level._tutorial_hint
	_place(_level._a_left - 0.5 * _body.move_speed)
	await _wait_frames(3)
	_check(not hint.visible and not dialogue.is_showing(), "走近匾额没有教学和按键提示")
	_level._on_trap_player_hit(_body, trap_a)
	await _level.run_reset
	await _wait_frames(2)
	_check(absf(_body.global_position.x - _level._spawn.position.x) < 2.0,
		"没过A就失败回出生点")
	_check(not dialogue.is_showing() and not hint.visible, "重来仍没有教学提示")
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
	_check(not dialogue.is_showing(), "在B上失败两次也不显示教学提示")

	# --- 1c'. 浮游花：跑跳能越过花冠，直接跑上去会触发演出 ---
	_place(540.0)
	await _until(_body.is_on_floor, 60)
	Input.action_press(&"move_right")
	await _until(func() -> bool: return _body.global_position.x >= 585.0, 40)
	Input.action_press(&"jump")
	await _wait_frames(2)
	Input.action_release(&"jump")
	var cleared_flower: bool = await _until(func() -> bool:
		return _body.global_position.x > 720.0 and _body.is_on_floor(), 65)
	Input.action_release(&"move_right")
	_check(cleared_flower and not _level._is_resetting, "正常跑跳能越过第一处裂隙的花冠")
	if _level._is_resetting:
		await _level.run_reset

	var flower: Polygon2D = _level._flower
	var rest_tip_y: float = flower.polygon[0].y
	_place(540.0)
	await _until(_body.is_on_floor, 60)
	Input.action_press(&"move_right")
	var flower_hit: bool = await _until(func() -> bool: return _level._is_resetting, 45)
	Input.action_release(&"move_right")
	_check(flower_hit, "直接跑进裂隙碰到花会触发失败")
	if flower_hit:
		await _wait_frames(10)
		_check(flower.polygon[0].y < rest_tip_y - 10.0 and _body.is_input_locked(),
			"碰花后先锁输入并长高")
		await _level.run_reset
		await _wait_frames(2)
	_check(absf(_body.global_position.x - _level._spawn.position.x) < 2.0
		and is_equal_approx(flower.polygon[0].y, rest_tip_y), "碰花后回出生点，花恢复原状")

	# --- 1d. 河：挡路不杀人；桩子只在神之力下浮出；倒梁一直能歇；落水回 B 前 ---
	var v: float = _body.move_speed
	var rest_range: Vector2 = trap_b.get_rest_range() + Vector2.ONE * trap_b.global_position.x
	var full_run_distance: float = WorldTimeManager.max_slow_duration * v
	_check(trap_b.get_span() > full_run_distance, "河宽超过一条能量（一口气过不去）")
	_check(rest_range.x - _level._b_left < full_run_distance
		and _level._b_right - rest_range.y < full_run_distance,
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
	await _wait_frames(ceili(_level.TRAP_B_BANK_HINT_SECONDS * Engine.physics_ticks_per_second))
	_check(not dialogue.is_showing(), "在岸边等够久也不显示教学提示")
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
	var lotus: PackedVector2Array = _level.get_lotus_post_tops()[0]
	var lotus_x: float = (lotus[0].x + lotus[lotus.size() - 1].x) * 0.5
	_place_at(Vector2(lotus_x, _top_y(lotus, lotus_x) - 30.0))
	# 从 30px 高处落下刚好要 12 帧上下，固定等 12 帧会差一点没落地；等它真正落稳。
	# 瞬移后头一两帧还带着上一处的 on_floor，先跳过。
	await _wait_frames(4)
	var on_lotus: bool = await _until(_body.is_on_floor, 40)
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

	_check(await _run_ground_section(1380.0, 2640.0), "石像堆可全程贴地跑过")
	_check(await _run_ground_section(4810.0, 5750.0), "太湖石斜坡可全程贴地跑过")

	# --- 1c. 家丁没死，出口不放行 ---
	var exit_gate = _level.get_node("ToCourtyard04")
	var early_left: Array[String] = []
	_level.level_left.connect(func(target: String) -> void: early_left.append(target))
	_check(not exit_gate.is_open(), "家丁没死出口锁着")
	_place(_level._length - _level.EXIT_INSET)
	await _wait_frames(5)
	_check(early_left.is_empty() and _level._phase == 0, "家丁没死走进出口也走不了")

	# --- 2. 窗户触发追逐 ---
	var sky = _level.get_node("Background/Art/Far/Sky")
	_check(sky.get_mood() == sky.MOOD_CALM and is_zero_approx(sky.get_blend()),
		"遇到家丁前天空是胭脂雾（C）")
	_place(_level._window_x - 10.0)
	var triggered: bool = await _until(func() -> bool: return _level._phase == 1)
	_check(triggered, "进窗区切到追逐段")
	_check(_body.is_chase_mode() and _body.jump_enabled, "追逐段开追逐模式：能跳、换跑步动作")
	_check(not ghost.is_dormant(), "鬼魂被激活")
	var emerged: bool = await _until(ghost.is_chasing, 300)
	_check(emerged, "前摇结束进入追击")
	_check(sky.get_mood() == sky.MOOD_DREAD, "遇到家丁后天空换成青绿梦境（B）")
	_check(sky.get_blend() > 0.0, "天空开始往 B 渐变")
	_check(is_zero_approx(camera.look_offset_x), "追逐时镜头不偏向家丁")
	_check(absf(ghost.global_position.y - _level.get_floor_y_at(ghost.global_position.x)) < 0.5,
		"家丁贴着起伏的地面飘")

	# --- 3. 黑幕全复位 ---
	_level._begin_full_reset()
	await _level.run_reset
	await _wait_frames(2)
	_check(_level._phase == 0, "复位回教学段")
	var dread_done: bool = await _until(func() -> bool: return is_equal_approx(sky.get_blend(), 1.0),
		ceili((sky.DREAD_FADE_SECONDS + 0.5) * Engine.physics_ticks_per_second))
	_check(sky.get_mood() == sky.MOOD_DREAD and dread_done, "复位后天空仍是 B，不变回 C")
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


func _run_ground_section(start_x: float, end_x: float) -> bool:
	_place(start_x)
	# 瞬移后的首帧仍可能带着上一段地面的 on_floor 状态。
	await _wait_frames(2)
	if not await _until(_body.is_on_floor, 60):
		return false
	Input.action_press(&"move_right")
	var reached: bool = await _until(func() -> bool:
		return _body.global_position.x >= end_x or not _body.is_on_floor(), 350)
	Input.action_release(&"move_right")
	return reached and _body.global_position.x >= end_x and _body.is_on_floor()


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


## 匾额缩放 / 层级 / 判定：判定轮廓跟着画面落下，画面没碰到就不算砸中（2026-12-18）。
## 陷阱相位手动钉住（停掉它的物理帧，不推进也不判定），只看匾额 HitArea 和玩家是否重叠。
func _check_plaque_hit_fairness(trap_a) -> void:
	var plaque = trap_a.get_node("PlaqueVisual")
	var hit: Area2D = plaque.get_hit_area()
	_check(is_equal_approx(plaque.scale.x, 0.85) and is_equal_approx(plaque.scale.y, 0.85),
		"匾额整体缩放 0.85")
	_check(trap_a.hit_area == hit and hit.get_parent() == plaque, "砸中判定用匾额自带的轮廓（同样缩放）")
	_check(plaque.z_index > _body.z_index
		and trap_a.get_index() < _level.get_node("Background").get_index(),
		"匾额画在人物之前，前景栏杆仍在匾额之前")
	var hang_world: float = plaque.HANG_HEIGHT * plaque.scale.y
	_check(hang_world > 240.0 + 1.0, "匾额最高点比原来（240）更高（%.0f）" % hang_world)
	var spawn_pos: Vector2 = _body.global_position
	trap_a.set_physics_process(false)
	var mid_x: float = trap_a.global_position.x
	var floor_y: float = trap_a.global_position.y
	var fall_from: float = trap_a.safe_duration
	var fall_to: float = trap_a.safe_duration + plaque.FALL_SECONDS
	# 自由落体：前半段时间落的距离只有全程的 1/4。
	trap_a.set_cycle_time(fall_from)
	var y0: float = plaque._lift()
	trap_a.set_cycle_time(fall_from + plaque.FALL_SECONDS * 0.5)
	var y_half: float = plaque._lift()
	_check(is_equal_approx(y0, 1.0) and absf(y_half - 0.75) < 0.01, "砸下由慢到快（半程时间只落了 1/4）")
	# 站在匾额正下方：刚开始落时（已是危险相位）匾额在头顶，不算砸中；落到底才算。
	var slams := [0]
	plaque.slammed.connect(func() -> void: slams[0] += 1)
	_body.velocity = Vector2.ZERO
	_body.global_position = Vector2(mid_x, floor_y)
	trap_a.set_cycle_time(fall_from)
	await _wait_physics(3)
	_check(trap_a.is_dangerous() and not hit.overlaps_body(_body), "匾额刚开始落、还在头顶时不算砸中")
	var first_hit_t := -1.0
	var steps := 30
	for i in steps + 1:
		var t: float = fall_from + (fall_to - fall_from) * float(i) / float(steps)
		trap_a.set_cycle_time(t)
		await _wait_physics(2)
		if hit.overlaps_body(_body):
			first_hit_t = t
			break
	trap_a.set_cycle_time(fall_to + 0.05)
	await _wait_physics(2)
	# 匾身最低点（右下角）离地 = lift × 挂起高度；人物高 222，最低点低于头顶才可能碰到。
	var lowest_at_hit: float = -1.0
	if first_hit_t >= 0.0:
		var u: float = (first_hit_t - fall_from) / plaque.FALL_SECONDS
		lowest_at_hit = (1.0 - u * u) * hang_world
	_check(first_hit_t >= 0.0 and lowest_at_hit < 222.0,
		"匾身落到人物头顶以下才算砸中（首次命中时匾底离地 %.0f）" % lowest_at_hit)
	_check(slams[0] == 1, "匾额落地那一刻发一次 slammed（震屏）")
	# 压在地上：匾身左右边缘以外不算，边缘以内（包括左端翘起的那头）算。
	var half: float = 179.0 * 0.85
	for case in [[-half - 45.0, false], [half + 45.0, false], [-half + 20.0, true],
			[half - 20.0, true], [0.0, true]]:
		_body.global_position = Vector2(mid_x + float(case[0]), floor_y)
		await _wait_physics(3)
		_check(hit.overlaps_body(_body) == bool(case[1]),
			"匾额落地时离中线 %.0f：%s" % [case[0], "砸中" if case[1] else "没碰到"])
	_body.global_position = spawn_pos
	await _wait_physics(3)
	_level._passed_trap_a = false # 上面站到匾额右边时会被算成"过了 A"
	trap_a.set_physics_process(true)
	trap_a.reset_trap()


## 家丁 boss 换进关卡：骨骼画面 + 身体多边形 + 跟着骨骼动的手部圆；
## 用玩家自己的碰撞形状做查询，碰到身体 / 手才算，离开轮廓不算。
func _check_boss_hitbox(ghost) -> void:
	var visual = ghost.get_node("Visual")
	_check(visual.has_method("get_hand_hit_points"), "家丁画面换成骨骼 boss")
	_check(not visual.crawl_enabled, "关卡里 boss 不自己爬，位置由追击逻辑定")
	var body_shape: CollisionPolygon2D = ghost.get_node("BodyShape")
	_check(body_shape.polygon.size() > 20, "身体碰撞是按剪影描的多边形")
	var hands: Array = ghost._hand_shapes
	_check(hands.size() == 10, "十只手各有一个碰撞圆（%d）" % hands.size())
	await _wait_physics(2)
	var points: PackedVector2Array = visual.get_hand_hit_points()
	var max_err := 0.0
	for i in hands.size():
		max_err = maxf(max_err, (hands[i] as Node2D).global_position.distance_to(points[i]))
	# 骨骼在 _process 里动、碰撞在物理帧里跟，最多差一帧的位移。
	_check(max_err < 6.0, "手部碰撞跟着掌心走（偏差 %.2f）" % max_err)
	var player_shape: CollisionShape2D = _body.get_node("CollisionShape2D")
	var origin: Vector2 = ghost.global_position
	# 身体中心、最前面那只手 → 命中；身体右后方很远、身体正上方很高 → 不命中。
	var front := points[0]
	for p in points:
		if p.x < front.x:
			front = p
	var player_half_h: float = 0.0
	if player_shape.shape is CapsuleShape2D:
		player_half_h = (player_shape.shape as CapsuleShape2D).height * 0.5
	elif player_shape.shape is RectangleShape2D:
		player_half_h = (player_shape.shape as RectangleShape2D).size.y * 0.5
	_check(_ghost_overlaps(ghost, player_shape, origin + Vector2(-40, -200)), "碰到身体算抓住")
	_check(_ghost_overlaps(ghost, player_shape, front), "碰到最前面的手算抓住")
	_check(not _ghost_overlaps(ghost, player_shape, front + Vector2(-60, 0)), "离最前面的手 60px 不算")
	_check(not _ghost_overlaps(ghost, player_shape, origin + Vector2(0, -369 - player_half_h - 30)),
		"在 boss 头顶上方不算")
	ghost._set_facing(-1.0)
	_check(visual.scale.x < 0.0 and body_shape.scale.x < 0.0, "往右追时画面和身体碰撞一起镜像")
	ghost._set_facing(1.0)
	_check(visual.scale.x > 0.0 and body_shape.scale.x > 0.0, "转回朝左")


func _ghost_overlaps(ghost, player_shape: CollisionShape2D, at: Vector2) -> bool:
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = player_shape.shape
	q.transform = Transform2D(0.0, at)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.collision_mask = 0xFFFFFFFF
	for hit in get_world_2d().direct_space_state.intersect_shape(q, 64):
		if hit.collider == ghost:
			return true
	return false


func _wait_physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
