extends Node
## 博古架顺序谜题的冒烟测试：一开始没有「跳过谜题」，累计点错 3 次才淡入（错误之间点对几个不清零），
## 再点错不重新淡入；鼠标点它 → 走正常完成那条路（落 Flag、还输入、放出信、按钮收掉）；
## 不跳过照样能按顺序解开，按钮从头到尾不出现。
##
## headless 自动跑并退出（退出码 = 失败数）。开窗跑并带 `-- --out=<目录>` 时存截图。

const INTERIOR_01_SCENE := "res://scenes/levels/interior_01.tscn"
const FLAG_SHELF_SOLVED := &"interior_01.shelf_puzzle_solved"
const FLAG_MIRROR_SEEN := &"interior_01.mirror_memory_seen"

var _pass_count := 0
var _fail_count := 0
var _out := ""
var _level: Node = null
var _puzzle: SequencePuzzle = null
var _button: Button = null
var _items: Array[SequencePuzzleItem] = []


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	_run.call_deferred()


func _run() -> void:
	# --- 1. 点错 3 次才出现 ---
	await _start_puzzle()
	var body: Node = _level.get_node("Player")
	_check(_puzzle.is_armed() and not _button.visible, "谜题一开始没有「跳过谜题」")
	await _shot("0_start")
	_items[1].select()
	await _frames(2)
	_check(_puzzle.get_mistakes() == 1 and not _button.visible, "点错 1 次：还没有")
	_items[0].select()
	_items[1].select()
	_check(_puzzle.get_progress() == 2 and _puzzle.get_mistakes() == 1, "中间点对两个，错误次数不清零")
	_items[4].select()
	await _frames(2)
	_check(_puzzle.get_mistakes() == 2 and not _button.visible, "点错 2 次：还没有")
	await _shot("1_two_mistakes")
	_items[3].select()
	await _frames(2)
	_check(_button.visible and not _button.disabled and _button.modulate.a < 0.5, "点错 3 次：「跳过谜题」开始淡入")
	await get_tree().create_timer(0.9).timeout
	_check(_button.modulate.a > 0.99, "淡入完")
	await _shot("2_three_mistakes")
	_items[2].select()
	await _frames(2)
	_check(_button.visible and _button.modulate.a > 0.99, "再点错：一直在，不重新淡入")

	# --- 2. 鼠标点它 = 正常解开 ---
	_check(not body.get_input_lock_sources().is_empty(), "解谜期间锁着输入")
	await _click(_button.get_global_rect().get_center())
	_check(_puzzle.is_solved() and StoryFlagManager.has_flag(FLAG_SHELF_SOLVED), "点「跳过谜题」：谜题解开、落 Flag")
	_check(not _button.visible and body.get_input_lock_sources().is_empty(), "按钮收掉、还输入")
	_check((_level.get_node("Props/LetterPoint") as Area2D).collision_layer != 0, "信放出来了")
	_level.queue_free()
	await _frames(2)

	# --- 3. 自己解开：按钮不出现 ---
	await _start_puzzle()
	var seen := false
	for item in _items:
		item.select()
		await _frames(1)
		seen = seen or _button.visible
	_check(_puzzle.is_solved() and _puzzle.get_mistakes() == 0 and not seen, "一次按对：按钮从头到尾没出现")
	_level.queue_free()
	await _frames(2)

	print("[TEST:interior_01_shelf] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _start_puzzle() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.reset()
	StoryFlagManager.set_flag(FLAG_MIRROR_SEEN)
	_level = (load(INTERIOR_01_SCENE) as PackedScene).instantiate()
	add_child(_level)
	await _frames(3)
	_puzzle = _level.get_node("ShelfPuzzle/Puzzle")
	_button = _level.get_node("ShelfPuzzleSkipUI/Root/SkipButton")
	_items.clear()
	for path in _puzzle.items:
		_items.append(_puzzle.get_node(path))
	var trigger: Interactable = _level.get_node("ShelfPuzzle/ShelfTrigger")
	var player := _level.get_node("Player") as Node2D
	player.global_position.x = trigger.global_position.x
	await _frames(3)
	trigger.interact(player)
	await get_tree().create_timer(0.7).timeout


## 真的走一遍 GUI 点击，顺便验证对话框没有挡在按钮上面。
func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		get_viewport().push_input(event, true)
		await _frames(2)


func _shot(shot_name: String) -> void:
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out + shot_name + ".png")


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:interior_01_shelf] %s  %s" % ["PASS" if condition else "FAIL", label])


func _frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
