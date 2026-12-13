extends Node2D
## 箱子碎片后两块 + courtyard_03 回程墙下（第二次尝试）的冒烟测试（`[TEST:c03_wall]` 行）。
##
## 覆盖：
##   · c02：路中间走过即捡到第二块碎片（梦奁推进一阶）、读档不再出现
##   · 香炉回忆：三段看完后拿到第三块碎片（梦奁再推进一阶）、不重复推进
##   · c03 回程墙下：右闸门先关着 → 拼箱子 → 站上去进记忆 → 咳嗽 →
##     神之力自动觉醒（世界变慢、玩家能动、灯笼出现）→ 躲进暗处 → 过关、右闸门打开
##   · 没躲好：被抓演出 → 送回关卡开头，箱子保持拼好，右闸门仍关着
##
## headless 自动跑并退出（退出码 = 失败数）。

const C02 := "res://scenes/levels/courtyard_02.tscn"
const C03 := "res://scenes/levels/courtyard_03.tscn"
const C03_MEMORY := "res://scenes/levels/courtyard_03_incense_memory.tscn"
const TRUNK := &"travel_trunk_fragment"
const FLAGS: Array[StringName] = [
	&"courtyard_02.box_fragment_taken",
	&"courtyard_03.box_fragment_taken",
	&"courtyard_03.box_assembled",
	&"courtyard_03.wall_attempt_finished",
	&"courtyard_03.wall_memory_seen",
	&"courtyard_03.incense_memory_return_pending",
]

