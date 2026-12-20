extends Node2D
## courtyard_02 石像暗格 → 药圃笔记的冒烟测试（`[TEST:c02_statue]` 行）。
##
## 覆盖：
##   · 按 E 看石像 → 画中画弹出、锁输入；暗格没开时点纸卷无效
##   · 中途离开 → 画中画收起、还输入，暗格还合着
##   · 眉心外圈有提示光圈；点眉心 → 光圈收掉、下巴滑下去停住（不消失）、暗格露出 →
##     点纸卷 → 画中画收起、还输入 →
##     对白放笔记原文、铺纸张图、写 Flag；对白关掉后纸张图收起
##   · 读过之后再看：画中画直接是打开的样子
##   · 读档恢复：Flag 在 → 新开关卡暗格就是开的；Flag 不在 → 合着
##
## headless 自动跑并退出（退出码 = 失败数）。

const LEVEL_SCENE := "res://scenes/levels/courtyard_02.tscn"
const FLAG_NOTE := &"courtyard_02.herb_note_found"
const NOTE_FIRST_LINE := "捡到了某人的笔记。"
const INPUT_LOCK := &"statue_compartment_inset"
## 下巴机关在画中画 Frame 里的原始 y（PSD 像素，见 statue_compartment_view.tscn）。
const CHIN_HOME_Y := 586.0

var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.clear_flag(FLAG_NOTE)
	MemoryManager.reset()
	await _test_full_flow()
	await _test_restored(true)
	StoryFlagManager.clear_flag(FLAG_NOTE)
	await _test_restored(false)
	StoryFlagManager.clear_flag(FLAG_NOTE)
	print("[TEST:c02_statue] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _test_full_flow() -> void:
	var level := (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var p: Player = level.get_node("Player")
	var dialogue = level.get_node("DialogueBox")
	var overlay: Control = level.get_node("PaperOverlay/Root")
	var statue: Interactable = level.get_node("Props/StatueCompartment")
	var view: CanvasLayer = statue.call("get_inset_view")
	_check(level.get_node_or_null("Props/notebook") == null, "旧的花旁纸片已换成石像暗格")
	_check(not bool(statue.call("is_revealed")), "新开局暗格合着")

	# 站到石像前，交互检测选中的应该是石像。
	p.global_position = Vector2(statue.global_position.x - 20.0, 559.0)
	await _wait_physics(6)
	var detector = p.get_node("InteractionDetector")
	_check(detector.call("get_current_target") == statue, "站在石像前，交互目标是石像")

	# --- 打开 → 离开 ---
	statue.interact(p)
	await _wait_frames(2)
	_check(bool(view.call("is_open")), "按 E 弹出石像画中画")
	_check((view.get_node("Root/Frame/BrowGlow") as CanvasItem).visible, "眉心外圈亮着提示光圈")
	_check(p.is_input_locked(), "画中画开着时锁住玩家")
	view.call("take_scroll")
	await _wait_frames(2)
	_check(bool(view.call("is_open")) and not dialogue.is_showing(), "暗格没开时点纸卷无效")
	view.call("request_leave")
	await _wait_seconds(0.4)
	_check(not bool(view.call("is_open")), "按离开键收起画中画")
	_check(not p.is_input_locked(), "离开后还输入")
	_check(not bool(statue.call("is_revealed")) and not StoryFlagManager.has_flag(FLAG_NOTE),
		"没按眉心就离开：暗格还合着、不写 Flag")

	# --- 点眉心 → 暗格 → 纸卷 ---
	statue.interact(p)
	await _wait_frames(2)
	var opened: Array[bool] = [false]
	view.connect(&"compartment_opened", func() -> void: opened[0] = true, CONNECT_ONE_SHOT)
	view.call("press_brow")
	_check(bool(view.call("is_brow_pressed")) and not bool(view.call("is_revealed")),
		"点眉心：机关按下，下巴开始滑")
	var chin: Control = view.get_node("Root/Frame/ChinCover")
	var glow: CanvasItem = view.get_node("Root/Frame/BrowGlow")
	await _wait_seconds(2.0)
	_check(opened[0] and bool(view.call("is_revealed")), "下巴滑完，暗格露出来")
	_check(chin.visible and chin.modulate.a > 0.99 and chin.position.y >= CHIN_HOME_Y + 100.0,
		"下巴滑下去停在下面，没有消失")
	_check(not glow.visible, "眉心按过后提示光圈收掉")
	_check(bool(statue.call("is_revealed")), "石像记住暗格已打开")
	view.call("take_scroll")
	await _wait_seconds(0.4)
	_check(not bool(view.call("is_open")), "点纸卷后画中画收起")
	_check(not p.get_input_lock_sources().has(INPUT_LOCK), "画中画那把输入锁已释放")
	_check(dialogue.is_showing() and dialogue.get_current_text() == NOTE_FIRST_LINE,
		"对白接上药圃笔记原文")
	_check(overlay.visible, "铺上笔记纸张图")
	_check(StoryFlagManager.has_flag(FLAG_NOTE), "写入 courtyard_02.herb_note_found")
	for i in 20:
		if not dialogue.is_showing():
			break
		dialogue.advance()
		await _wait_frames(2)
	_check(not dialogue.is_showing() and not overlay.visible, "笔记读完，纸张图一并收起")
	_check(not p.is_input_locked(), "读完笔记玩家能动")

	# --- 再看一次：直接是打开的样子 ---
	await _wait_physics(3)
	statue.interact(p)
	await _wait_frames(2)
	_check(bool(view.call("is_open")) and bool(view.call("is_revealed"))
		and chin.visible and chin.position.y >= CHIN_HOME_Y + 100.0 and not glow.visible,
		"读过之后再看，暗格直接是开的（下巴在下面、没有光圈）")
	view.call("request_leave")
	await _wait_seconds(0.4)
	level.queue_free()
	await _wait_frames(2)


func _test_restored(found: bool) -> void:
	if found:
		StoryFlagManager.set_flag(FLAG_NOTE)
	var level := (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var statue: Interactable = level.get_node("Props/StatueCompartment")
	var overlay: Control = level.get_node("PaperOverlay/Root")
	_check(bool(statue.call("is_revealed")) == found,
		"读档恢复：%s" % ("读过笔记 → 暗格开着" if found else "没读过 → 暗格合着"))
	_check(not overlay.visible, "读档恢复：纸张图收着")
	level.queue_free()
	await _wait_frames(2)


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
		print("[TEST:c02_statue] PASS ", label)
	else:
		_fail_count += 1
		print("[TEST:c02_statue] FAIL ", label)


func _wait_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait_physics(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
