extends Node
## courtyard_03 灯谜 + 墓前借火的回归（`[TEST:c03_riddle]` 行）。
##
## 覆盖：没火时香炉点不燃；三则灯谜配置合法；答错一次半红、两次全红 + 灯笼变红、错项划掉、
## 仍能答对；答对得碎片并逐则存 Flag；三块齐了照片居中；E / Esc 退回和离开；读档恢复；
## 墓前不借 / 借火、借到换持烛造型；有火没照片时不给点；都齐了才开三只香炉的近景，选错不点、选对进回忆。
##
## headless 自动跑并退出（退出码 = 失败数）。
## 截图（开窗跑）：Godot --path . res://tests/test_courtyard_03_riddle.tscn -- --out=C:/some/dir

const C03 := "res://scenes/levels/courtyard_03.tscn"
const Config := preload("res://scripts/globals/lantern_riddle_config.gd")
const CANDLE := preload("res://resources/sprite_frames/liniang_candle.tres")
const FLAGS: Array[StringName] = [
	&"courtyard_03.riddle_1_solved",
	&"courtyard_03.riddle_2_solved",
	&"courtyard_03.riddle_3_solved",
	&"courtyard_03.lanterns_changed",
	&"courtyard_03.fire_borrowed",
	&"courtyard_03.incense_memory_finished",
	&"courtyard_03.incense_memory_return_pending",
	&"courtyard_03.inspected.investigation_point_03",
	&"courtyard_03.inspected.old_vessels",
]

## 香炉近景里的几处（原画像素，以近景左上角为原点）。
const BURNER_2_AT := Vector2(365, 350)
const BURNER_AT := Vector2(530, 345)
const BURNER_3_AT := Vector2(625, 320)
const JARS_AT := Vector2(215, 330)

var _pass_count := 0
var _fail_count := 0
var _out := ""
var _level: Node
var _player: Node2D
var _dialogue: Node
var _puzzle: Control
var _actor: AnimatedSprite2D


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
			DirAccess.make_dir_recursive_absolute(_out)
	if DisplayServer.get_name() == "headless" or not _out.is_empty():
		_run.call_deferred()


