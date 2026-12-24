extends Node2D
## courtyard_01 野猫 + 西墙（第一次尝试）的冒烟测试（`[TEST:c01_wall]` 行）。
##
## 覆盖：
##   · 新开局：本关 BGM 关着；回头陷阱不生效、旋锁门只给念头不翻锁；
##     墙下固定着箱子的底座 + 后板；大木板躺在墙下但还不能踩
##   · 野猫一幕：锁输入 → 演完还输入 → 只演一次
##   · 调查墙根 → 梦奁【山鸟刻记】、大木板可以踩
##   · 踩上大木板 → 木板裂开 → 家丁限时：超时 = 选错 → 被抓演出 → 送回关卡开头
##     （木板回到原样）→ 走回去再踩，先给猫叫提示 → 学猫叫过关
##   · 家丁走远：墙下留着最大那块木板；没捡之前陷阱不生效、门只给念头
##   · 捡木板：按 E → 画中画（锁输入）→ 再按一下 → 梦奁【箱子碎片】（阶段 0）、
##     梦奁用法提示、收尾念头、陷阱生效、门能翻出锁
##   · 读档恢复：木板已收走只剩碎木头、陷阱生效；没捡就存档 → 木板还在、陷阱不生效
##
## headless 自动跑并退出（退出码 = 失败数）。

