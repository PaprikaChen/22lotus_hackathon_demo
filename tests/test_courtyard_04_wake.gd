extends Node2D
## courtyard_04 开场醒来的冒烟测试：从游廊追逐吓晕过来（交接 Flag 在）时，
## 进关先黑屏，亮起后丽娘左右张望几步，再问方才是不是云游的影子；演完清掉
## Flag、还输入。没有交接 Flag 的正常进关什么都不演。
##
## headless 自动跑并退出（退出码 = 失败数）。

const LEVEL_SCENE := "res://scenes/levels/courtyard_04.tscn"
const FLAG_WAKE_PENDING := &"courtyard_04.wake_after_hallway_chase"

var _pass_count := 0
var _fail_count := 0
var _turn_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	# --- 1. 从游廊吓晕过来：黑屏 → 亮起 → 张望 → 丽娘的念头 ---
	WorldTimeManager.reset_state()
	StoryFlagManager.set_flag(FLAG_WAKE_PENDING)
	var level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	var body = level.get_node("Player")
	var fade = level.get_node("ScreenFade")
	var dialogue = level.get_node("DialogueBox")
	var director = level.get_node("StoryDirector")
	_check(fade.is_opaque(), "进关第一帧就是黑的")
	_check(not level.get_node("Bgm").playing, "本关背景音乐先关掉了")
	var spawn_x: float = level.get_node("SpawnPoint").position.x
	await _wait_frames(3)
	_check(absf(body.global_position.x - spawn_x) < 2.0, "醒在下一关的开头")
	_check(body.get_input_lock_sources().has(director.WAKE_LOCK), "醒来期间锁着输入")
	_turn_count = 0
	body.direction_changed.connect(_on_body_turned)
	var finished: Array[bool] = [false]
	director.wake_finished.connect(func() -> void: finished[0] = true)
	var woke: bool = await _until(func() -> bool: return finished[0], 900)
	body.direction_changed.disconnect(_on_body_turned)
	_check(woke and not fade.is_opaque(), "黑屏后亮起来")
	_check(_turn_count >= 3, "醒来后左右张望（转身 %d 次）" % _turn_count)
	_check(absf(body.global_position.x - spawn_x) < 80.0, "张望只挪几步，仍在开头")
	_check(dialogue.is_showing() and dialogue.get_current_text() == director.WAKE_LINE
		and dialogue._speaker_label.text == director.SPEAKER_LINIANG,
		"由丽娘问出是不是云游的影子")
	_check(not body.get_input_lock_sources().has(director.WAKE_LOCK), "演完还输入锁")
	_check(not StoryFlagManager.has_flag(FLAG_WAKE_PENDING), "演完清掉交接 Flag")
	dialogue.hide_box()
	level.queue_free()
	await _wait_frames(2)

	# --- 2. 正常进关：不演醒来 ---
	level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	body = level.get_node("Player")
	_check(not level.get_node("ScreenFade").is_opaque(), "正常进关不黑屏")
	_check(body.get_input_lock_sources().is_empty() and not level.get_node("DialogueBox").is_showing(),
		"正常进关不锁输入、不弹念头")

	print("[TEST:courtyard_04_wake] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _on_body_turned(_facing: int) -> void:
	_turn_count += 1


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:courtyard_04_wake] %s  %s" % ["PASS" if condition else "FAIL", label])


func _until(cond: Callable, max_frames: int = 600) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return bool(cond.call())


func _wait_frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