var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	WorldTimeManager.reset_state()
	for flag: StringName in FLAGS:
		StoryFlagManager.clear_flag(flag)
	MemoryManager.reset()
	MemoryManager.unlock_memory(TRUNK)  # c01 已经拿到第一块
	await _test_c02_fragment()
	await _test_memory_fragment()
	StoryFlagManager.set_flag(&"courtyard_03.lanterns_changed")
	StoryFlagManager.set_flag(&"courtyard_03.incense_memory_finished")
	await _test_c03_escape()
	await _test_c03_caught()
	print("[TEST:c03_wall] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _test_c02_fragment() -> void:
	var level = (load(C02) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var p: Node2D = level.get_node("Player")
	var dialogue = level.get_node("DialogueBox")
	p.global_position = Vector2(2600.0, 586.0)
	await _wait_frames(4)
	_check(StoryFlagManager.has_flag(&"courtyard_02.box_fragment_taken"), "c02：走过即捡到碎片")
	_check(MemoryManager.get_current_stage(TRUNK) == 1, "c02：梦奁【箱子碎片】推进到第二块")
	_check(dialogue.is_showing(), "c02：捡到时有一句说明")
	await _pump_dialogue(dialogue)
	level.queue_free()
	await _wait_frames(2)
	level = (load(C02) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	_check(not level.get_node("Props/BoxFragment").visible, "c02 读档：碎片不再出现")
	level.queue_free()
	await _wait_frames(2)


func _test_memory_fragment() -> void:
	var level = (load(C03_MEMORY) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var director = level.get_node("StoryDirector")
	var dialogue = level.get_node("DialogueBox")
	director._grant_box_fragment()
	_check(await _until(func() -> bool: return not dialogue.is_showing(), 300, dialogue), "回忆：说明放完")
	_check(StoryFlagManager.has_flag(&"courtyard_03.box_fragment_taken"), "回忆：拿到第三块碎片")
	_check(MemoryManager.get_current_stage(TRUNK) == 2, "回忆：梦奁【箱子碎片】推进到第三块")
	director._grant_box_fragment()
	await _wait_frames(2)
	_check(MemoryManager.get_current_stage(TRUNK) == 2 and not dialogue.is_showing(), "回忆：不会重复推进")
	level.queue_free()
	await _wait_frames(2)


func _test_c03_escape() -> void:
	var level = (load(C03) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(4)
	var p: Player = level.get_node("Player")
	var director = level.get_node("StoryDirector")
	var dialogue = level.get_node("DialogueBox")
	var box_spot: Interactable = level.get_node("Props/WestWall/BoxSpot")
	var box_ui = level.get_node("BoxAssembly")
	var memory = level.get_node("Cutscenes/WallMemory")
	var gate: CollisionShape2D = level.get_node("Bounds/GateWallRight/CollisionShape2D")
	var lantern: Node2D = level.get_node("Props/WestWall/WatchLantern")
	var tint: CanvasLayer = level.get_node("SlowTint")

	_check(not gate.disabled, "回程墙下这段之前右闸门还关着")
	_check(box_spot.monitorable, "回忆之后墙下箱子可以交互")

	# --- 拼箱子 ---
	p.global_position = Vector2(6950.0, 559.0)
	await _wait_frames(2)
	box_spot.interact(p)
	_check(await _until(func() -> bool: return box_ui.is_open(), 300, dialogue), "先一句念头，再翻出拼箱界面")
	await _wait_frames(40)
	var board: CollageBoard = box_ui.get_board()
	for piece: CollagePiece in board.get_pieces().duplicate():
		board.pick_at(piece.global_position)
		board.drag_to(box_ui.get_slot_position(piece.piece_id))
		board.release()
		await _wait_frames(2)
	_check(await _until(func() -> bool: return not box_ui.is_open(), 300), "拼完界面收起")
	_check(StoryFlagManager.has_flag(director.FLAG_BOX_ASSEMBLED), "拼好记 Flag")
	_check(level.get_node("Props/WestWall/BoxAssembled").visible, "墙下出现拼好的箱子")

	# --- 站上去 → 记忆 → 咳嗽 → 神之力觉醒 ---
	memory.hold_seconds = 0.2
	memory.fade_in_seconds = 0.05
	memory.cut_black_seconds = 0.05
	var crisis: Array[bool] = [false]
	var completed: Array[bool] = [false]
	director.crisis_started.connect(func() -> void: crisis[0] = true)
	director.wall_attempt_completed.connect(func() -> void: completed[0] = true)
	box_spot.interact(p)
	await _wait_frames(4)
	_check(memory.is_playing(), "站上箱子进入母亲坐墙头的记忆")
	_check(absf(p.global_position.y - director.BOX_TOP_Y) < 4.0, "人站在箱顶上")
	_check(await _until(func() -> bool: return crisis[0], 900, dialogue), "咳嗽之后进入危机")
	_check(WorldTimeManager.is_slow_time_active(), "神之力自动觉醒：世界变慢")
	_check(not p.is_input_locked(), "慢时间里玩家能动")
	_check(lantern.visible and tint.visible, "墙外灯笼出现、画面染上慢时间的颜色")
	var lantern_x := lantern.position.x
	await _wait_frames(30)
	var slow_step := lantern_x - lantern.position.x
	_check(slow_step > 0.0 and slow_step < director.LANTERN_SPEED * 0.5 * 0.5,
		"灯笼按慢时间移动（半秒只挪了 %.0f）" % slow_step)
	# 躲进暗处
	p.global_position = Vector2(6950.0 - 300.0, 559.0)
	await _wait_frames(3)
	WorldTimeManager.stop_slow_time()  # 测试里不用等满 3 秒
	_check(await _until(func() -> bool: return completed[0], 900, dialogue), "躲过灯笼、整段收尾")
	_check(StoryFlagManager.has_flag(director.FLAG_WALL_ATTEMPT_FINISHED), "写下回程墙下完成 Flag")
	_check(level.get_node("Props/WestWall/BoxCollapsed").visible
		and not level.get_node("Props/WestWall/BoxAssembled").visible, "箱子塌了")
	_check(not tint.visible and not lantern.visible, "慢时间颜色和灯笼都收起")
	await _wait_frames(2)
	_check(gate.disabled, "右闸门打开")
	dialogue.hide_box()
	await _wait_frames(2)
	_check(not p.is_input_locked(), "收尾后还输入")
	level.queue_free()
	await _wait_frames(3)


func _test_c03_caught() -> void:
	# 退回「拼好了、还没过」的状态（会话 Flag：记忆已经看过）。
	StoryFlagManager.clear_flag(&"courtyard_03.wall_attempt_finished")
	WorldTimeManager.reset_state()
	var level = (load(C03) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(4)
	var p: Player = level.get_node("Player")
	var director = level.get_node("StoryDirector")
	var dialogue = level.get_node("DialogueBox")
	var box_spot: Interactable = level.get_node("Props/WestWall/BoxSpot")
	var memory = level.get_node("Cutscenes/WallMemory")
	var gate: CollisionShape2D = level.get_node("Bounds/GateWallRight/CollisionShape2D")
	# 进关会 clear_session()；真实流程里被抓只是传送、不重载关卡，会话 Flag 还在——这里补回去。
	StoryFlagManager.set_flag(director.FLAG_WALL_MEMORY_SEEN, true, false)
	_check(level.get_node("Props/WestWall/BoxAssembled").visible, "读档：箱子保持拼好")
	var crisis: Array[bool] = [false]
	var back: Array[bool] = [false]
	director.crisis_started.connect(func() -> void: crisis[0] = true)
	director.sent_back.connect(func() -> void: back[0] = true)
	p.global_position = Vector2(6950.0, 559.0)
	await _wait_frames(2)
	box_spot.interact(p)
	await _wait_frames(3)
	_check(not memory.is_playing(), "记忆看过了就不重放")
	_check(await _until(func() -> bool: return crisis[0], 900, dialogue), "再次进入危机")
	WorldTimeManager.stop_slow_time()  # 原地不动
	_check(await _until(func() -> bool: return back[0], 1200, dialogue), "没躲好：被抓、送回")
	_check(absf(p.global_position.x - level.get_node("SpawnPoint").global_position.x) < 4.0,
		"被抓后回到关卡开头")
	_check(not p.is_input_locked(), "回到开头后还输入")
	_check(level.get_node("Props/WestWall/BoxAssembled").visible
		and not level.get_node("Props/WestWall/BoxCollapsed").visible, "箱子回到拼好的样子")
	_check(not StoryFlagManager.has_flag(director.FLAG_WALL_ATTEMPT_FINISHED), "没躲好不写完成 Flag")
	_check(not gate.disabled, "右闸门仍关着")
	level.queue_free()
	await _wait_frames(2)


# --- 工具 ----------------------------------------------------------------------

func _pump_dialogue(dialogue: Node, max_frames: int = 300) -> void:
	for i in max_frames:
		if not dialogue.is_showing():
			return
		if not dialogue.is_choosing() and i % 3 == 0:
			dialogue.advance()
		await get_tree().physics_frame


func _until(cond: Callable, max_frames: int = 600, dialogue: Node = null) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		if dialogue != null and dialogue.is_showing() and not dialogue.is_choosing() and i % 3 == 0:
			dialogue.advance()
		await get_tree().physics_frame
	return bool(cond.call())


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:c03_wall] %s  %s" % ["PASS" if condition else "FAIL", label])


func _wait_frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