const LEVEL_SCENE := "res://scenes/levels/courtyard_01.tscn"
const FLAGS: Array[StringName] = [
	&"courtyard_01.cat_encountered",
	&"courtyard_01.wall_examined",
	&"courtyard_01.wall_attempt_finished",
	&"courtyard_01.inner_gate_unlocked",
	&"courtyard_01.guard_caught_once",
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
	await _test_full_flow()
	await _test_restored()
	await _test_restored_before_pickup()
	print("[TEST:c01_wall] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _test_full_flow() -> void:
	var level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var p: Player = level.get_node("Player")
	var director = level.get_node("StoryDirector")
	var dialogue = level.get_node("DialogueBox")
	var trap: BacktrackTrap = level.get_node("Props/InnerGateTrap")
	var lock: RotaryLockUI = level.get_node("RotaryLock")
	var wall_spot: Interactable = level.get_node("Props/WestWall/WallSpot")
	var fragment: Interactable = level.get_node("Props/WestWall/BigFragment")
	var fragment_art: CanvasItem = level.get_node("Props/WestWall/BigFragment/Visual")
	var broken: CanvasItem = level.get_node("Props/WestWall/BoxCollapsed")
	var caught = level.get_node("Cutscenes/GuardCaught")

	# --- 新开局 ---
	_check(not level.get_node("Bgm").playing, "本关背景音乐先关掉了")
	_check(level.get_node("Props/WestWall/BoxSkeleton").visible, "墙下固定着箱子的底座 + 后板")
	_check(not trap.is_armed(), "西墙这段之前回头陷阱不生效")
	p.global_position = Vector2(InnerGateLockConfig.TRAP_ACTIVATE_X + 50.0, 559.0)
	await _wait_frames(3)
	_check(not trap.is_activated(), "西墙这段之前走到尾部也不触发陷阱")
	level.get_node("Props/ToNextLevel").interact(p)
	await _wait_frames(1)
	_check(not lock.is_open() and dialogue.is_showing()
		and dialogue.get_current_text() == director.LOCKED_GATE_THOUGHT,
		"西墙这段之前按门只给念头，不翻出锁")
	dialogue.hide_box()
	_check(fragment.visible and not fragment.monitorable, "大木板躺在墙下，但调查墙根前还不能踩")

	# --- 野猫 ---
	var cat_done: Array[bool] = [false]
	director.cat_scene_finished.connect(func() -> void: cat_done[0] = true)
	p.global_position = Vector2(2150.0, 559.0)
	await _wait_frames(3)
	_check(p.get_input_lock_sources().has(director.CAT_LOCK), "野猫一幕锁住输入")
	_check(await _until(func() -> bool: return cat_done[0], 600, dialogue), "野猫一幕演完")
	_check(dialogue.get_current_text() == director.CAT_THOUGHT, "丽娘说野猫嚣张")
	dialogue.hide_box()
	_check(not p.is_input_locked(), "野猫演完还输入")
	cat_done[0] = false
	p.global_position = Vector2(1900.0, 559.0)
	await _wait_frames(3)
	p.global_position = Vector2(2150.0, 559.0)
	await _wait_frames(3)
	_check(not cat_done[0] and not p.is_input_locked(), "野猫只演一次")

	# --- 调查墙根 ---
	p.global_position = Vector2(7080.0, 559.0)
	await _wait_frames(2)
	wall_spot.interact(p)
	_check(StoryFlagManager.has_flag(director.FLAG_WALL_EXAMINED), "调查墙根记 Flag")
	_check(MemoryManager.has_memory(&"mountain_bird_mark"), "梦奁获得【山鸟刻记】")
	await _pump_dialogue(dialogue)
	await _wait_frames(3)
	_check(fragment.monitorable, "调查墙根后大木板可以踩")

	# --- 第一次：踩上去 → 裂开 → 家丁，放着不选（超时 = 选错）---
	director.guard_choice_seconds = 0.3
	var failures: Array[int] = [0]
	var back: Array[bool] = [false]
	var completed: Array[bool] = [false]
	director.guard_failed.connect(func() -> void: failures[0] += 1)
	director.sent_back.connect(func() -> void: back[0] = true)
	director.wall_attempt_completed.connect(func() -> void: completed[0] = true)
	fragment.interact(p)
	await _wait_frames(4)
	_check(absf(p.global_position.y - director.FRAGMENT_TOP_Y) < 4.0, "人站在大木板上")
	_check(p.get_input_lock_sources().has(director.WALL_LOCK), "整段演出锁输入")
	_check(await _until(func() -> bool: return dialogue.is_choosing(), 900, dialogue), "家丁事件进入二选一")
	_check(not fragment_art.visible and broken.visible, "家丁来时木板已经裂开")
	_check(await _until(func() -> bool: return failures[0] == 1, 900, dialogue), "超时不选算选错")
	_check(absf(p.global_position.y - 599.0) < 6.0, "人摔回地面")
	_check(await _until(func() -> bool: return caught.is_playing(), 300, dialogue), "选错后播被家丁抓住的演出")
	_check(await _until(func() -> bool: return back[0], 900), "演完送回")
	_check(absf(p.global_position.x - level.get_node("SpawnPoint").global_position.x) < 4.0,
		"被抓后回到关卡开头")
	_check(not p.is_input_locked(), "回到开头后还输入")
	_check(fragment_art.visible and not broken.visible and fragment.monitorable, "木板回到原样，还能再踩")
	_check(not StoryFlagManager.has_flag(director.FLAG_WALL_ATTEMPT_FINISHED), "失败不写完成 Flag")

	# --- 第二次：走回去再踩，先有猫叫提示，选学猫叫 ---
	p.global_position = Vector2(6950.0, 559.0)
	await _wait_frames(3)
	var hint_seen: Array[bool] = [false]
	var box_hint_seen: Array[bool] = [false]
	var closing_seen: Array[bool] = [false]
	var on_line := func(line: String) -> void:
		if line.contains("猫叫"):
			hint_seen[0] = true
		if line.contains("Tab"):
			box_hint_seen[0] = true
		if line.contains("找齐其余几块"):
			closing_seen[0] = true
	dialogue.line_shown.connect(on_line)
	fragment.interact(p)
	_check(await _until(func() -> bool: return dialogue.is_choosing(), 900, dialogue), "重来时家丁再问一次")
	_check(hint_seen[0], "重来时先给一声猫叫提示")
	dialogue.select_choice(0)
	_check(await _until(func() -> bool: return completed[0], 900, dialogue), "学猫叫过关、家丁走远")
	await _wait_frames(3)
	_check(failures[0] == 1, "过关那次不算失败")
	_check(StoryFlagManager.has_flag(director.FLAG_WALL_ATTEMPT_FINISHED), "写下西墙这段完成 Flag")
	_check(not MemoryManager.has_memory(&"travel_trunk_fragment"), "家丁走远时木板还没收进梦奁")
	_check(not trap.is_armed(), "木板没收下之前回头陷阱不生效")
	_check(not p.is_input_locked(), "家丁走远后还输入，自己去捡")
	var pickup: Interactable = level.get_node("Props/WestWall/FragmentPickup")
	_check(pickup.visible and pickup.monitorable and not fragment.visible and broken.visible,
		"墙下留着碎木头和能捡的最大那块")

	# --- 没捡就去门：只给念头，不翻锁 ---
	level.get_node("Props/ToNextLevel").interact(p)
	await _wait_frames(2)
	_check(not lock.is_open() and dialogue.get_current_text() == director.FRAGMENT_REMINDER,
		"木板没收下，门只给一句念头")
	dialogue.hide_box()

	# --- 捡木板：鼠标点木板（和按 E 同一套条件）→ 画中画 → 再按一下 → 收进梦奁 ---
	var collected: Array[bool] = [false]
	director.fragment_collected.connect(func() -> void: collected[0] = true)
	var view: CanvasLayer = pickup.get_inset_view()
	var visual: Sprite2D = pickup.get_node("Visual")
	p.global_position = Vector2(pickup.global_position.x + 40.0, pickup.global_position.y)
	p.velocity = Vector2.ZERO
	await _wait_frames(6)
	var detector: InteractionDetector = p.get_node("InteractionDetector") as InteractionDetector
	_check(detector.get_current_target() == pickup, "站到木板旁边，提示对着木板")
	_click(visual.get_global_transform_with_canvas() * visual.get_rect().get_center())
	await _wait_frames(2)
	_check(view.is_open(), "鼠标点木板弹出画中画")
	_check(p.is_input_locked(), "画中画开着时锁输入")
	_check(not MemoryManager.has_memory(&"travel_trunk_fragment"), "只看画中画还没收下")
	view.request_collect()
	_check(await _until(func() -> bool: return collected[0], 900, dialogue), "再按一下收下、提示放完")
	dialogue.line_shown.disconnect(on_line)
	await _wait_frames(3)
	_check(MemoryManager.has_memory(&"travel_trunk_fragment")
		and MemoryManager.get_current_stage(&"travel_trunk_fragment") == 0, "梦奁获得【箱子碎片】第一块")
	_check(not view.is_open(), "收下后画中画收起")
	_check(box_hint_seen[0], "收进梦奁时给一次梦奁用法提示")
	_check(closing_seen[0], "收尾念头：要是能找齐其余几块")
	_check(not pickup.visible and not pickup.monitorable and broken.visible, "木板收走，只剩碎木头")
	_check(trap.is_armed(), "木板收下后回头陷阱生效")
	_check(not p.is_input_locked(), "收尾后还输入")

	# --- 门：现在能翻出锁 ---
	level.get_node("Props/ToNextLevel").interact(p)
	await _wait_frames(2)
	_check(lock.is_open(), "之后按门翻出三重旋锁")
	lock.close()
	level.queue_free()
	await _wait_frames(3)


func _test_restored() -> void:
	var level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(4)
	_check(level.get_node("Props/WestWall/BoxCollapsed").visible
		and not level.get_node("Props/WestWall/BigFragment").visible, "读档：只剩碎木头")
	_check(level.get_node("Props/WestWall/BoxSkeleton").visible, "读档：底座 + 后板还在墙下")
	_check(not level.get_node("Props/WestWall/BigFragment").monitorable, "读档：木板不能再踩")
	_check(not level.get_node("Props/WestWall/FragmentPickup").visible, "读档：木板已收下，不再出现")
	_check(level.get_node("Props/InnerGateTrap").is_armed(), "读档：回头陷阱生效")
	_check(not level.get_node("Player").is_input_locked(), "读档：不重演任何东西")
	level.queue_free()
	await _wait_frames(2)


## 家丁走了、木板还没捡就存了档：读回来木板还在墙下等着捡，陷阱不生效。
func _test_restored_before_pickup() -> void:
	MemoryManager.reset()
	var level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(4)
	var pickup: Interactable = level.get_node("Props/WestWall/FragmentPickup")
	_check(pickup.visible and pickup.monitorable, "读档（没捡）：木板还在墙下")
	_check(not level.get_node("Props/InnerGateTrap").is_armed(), "读档（没捡）：回头陷阱不生效")

	# 收下木板后的「按 Tab 打开梦奁」：字一出来直接按 Tab 就开，合上之后才出收尾念头。
	var p: Player = level.get_node("Player")
	var director = level.get_node("StoryDirector")
	var dialogue = level.get_node("DialogueBox")
	var box = (load("res://scenes/ui/memory_box_ui.tscn") as PackedScene).instantiate()
	box.name = "MemoryBoxUI"  # 独立运行时由 LevelBase 现装
	box.set_player(p)
	level.add_child(box)
	director.call("_on_fragment_collected", p)
	await _wait_frames(2)
	_check(dialogue.get_current_text() == director.MEMORY_BOX_HINT, "收下后出梦奁提示")
	await _press_tab()
	_check(box.is_open() and not dialogue.is_showing(), "提示一出来按 Tab 就打开梦奁")
	await _press_tab()
	_check(not box.is_open() and dialogue.get_current_text() == director.CLOSING_THOUGHT.get_slice("\n", 0),
		"合上梦奁再出收尾念头")
	await _press_tab()
	_check(not box.is_open() and dialogue.is_showing(), "收尾念头是普通台词，按 Tab 打不开")
	await _pump_dialogue(dialogue)
	await _wait_frames(2)
	_check(not p.is_input_locked() and not get_tree().paused, "放完还输入")
	level.queue_free()
	await _wait_frames(2)


# --- 工具 ----------------------------------------------------------------------

func _press_tab() -> void:
	Input.action_press(&"open_memory_box")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(&"open_memory_box")
	await get_tree().process_frame
	await get_tree().process_frame


func _pump_dialogue(dialogue: Node, max_frames: int = 300) -> void:
	for i in max_frames:
		if not dialogue.is_showing():
			return
		if not dialogue.is_choosing() and i % 3 == 0:
			dialogue.advance()
		await get_tree().physics_frame


## 等条件成立；给了 dialogue 就顺手推进台词（选择态不碰）。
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
	print("[TEST:c01_wall] %s  %s" % ["PASS" if condition else "FAIL", label])


## 在视口坐标点一下鼠标左键（按下 + 松开），走完整的 GUI / unhandled 输入流程。
func _click(viewport_pos: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = viewport_pos
	down.global_position = viewport_pos
	get_viewport().push_input(down, true)
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	get_viewport().push_input(up, true)


func _wait_frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
