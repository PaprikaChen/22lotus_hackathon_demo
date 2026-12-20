extends Node2D
## 箱子碎片后两块 + courtyard_03 回程墙下（第二次尝试）的冒烟测试（`[TEST:c03_wall]` 行）。
##
## 覆盖：
##   · c02：没捡碎片出口不放行；走过不自动捡，按 E → 画中画 → 再按一下收下第二块
##     （梦奁推进一阶）、读档不再出现
##   · 香炉回忆：三段看完后先说一句 → 弹出盖子的画中画 → 再按一下收下第三块碎片
##     （梦奁再推进一阶）、不重复推进
##   · c03 回程墙下：右闸门先关着、墙下只有底座 + 后板 → 拼箱子 → 站上去进记忆 → 撑不上去 →
##     家丁的脸浮上墙头 → 昏倒 → 写完成 Flag、箱子完好 → 切到游廊
##   · 演完后读档：箱子保持拼好、不能再交互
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
	await _test_c03_reload_after_wall()
	print("[TEST:c03_wall] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _test_c02_fragment() -> void:
	var level = (load(C02) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var p: Node2D = level.get_node("Player")
	var dialogue = level.get_node("DialogueBox")
	var director = level.get_node("StoryDirector")
	var pickup: Interactable = level.get_node("Props/BoxFragment")
	var left_to: Array[String] = [""]
	level.level_left.connect(func(target: String) -> void: left_to[0] = target)

	# 没捡碎片就走到出口：不切关，给一句念头
	p.global_position = Vector2(5000.0, 586.0)
	await _wait_frames(4)
	_check(left_to[0] == "" and dialogue.is_showing()
		and dialogue.get_current_text() == director.FRAGMENT_REMINDER, "c02：没捡碎片，出口不放行")
	dialogue.hide_box()

	# 走过不再自动捡；按 E → 画中画 → 再按一下 → 收下
	p.global_position = Vector2(2600.0, 586.0)
	await _wait_frames(4)
	_check(not StoryFlagManager.has_flag(&"courtyard_02.box_fragment_taken"), "c02：走过不会自动捡")
	_check(pickup.visible and pickup.monitorable, "c02：碎片躺在路上可以调查")
	pickup.interact(p)
	await _wait_frames(2)
	var view: CanvasLayer = pickup.get_inset_view()
	_check(view.is_open(), "c02：按 E 弹出画中画")
	_check(not StoryFlagManager.has_flag(&"courtyard_02.box_fragment_taken"), "c02：只看画中画还没收下")
	view.request_collect()
	_check(await _until(func() -> bool: return dialogue.is_showing(), 300), "c02：收下后有一句说明")
	_check(StoryFlagManager.has_flag(&"courtyard_02.box_fragment_taken"), "c02：再按一下收下碎片")
	_check(MemoryManager.get_current_stage(TRUNK) == 1, "c02：梦奁【箱子碎片】推进到第二块")
	_check(not view.is_open(), "c02：收下后画中画收起")
	await _pump_dialogue(dialogue)
	await _wait_frames(3)
	_check(not p.is_input_locked(), "c02：说明放完还输入")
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
	var view: CanvasLayer = level.get_node("FragmentInsetView")
	var inset_tex: Texture2D = director.box_fragment_inset
	_check(inset_tex != null and inset_tex.resource_path.ends_with("inset_03.png"), "回忆：第三块配的是盖子的画中画")
	director._grant_box_fragment()
	_check(await _until(func() -> bool: return view.is_open(), 300, dialogue), "回忆：前一句放完弹出画中画")
	_check(not dialogue.is_showing(), "回忆：画中画开着时没有对白挡着")
	_check((view.get_node("Root/Inset") as TextureRect).texture == inset_tex, "回忆：画中画显示的是盖子")
	_check(not StoryFlagManager.has_flag(&"courtyard_03.box_fragment_taken"), "回忆：只看画中画还没收下")
	view.request_collect()
	_check(await _until(func() -> bool: return dialogue.is_showing(), 300), "回忆：收下后有一句")
	_check(StoryFlagManager.has_flag(&"courtyard_03.box_fragment_taken"), "回忆：再按一下收下第三块碎片")
	_check(MemoryManager.get_current_stage(TRUNK) == 2, "回忆：梦奁【箱子碎片】推进到第三块")
	_check(not view.is_open(), "回忆：收下后画中画收起")
	await _pump_dialogue(dialogue)
	_check(not dialogue.is_showing(), "回忆：说明放完")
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
	_check(is_equal_approx((level.get_node("Lanterns/LanternOne/Art") as Node2D).position.x,
		director.LANTERN_SETTLED_SHIFT_X), "回忆之后灯笼挪开，给墙下箱子腾地方")
	_check(box_spot.monitorable, "回忆之后墙下箱子可以交互")
	_check(level.get_node("Props/WestWall/BoxSkeleton").visible
		and not level.get_node("Props/WestWall/BoxAssembled").visible, "拼之前墙下只有底座 + 后板")

	# --- 拼箱子 ---
	p.global_position = Vector2(6950.0, 559.0)
	await _wait_frames(2)
	box_spot.interact(p)
	_check(await _until(func() -> bool: return box_ui.is_open(), 300, dialogue), "先一句念头，再翻出拼箱界面")
	await _wait_frames(40)
	_check(box_ui.get_puzzle().get_post_material() != null, "拼箱界面用暗夜风格")
	box_ui.get_puzzle().auto_solve()
	_check(await _until(func() -> bool: return not box_ui.is_open(), 900), "拼完界面收起")
	_check(StoryFlagManager.has_flag(director.FLAG_BOX_ASSEMBLED), "拼好记 Flag")
	_check(level.get_node("Props/WestWall/BoxAssembled").visible
		and not level.get_node("Props/WestWall/BoxSkeleton").visible, "墙下底座 + 后板换成拼好的箱子")

	# --- 站上去 → 记忆 → 撑不上去 → 家丁的脸 → 昏倒进游廊 ---
	memory.hold_seconds = 0.2
	memory.fade_in_seconds = 0.05
	memory.cut_black_seconds = 0.05
	var face_shown: Array[bool] = [false]
	var completed: Array[bool] = [false]
	var left_to: Array[String] = [""]
	director.guard_face_shown.connect(func() -> void: face_shown[0] = true)
	director.wall_attempt_completed.connect(func() -> void: completed[0] = true)
	level.level_left.connect(func(target: String) -> void: left_to[0] = target)
	box_spot.interact(p)
	await _wait_frames(4)
	_check(memory.is_playing(), "站上箱子进入母亲坐墙头的记忆")
	_check(absf(p.global_position.y - director.BOX_TOP_Y) < 4.0, "人站在箱顶上")
	_check(await _until(func() -> bool: return face_shown[0], 900, dialogue), "撑不上去之后，家丁的脸浮上墙头")
	var face: Node2D = level.get_node("Props/WestWall/GuardFace")
	_check(face.visible and face.modulate.a > 0.9, "家丁的脸看得见")
	_check(p.is_input_locked(), "整段演出锁着输入")
	_check(not WorldTimeManager.is_slow_time_active(), "不再自动觉醒神之力")
	_check(not lantern.visible and not tint.visible, "旧版的巡夜灯笼和慢时间颜色都不出现")
	_check(await _until(func() -> bool: return completed[0], 900, dialogue), "台词之后昏倒、整段收尾")
	_check(StoryFlagManager.has_flag(director.FLAG_WALL_ATTEMPT_FINISHED), "写下回程墙下完成 Flag")
	_check(level.get_node("Props/WestWall/BoxAssembled").visible
		and not level.get_node("Props/WestWall/BoxCollapsed").visible, "箱子完好，没有塌")
	await _wait_frames(2)
	_check(left_to[0] == "res://scenes/levels/hallway_chase.tscn", "昏倒后直接去游廊")
	level.queue_free()
	await _wait_frames(3)


func _test_c03_reload_after_wall() -> void:
	# 演完之后（例如读到 c03 的旧档）：箱子还在墙下、拼好的，不能再交互，暗处遮罩不显示。
	var level = (load(C03) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(4)
	_check(level.get_node("Props/WestWall/BoxAssembled").visible
		and not level.get_node("Props/WestWall/BoxSkeleton").visible, "读档：墙下箱子保持拼好")
	_check(not level.get_node("Props/WestWall/BoxSpot").monitorable, "读档：演完后箱子不能再交互")
	_check(not level.get_node("Props/WestWall/HideSpot").visible, "旧版躲藏暗处不显示")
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