func _run() -> void:
	WorldTimeManager.reset_state()
	for flag in FLAGS:
		StoryFlagManager.clear_flag(flag)
	StoryFlagManager.set_flag(&"courtyard_03.scare.mother_willow")  # 突脸会锁玩家，这里不测它
	_check(Config.RIDDLES.size() == 3, "三则灯谜")
	for riddle: Dictionary in Config.RIDDLES:
		_check(riddle["options"].size() == 3 and int(riddle["answer"]) in [0, 1, 2]
			and not String(riddle["verse"]).is_empty(), "谜面不空、三个选项、答案在范围内")
	await _load_level()
	await _test_no_fire()
	await _test_riddles()
	await _test_reload_partial()
	await _test_tomb()
	await _test_finish()
	await _test_burner()
	for flag in FLAGS:
		StoryFlagManager.clear_flag(flag)
	StoryFlagManager.clear_flag(&"courtyard_03.scare.mother_willow")
	print("[TEST:c03_riddle] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _test_no_fire() -> void:
	await _use("IncenseMemoryTrigger", 4435.0)
	_dialogue.advance()
	_check("该如何点燃" in _dialogue_text(), "没借到火：香炉提示点不燃（没看过 c01 字条就不提它）")
	await _close_dialogue()
	StoryFlagManager.set_flag(&"courtyard_01.incense_note_read")
	await _use("IncenseMemoryTrigger", 4435.0)
	_dialogue.advance()
	_check("引魂入梦" in _dialogue_text(), "看过 c01 字条：想起“引魂入梦”")
	await _close_dialogue()
	StoryFlagManager.clear_flag(&"courtyard_01.incense_note_read")
	_check(not _player.call(&"is_input_locked"), "关掉提示后能走")


func _test_riddles() -> void:
	await _use("LanternChangeTrigger", 7000.0)
	await _until(func() -> bool: return _puzzle.is_open() and not _puzzle.is_busy(), 4.0)
	_check(_puzzle.is_open() and _player.call(&"is_input_locked"), "打开灯谜界面、锁住玩家")
	await _shot("1_overview")

	await _click(_puzzle.get("_strips")[0])
	await _settled()
	_check(int(_puzzle.get("_current")) == 0, "真鼠标点字条：点进第一则")
	await _wait(0.9)
	await _shot("2_detail")
	_puzzle.leave_riddle()
	await _settled()
	_check(_puzzle.is_open(), "细看里退一层，回到三盏灯")
	_puzzle.enter_riddle(0)
	await _settled()
	await _wait(0.9)

	var answer := int(Config.RIDDLES[0]["answer"])
	var wrongs: Array = [0, 1, 2].filter(func(i: int) -> bool: return i != answer)
	await _click(_puzzle.get("_buttons")[wrongs[0]])
	_check(_puzzle.wrong_count(0) == 1, "真鼠标点选项：收到作答")
	await _wait(0.75)
	await _shot("3_a")
	await _wait(0.6)
	await _shot("3_half_middle")
	await _settled()
	await _shot("4_half")
	_check(_blood("half_blood") == 1.0 and _blood("full_blood") == 0.0, "答错一次：字条半红")
	_puzzle.choose(wrongs[0])
	_check(_puzzle.wrong_count(0) == 1, "划掉的选项不能再选")
	_puzzle.choose(wrongs[1])
	_check(not _puzzle.get("_buttons")[wrongs[1]].enabled, "错签不能再点")
	await _wait(1.2)
	for i in 3:
		await _shot("5_pour_%d" % i)
		await _wait(0.75)
	_check(float(_puzzle.get("_shake")[0]) > 0.3, "答错两次：灯笼在抖")
	var face_shown := func() -> bool:
		return _puzzle.get_node("Face").visible and _puzzle.get_node("Face").scale.x > 1.5
	await _until(face_shown, 3.0)
	_check(face_shown.call(), "血淌满后贴脸闪一下")
	_check(_puzzle.get_node("FaceSting").playing, "贴脸时惊吓音效在放")
	await get_tree().process_frame
	await _shot("5_pour_9_face")
	await _settled()
	await _wait(0.9)
	await _shot("6_full")
	_check(not _puzzle.get_node("Face").visible and not _puzzle.get_node("Black").visible, "贴脸和黑幕都收干净")
	_check(_blood("full_blood") == 1.0 and float(_puzzle.get("_shake")[0]) == 0.0, "抖完停住，字条全红")
	_check(not _puzzle.get("_buttons")[wrongs[0]].visible and not _puzzle.get("_buttons")[wrongs[1]].visible
		and _puzzle.get("_buttons")[answer].enabled, "错签都掉了，只剩对的那张能点")

	await _solve_current(0, true)
	_check(StoryFlagManager.has_flag(FLAGS[0]) and not StoryFlagManager.has_flag(FLAGS[3]),
		"错两次仍能答对，存下第一则")
	_check(_puzzle.get_node("Photo").is_piece_shown(0) and not _puzzle.get_node("Photo").is_piece_shown(1),
		"照片只多出第一块")
	await _shot("8_one_piece")
	# 真按键离开
	await _press(&"interact")
	await _until(func() -> bool: return not _player.call(&"is_input_locked"), 3.0)
	_check(not _puzzle.is_open() and not _player.call(&"is_input_locked"), "E 离开界面、还输入")
	await _wait(0.5)
	_check(not _puzzle.is_open(), "离开的那一下 E 不会又打开")


func _test_reload_partial() -> void:
	await _load_level()
	_check((_level.get_node("Lanterns/LanternOne/Art") as Sprite2D).texture.resource_path.ends_with("_change.png"),
		"读档：解过一则，字条仍垂着")
	await _use("LanternChangeTrigger", 7000.0)
	await _until(func() -> bool: return _puzzle.is_open() and not _puzzle.is_busy(), 4.0)
	_check(_puzzle.get_node("Photo").is_piece_shown(0), "读档：第一块碎片还在")
	_puzzle.enter_riddle(0)
	await _wait(0.2)
	_check(not _puzzle.is_busy(), "解过的那则点不进去")
	await _press(&"ui_cancel")
	await _until(func() -> bool: return not _player.call(&"is_input_locked"), 3.0)


func _test_tomb() -> void:
	await _use("InvestigationPoint03", 5425.0)
	await _advance_to_choice()
	await _shot("9_tomb_choice")
	_dialogue.select_choice(1)
	await _wait(0.2)
	_check(not StoryFlagManager.has_flag(FLAGS[4]) and _actor.sprite_frames != CANDLE, "不借：没有火")
	await _use("InvestigationPoint03", 5425.0)
	_check("借" in _dialogue_text(), "再看墓碑：直接问借不借")
	await _advance_to_choice()
	_dialogue.select_choice(0)
	await _wait(0.7)
	await _shot("10_borrowing")
	await _until(func() -> bool: return StoryFlagManager.has_flag(FLAGS[4]), 3.0)
	await _wait(0.2)
	_check(_actor.sprite_frames == CANDLE and _actor.is_playing(), "借到火：换成持烛造型")
	_check(_actor.animation == &"idle" and CANDLE.get_frame_count(&"idle") == 4
		and _idle_sheet().ends_with("liniang_Candle_idle.png"), "站着用持烛待机图，不是步行帧")
	var seen := {}
	var blinked := func() -> bool:
		seen[_actor.frame] = true
		return seen.size() == 4
	await _until(blinked, 3.0)
	_check(blinked.call(), "持烛待机四帧都播到（会眨眼）")
	_check(not _player.call(&"is_input_locked"), "借完能走")
	await _shot("11_carrying")
	Input.action_press(&"move_left")
	await _wait(0.3)
	_check(_actor.animation == &"walk" and _actor.sprite_frames == CANDLE, "走路也是持烛帧")
	Input.action_release(&"move_left")
	await _use("IncenseMemoryTrigger", 4435.0)
	_dialogue.advance()
	_check("哪一盏" in _dialogue_text(), "有火没照片：不知道该点哪件")
	await _close_dialogue()


func _test_finish() -> void:
	await _use("LanternChangeTrigger", 7000.0)
	await _until(func() -> bool: return _puzzle.is_open() and not _puzzle.is_busy(), 4.0)
	for i in [1, 2]:
		_puzzle.enter_riddle(i)
		await _settled()
		await _wait(0.9)
		await _shot("12_detail_%d" % (i + 1))
		await _solve_current(i, false)
	await _wait(1.0)
	await _shot("13_photo")
	_check(_puzzle.all_solved() and StoryFlagManager.has_flag(FLAGS[3]), "三则全解：照片拼齐并存档")
	_puzzle.continue_reveal()
	await _until(func() -> bool: return not _player.call(&"is_input_locked"), 3.0)
	_check(not _puzzle.is_open(), "看完照片回到庭院")
	await _load_level()
	_check(_actor.sprite_frames == CANDLE, "读档：仍持烛")


func _test_burner() -> void:
	await _use("IncenseMemoryTrigger", 4435.0)
	var view: Control = _level.get_node("LanternRiddle/View")
	await _wait(0.2)
	_check(view.get_node("Window").visible and view.get_node("Photo").visible, "有火有照片：打开香炉近景，照片在旁")
	await _shot("14_vessels")
	var caption: Node = _level.get_node("DialogueBox")
	await _click_vessel(view, JARS_AT)
	_check(view.get("_mode") == view.Mode.CHOOSING and not caption.is_showing(), "后面的罐子和花瓶只是布景，点了没反应")
	for wrong: Array in [["左边", BURNER_2_AT], ["右边", BURNER_3_AT]]:
		caption.clear_subtitle()
		await _click_vessel(view, wrong[1])
		_check(caption.get_current_text() == _level.get_node("StoryDirector").WRONG_BURNER_TEXT
			and view.get("_mode") == view.Mode.CHOOSING and not view.get("_lit"),
			"点%s那只香炉：说不是这只，不点燃，还能接着选" % wrong[0])
		await _shot("14_wrong_%s" % ("left" if wrong[1] == BURNER_2_AT else "right"))
	# 让本关当“当前场景”，换场时测试节点自己不被带走。
	get_tree().current_scene = _level
	await _click_vessel(view, BURNER_AT)
	_check(view.get("_mode") == view.Mode.BUSY and view.get("_flight") >= 0.0, "点照片上那只：送火")
	await _wait(1.6)
	await _shot("15_lit")
	var root := get_tree().root
	var arrived := func() -> bool:
		return root.get_children().any(func(n: Node) -> bool: return "incense_memory_v2" in n.scene_file_path)
	await _until(arrived, 8.0)
	_check(arrived.call(), "点燃香炉：进入香炉回忆")


# --- 工具 ----------------------------------------------------------------------

func _solve_current(index: int, shoot: bool) -> void:
	_puzzle.choose(int(Config.RIDDLES[index]["answer"]))
	await _wait(0.9)
	if shoot:
		await _shot("7_lit")
	await _until(func() -> bool: return _puzzle.get("_caption").visible, 4.0)
	if shoot:
		await _shot("7_piece")
	_puzzle.continue_reveal()
	await _wait(1.3)


func _idle_sheet() -> String:
	return (CANDLE.get_frame_texture(&"idle", 0) as AtlasTexture).atlas.resource_path


func _blood(stage: StringName) -> float:
	return float((_puzzle.get("_strip_mats")[0] as ShaderMaterial).get_shader_parameter(stage))


func _load_level() -> void:
	if _level != null:
		_level.queue_free()
		await get_tree().process_frame
	_level = (load(C03) as PackedScene).instantiate()
	get_tree().root.add_child(_level)
	_player = _level.get_node("Player")
	_dialogue = _level.get_node("DialogueBox")
	_puzzle = _level.get_node("LanternRiddle/Puzzle")
	_actor = _player.get_node("PlayerVisual/Sprite")
	await _wait(0.2)


func _use(prop: String, x: float) -> void:
	_player.global_position = Vector2(x, 559.0)
	await _wait(0.4)
	_level.get_node("Props/" + prop).interact(_player)
	await _wait(0.1)


func _dialogue_text() -> String:
	return _dialogue.get_current_text()


func _close_dialogue() -> void:
	for i in 6:
		if not _dialogue.is_showing():
			break
		_dialogue.advance()
		await _wait(0.05)


func _advance_to_choice() -> void:
	for i in 10:
		if _dialogue.is_choosing():
			return
		_dialogue.advance()
		await _wait(0.05)
	_check(false, "墓碑应当问要不要借火")


func _settled() -> void:
	await _until(func() -> bool: return not _puzzle.is_busy(), 6.0)


## 走真实 GUI 命中：上层有东西挡住点击就会失败。
func _click(target: Control) -> void:
	var at := target.get_global_transform_with_canvas() * (target.size * 0.5)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		get_viewport().push_input(event, true)
		await get_tree().process_frame


## `at` = 近景里的原画像素（以近景左上角为原点）。
func _click_vessel(view: Control, at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = view.get_global_transform_with_canvas() * (view.CORNER + at * view.SCALE)
	event.global_position = event.position
	get_viewport().push_input(event, true)
	await _wait(0.1)


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _wait(0.1)
	Input.action_release(action)


func _until(condition: Callable, limit: float) -> void:
	var stop := Time.get_ticks_msec() + int(limit * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < stop:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(tag: String) -> void:
	if _out.is_empty():
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(tag + ".png"))


func _check(ok: bool, label: String) -> void:
	if ok:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:c03_riddle] %s — %s" % ["PASS" if ok else "FAIL", label])
