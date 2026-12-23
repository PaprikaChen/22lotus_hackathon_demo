extends Node2D
## 铜镜画中画的冒烟测试：没看铜镜之前「查看架子」关着；走到镜子在画面偏右的位置
## 镜面闪一次反光（只闪一次、落 Flag）；调查铜镜 → 锁输入 → 第一帧 → 交叉淡化成
## 第二帧 → 才出字幕 → 关字幕收画中画、还输入 → 落 Flag、放开架子解谜；
## 读档照 Flag 恢复；架子解开后铜镜调查点也关掉。
##
## headless 自动跑并退出（退出码 = 失败数）。

const INTERIOR_01_SCENE := "res://scenes/levels/interior_01.tscn"
const FLAG_MIRROR_SEEN := &"interior_01.mirror_memory_seen"
const FLAG_GLINT_SEEN := &"interior_01.mirror_glint_seen"
const FLAG_SHELF_SOLVED := &"interior_01.shelf_puzzle_solved"

var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.reset()

	# --- 1. 初次进关 ---
	var level := _spawn_level()
	await _wait_frames(3)
	var body: Node2D = level.get_node("Player")
	var director: Node = level.get_node("StoryDirector")
	var trigger: Interactable = level.get_node("ShelfPuzzle/ShelfTrigger")
	var mirror: Interactable = level.get_node("Props/MirrorPoint")
	var glint: Node2D = level.get_node("Props/MirrorGlint")
	var view: CanvasLayer = level.get_node("MirrorInsetView")
	var dialogue: Node = level.get_node("DialogueBox")
	_check(not _area_on(trigger), "没看铜镜之前「查看架子」关着")
	_check(_area_on(mirror), "铜镜调查点开着")
	_check(not glint.has_played(), "进关时反光还没播")

	# --- 2. 反光：远处不闪，镜子在画面偏右时闪一次 ---
	body.global_position.x = glint.global_position.x - 900.0
	await _wait_frames(3)
	_check(not glint.has_played(), "离镜子还远不闪")
	body.global_position.x = glint.global_position.x - 250.0
	await _wait_frames(3)
	_check(glint.is_playing(), "镜子在画面偏右时闪一道光")
	_check(StoryFlagManager.has_flag(FLAG_GLINT_SEEN), "反光播过落 Flag")
	_check(body.get_input_lock_sources().is_empty(), "反光不锁玩家")
	_check(await _until(func() -> bool: return not glint.is_playing(), 300), "反光自己收掉")

	# --- 3. 调查铜镜：第一帧 → 第二帧 → 字幕 → 收起 → 放开架子 ---
	view.set(&"fade_seconds", 0.1)
	view.set(&"hold_seconds", 0.4)
	view.set(&"crossfade_seconds", 0.3)
	mirror.interact(body)
	await _wait_frames(2)
	_check(body.get_input_lock_sources().has(director.MIRROR_LOCK), "看画中画时锁输入")
	_check(view.call("is_open"), "画中画弹出")
	_check(await _until(func() -> bool: return view.call("get_frame_index") == 0, 120), "先放第一帧")
	_check(not dialogue.is_showing(), "第一帧时还没有字幕")
	_check(await _until(func() -> bool: return view.call("get_frame_index") == 1, 300), "过一会儿换成第二帧")
	_check(await _until(func() -> bool: return dialogue.is_showing(), 60)
		and dialogue.get_current_text() == director.MIRROR_LINE, "换成第二帧后出字幕")
	_check(view.call("is_open"), "字幕期间画中画还在")
	_check(not _area_on(trigger), "字幕关掉之前架子还关着")
	var done: bool = await _until(func() -> bool:
		return not view.call("is_open") and body.get_input_lock_sources().is_empty(), 600, dialogue)
	_check(done, "关掉字幕收起画中画、还输入")
	_check(StoryFlagManager.has_flag(FLAG_MIRROR_SEEN), "落下看过铜镜的 Flag")
	_check(_area_on(trigger), "看完铜镜「查看架子」开放")

	# 再调查一次照样能看，后果不重复。
	mirror.interact(body)
	await _wait_frames(2)
	_check(view.call("is_open"), "再调查铜镜照样重播")
	done = await _until(func() -> bool:
		return not view.call("is_open") and body.get_input_lock_sources().is_empty(), 900, dialogue)
	_check(done and _area_on(trigger), "重播看完一切照旧")
	level.queue_free()
	await _wait_frames(2)

	# --- 3b. 真实流程：站在镜子前按 E（走玩家自己的交互检测），看完不离开，
	# 直接往右挪到架子中间——「查看架子」必须成为当前目标。
	StoryFlagManager.reset()
	level = _spawn_level()
	await _wait_frames(3)
	body = level.get_node("Player")
	trigger = level.get_node("ShelfPuzzle/ShelfTrigger")
	mirror = level.get_node("Props/MirrorPoint")
	view = level.get_node("MirrorInsetView")
	dialogue = level.get_node("DialogueBox")
	view.set(&"fade_seconds", 0.1)
	view.set(&"hold_seconds", 0.2)
	view.set(&"crossfade_seconds", 0.2)
	var detector: InteractionDetector = body.get_node("InteractionDetector")
	body.global_position.x = mirror.global_position.x
	await _wait_frames(4)
	_check(detector.get_current_target() == mirror, "站在镜子前，当前目标是铜镜")
	Input.action_press(&"interact")
	await _wait_frames(2)
	Input.action_release(&"interact")
	_check(view.call("is_open"), "按 E 打开铜镜画中画")
	done = await _until(func() -> bool:
		return not view.call("is_open") and body.get_input_lock_sources().is_empty(), 900, dialogue)
	_check(done and _area_on(trigger), "看完铜镜架子开放")
	await _wait_frames(3)
	body.global_position.x = trigger.global_position.x
	await _wait_frames(4)
	_check(detector.get_current_target() == trigger, "没离开范围直接走到架子中间，提示「查看架子」")

	# --- 4. 读档：Flag 在，架子开着，反光不再播 ---
	level = _spawn_level()
	await _wait_frames(3)
	body = level.get_node("Player")
	trigger = level.get_node("ShelfPuzzle/ShelfTrigger")
	glint = level.get_node("Props/MirrorGlint")
	_check(_area_on(trigger), "读档：看过铜镜，架子照样开放")
	body.global_position.x = glint.global_position.x - 250.0
	await _wait_frames(3)
	_check(not glint.is_playing(), "读档：反光不再播")
	level.queue_free()
	await _wait_frames(2)

	# --- 5. 只看过反光、没调查铜镜：反光不重播，架子仍关着 ---
	StoryFlagManager.reset()
	StoryFlagManager.set_flag(FLAG_GLINT_SEEN)
	level = _spawn_level()
	await _wait_frames(3)
	body = level.get_node("Player")
	glint = level.get_node("Props/MirrorGlint")
	body.global_position.x = glint.global_position.x - 250.0
	await _wait_frames(3)
	_check(not glint.is_playing(), "反光只在第一次路过时播")
	_check(not _area_on(level.get_node("ShelfPuzzle/ShelfTrigger")), "没调查铜镜，架子仍关着")
	level.queue_free()
	await _wait_frames(2)

	# --- 6. 架子已解开：铜镜跟着架子不在了 ---
	StoryFlagManager.set_flag(FLAG_MIRROR_SEEN)
	StoryFlagManager.set_flag(FLAG_SHELF_SOLVED)
	level = _spawn_level()
	await _wait_frames(3)
	_check(not _area_on(level.get_node("Props/MirrorPoint")), "架子解开后铜镜调查点关掉")
	_check(not _area_on(level.get_node("ShelfPuzzle/ShelfTrigger")), "架子解开后「查看架子」关着")
	level.queue_free()
	await _wait_frames(2)

	print("[TEST:interior_01_mirror] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _spawn_level() -> Node:
	var level := (load(INTERIOR_01_SCENE) as PackedScene).instantiate()
	add_child(level)
	return level


func _area_on(area: Area2D) -> bool:
	return area.monitorable and area.collision_layer != 0


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:interior_01_mirror] %s  %s" % ["PASS" if condition else "FAIL", label])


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
