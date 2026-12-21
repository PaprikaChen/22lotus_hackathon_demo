extends Node2D
## courtyard_02 石像暗格 → 药圃笔记的冒烟测试（`[TEST:c02_statue]` 行）。
##
## 覆盖：
##   · 按 E 看石像 → 画中画弹出、锁输入；暗格没开时点纸卷无效
##   · 中途离开 → 画中画收起、还输入，暗格还合着
##   · 眉心外圈有提示光圈；点眉心 → 光圈收掉、下巴滑下去停住（不消失）、暗格露出 →
##     点纸卷 → 画中画收起、还输入 →
##     对白放笔记原文（“”引号）、铺纸张图（前两句第一页、第三句翻第二页）、写 Flag；
##     对白关掉后纸张图收起、复位，之后别的对白不再翻页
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
	var eyes_open: CanvasItem = level.get_node("Background/StatuesEyesOpen")
	_check(level.get_node_or_null("Props/notebook") == null, "旧的花旁纸片已换成石像暗格")
	_check(not bool(statue.call("is_revealed")), "新开局暗格合着")
	_check(not eyes_open.visible, "新开局石像闭着眼")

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
	_check(not eyes_open.visible, "没读笔记就离开：石像还闭着眼")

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
	_check(not bool(view.call("is_chin_sound_playing")), "刚按眉心：下巴还没动，石头声还没响")
	await _wait_seconds(0.75)
	_check(bool(view.call("is_chin_sound_playing")), "下巴起滑：石头摩擦声在放")
	await _wait_seconds(1.25)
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
	_check(not eyes_open.visible, "看笔记的时候石像还闭着眼（纸张图收起才换）")
	var page1: CanvasItem = level.get_node("PaperOverlay/Root/PaperNote")
	var page2: CanvasItem = level.get_node("PaperOverlay/Root/PaperNotePage2")
	var page_sound: AudioStreamPlayer = level.get_node("PaperOverlay/PageTurnSound")
	_check(page_sound.stream != null, "翻页声挂上了素材")
	_check(_is_front(page1, page2), "第一句配笔记第一页，叠在最上面")
	_check(page2.visible and page2.modulate.r < 0.9, "第二页压暗垫在后面，提示有两页")
	_check(not page_sound.playing, "刚铺纸张图不响翻页声")
	dialogue.advance()
	await _wait_frames(2)
	var line2: String = dialogue.get_current_text()
	_check(line2.begins_with("“怀瑾") and line2.ends_with("”") and not line2.contains("【"),
		"第二句是第一页原文，用“”引号")
	_check(_is_front(page1, page2) and not page_sound.playing, "第二句还是第一页，不响翻页声")
	dialogue.advance()
	await _wait_frames(2)
	var line3: String = dialogue.get_current_text()
	_check(line3.begins_with("“吾素爱") and line3.ends_with("——云游”") and not line3.contains("【"),
		"第三句是第二页原文，用“”引号")
	_check(_is_front(page2, page1), "第三句翻到笔记第二页，叠到最上面")
	_check(page1.visible and page1.modulate.r < 0.9, "第一页换到后面压暗垫着")
	_check(page_sound.playing, "翻到第二页时响翻页声")
	_check(not eyes_open.visible, "最后一句还没关时石像仍闭眼")
	for i in 20:
		if not dialogue.is_showing():
			break
		dialogue.advance()
		await _wait_frames(2)
	_check(not dialogue.is_showing() and not overlay.visible, "笔记读完，纸张图一并收起")
	_check(_is_front(page1, page2), "收起后纸张图复位到第一页在上")
	_check(eyes_open.visible, "笔记读完回到场景：石像睁眼了")
	dialogue.show_text("别的对白\n第二句\n第三句")
	dialogue.advance()
	dialogue.advance()
	await _wait_frames(2)
	_check(not overlay.visible and _is_front(page1, page2), "之后别的对白不会再翻笔记的页")
	dialogue.hide_box()
	await _wait_frames(2)
	_check(not p.is_input_locked(), "读完笔记玩家能动")
	_check(eyes_open.visible, "别的对白关掉后石像还睁着眼")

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
	var eyes_open: CanvasItem = level.get_node("Background/StatuesEyesOpen")
	_check(eyes_open.visible == found,
		"读档恢复：%s" % ("读过笔记 → 石像睁眼" if found else "没读过 → 石像闭眼"))
	level.queue_free()
	await _wait_frames(2)


## front 叠在 back 上面：两页都铺着，front 层级高、原样颜色。
func _is_front(front: CanvasItem, back: CanvasItem) -> bool:
	return front.visible and back.visible and front.z_index > back.z_index \
		and front.modulate.is_equal_approx(Color.WHITE)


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
