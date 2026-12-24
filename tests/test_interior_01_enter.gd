extends Node2D
## 主屋进门转场的冒烟测试：courtyard_04 破窗选“是” → 锁输入、黑幕渐进、写交接
## Flag、去 interior_01；interior_01 带交接 Flag 进关 → 第一帧全黑、锁输入、
## 停一拍后渐亮，亮完清 Flag、还输入。选“否”和不带 Flag 的正常进关什么都不演。
##
## headless 自动跑并退出（退出码 = 失败数）。

const COURTYARD_04_SCENE := "res://scenes/levels/courtyard_04.tscn"
const INTERIOR_01_SCENE := "res://scenes/levels/interior_01.tscn"
const FLAG_ENTER_FADE := &"interior_01.enter_fade_pending"

var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.reset()

	# --- 1. courtyard_04 破窗：选“否”什么都不发生 ---
	var level = (load(COURTYARD_04_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var body = level.get_node("Player")
	var fade = level.get_node("ScreenFade")
	var dialogue = level.get_node("DialogueBox")
	var director = level.get_node("StoryDirector")
	var window: Interactable = level.get_node("Props/BrokenWindowInvestigation")
	var left_to: Array[String] = [""]
	level.level_left.connect(func(target: String) -> void: left_to[0] = target)
	window.interact(body)
	_check(await _until(func() -> bool: return dialogue.is_choosing(), 600, dialogue), "破窗问要不要翻进去")
	dialogue.select_choice(1)
	await _wait_frames(3)
	_check(not fade.is_opaque() and not fade.is_fading(), "选“否”不黑屏")
	_check(not body.get_input_lock_sources().has(director.WINDOW_LOCK), "选“否”不锁输入")
	_check(left_to[0].is_empty() and not StoryFlagManager.has_flag(FLAG_ENTER_FADE), "选“否”不离关、不写 Flag")

	# --- 2. 选“是”：锁输入 → 黑幕渐进 → 写 Flag → 去主屋 ---
	window.interact(body)
	_check(await _until(func() -> bool: return dialogue.is_choosing(), 600, dialogue), "再问一次")
	dialogue.select_choice(0)
	await _wait_frames(2)
	_check(body.get_input_lock_sources().has(director.WINDOW_LOCK), "翻窗期间锁着输入")
	_check(fade.is_fading() and not fade.is_opaque(), "黑幕是渐进的，不是一下黑")
	_check(left_to[0].is_empty(), "黑透之前不切关")
	var left: bool = await _until(func() -> bool: return not left_to[0].is_empty(), 600)
	_check(left and left_to[0] == INTERIOR_01_SCENE, "黑透后去 interior_01")
	_check(fade.is_opaque(), "切关时屏幕是全黑的")
	_check(StoryFlagManager.has_flag(FLAG_ENTER_FADE), "写下交接 Flag")
	level.queue_free()
	await _wait_frames(2)

	# --- 3. interior_01 带交接 Flag：先黑 → 停一拍 → 渐亮 ---
	level = (load(INTERIOR_01_SCENE) as PackedScene).instantiate()
	add_child(level)
	body = level.get_node("Player")
	fade = level.get_node("MemoryFade")
	director = level.get_node("StoryDirector")
	_check(fade.is_opaque(), "进主屋第一帧就是黑的")
	var finished: Array[bool] = [false]
	director.enter_finished.connect(func() -> void: finished[0] = true)
	await _wait_frames(3)
	_check(body.get_input_lock_sources().has(director.ENTER_LOCK), "亮起之前锁着输入")
	_check(fade.is_opaque(), "先在黑里停一拍")
	var saw_fading: Array[bool] = [false]
	var entered: bool = await _until(func() -> bool:
		if fade.is_fading():
			saw_fading[0] = true
		return finished[0], 600)
	_check(entered and saw_fading[0] and not fade.is_opaque(), "黑幕渐出，露出屋内")
	_check(not body.get_input_lock_sources().has(director.ENTER_LOCK), "亮完还输入")
	_check(not StoryFlagManager.has_flag(FLAG_ENTER_FADE), "亮完清掉交接 Flag")
	level.queue_free()
	await _wait_frames(2)

	# --- 4. interior_01 正常进关（读档 / 直接开）：不黑屏 ---
	level = (load(INTERIOR_01_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	body = level.get_node("Player")
	_check(not level.get_node("MemoryFade").is_opaque(), "没有交接 Flag 不黑屏")
	_check(body.get_input_lock_sources().is_empty(), "没有交接 Flag 不锁输入")

	# --- 5. 最右侧的床挡住人：走不进去、退得回来，旧存档站在床里也会被挤回左边 ---
	var bed_left: float = level.get_node("Background/Room/Bed/Frame").global_position.x
	body.global_position = Vector2(bed_left - 200.0, 560.0)
	Input.action_press(&"move_right")
	await _wait_frames(90)
	Input.action_release(&"move_right")
	var stop_x: float = body.global_position.x
	_check(stop_x > bed_left - 60.0 and stop_x < bed_left, "往右走到床边停住（%.0f）" % stop_x)
	Input.action_press(&"move_left")
	await _wait_frames(30)
	Input.action_release(&"move_left")
	_check(body.global_position.x < stop_x - 60.0, "从床边能往回走")
	for inside: float in [100.0, 300.0, 480.0]:
		body.velocity = Vector2.ZERO
		body.global_position = Vector2(bed_left + inside, 560.0)
		await _wait_frames(30)
		_check(body.global_position.x < bed_left and body.is_on_floor(),
			"旧存档站在床里 %.0f px 处：挤回床左边（%.0f）" % [inside, body.global_position.x])
	level.queue_free()
	await _wait_frames(2)

	print("[TEST:interior_01_enter] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:interior_01_enter] %s  %s" % ["PASS" if condition else "FAIL", label])


func _until(cond: Callable, max_frames: int = 600, dialogue: Node = null) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		if dialogue != null and dialogue.is_showing() and not dialogue.is_choosing() and i % 3 == 0:
			dialogue.advance()
		await get_tree().physics_frame
	return bool(cond.call())


func _wait_frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
