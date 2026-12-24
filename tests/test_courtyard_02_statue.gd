extends Node2D
## courtyard_02 药圃 → 石像睁眼 → 石像暗格 → 药圃笔记的冒烟测试（`[TEST:c02_statue]` 行）。
##
## 覆盖：
##   · 从 c01 开锁过来：停一拍，丽娘在出生点说三句关于锁的话，期间不能动；说完清标记，重进不再说
##   · 新开局石像闭眼、不能调查；调查药圃，字和丽娘接的那段都说完，石像睁眼
##   · 没走开之前不说话；走开几步（真的按键走）自动说自语，说完中间那尊亮起、能调查；
##     往左走也一样，人已经站在石像范围里时提示照样出得来
##   · 按 E 看石像 → 画中画弹出、锁输入；暗格没开时点纸卷无效
##   · 中途离开 → 画中画收起、还输入，暗格还合着
##   · 眉心外圈有提示光圈；点眉心 → 光圈收掉、下巴滑下去停住（不消失）、暗格露出 →
##     点纸卷 → 画中画收起、还输入 →
##     对白放笔记原文（“”引号）、铺纸张图（前两句第一页、第三句翻第二页）、写 Flag；
##     对白关掉后纸张图收起、复位，丽娘接一段自语（重读不再说；没看过 c01 香炉就不带“又是”）；之后别的对白不再翻页
##   · 读过之后再看：画中画直接是打开的样子
##   · 去 c03 的出口：没读笔记不放行，按进度提醒看药圃 / 看石像；碎片也缺就一次说全；
##     读完笔记（碎片也有）当场放行
##   · 读档恢复四种：没开始 / 石像睁了眼还没说话 / 说过话还没读笔记 / 读过笔记
##
## headless 自动跑并退出（退出码 = 失败数）。

const LEVEL_SCENE := "res://scenes/levels/courtyard_02.tscn"
const FLAG_ARRIVAL := &"courtyard_02.arrival_pending"
const FLAG_NOTE := &"courtyard_02.herb_note_found"
const FLAG_AWAKE := &"courtyard_02.statues_awake"
const FLAG_NOTICED := &"courtyard_02.statues_noticed"
const FLAG_GARDEN_INSPECTED := &"courtyard_02.inspected.flower_spot"
const FLAG_C01_INCENSE := &"courtyard_01.incense_note_read"
const FLAG_FRAGMENT := &"courtyard_02.box_fragment_taken"
const STATUES_THOUGHT := "嗯？刚刚这些石像就是睁着眼睛的吗？"
const NOTE_FIRST_LINE := "找到了被藏起来的笔记。"
const NOTE_THOUGHT_END: Array[String] = [
	"怀瑾是阿爹的字，此人与阿爹是什么关系，竟如此亲昵地称呼。",
	"我从未听闻府中曾有过这样一位……云游，会是阿爹的旧友吗？",
]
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
	_clear_flags()
	MemoryManager.reset()
	await _test_arrival()
	StoryFlagManager.set_flag(FLAG_C01_INCENSE)
	await _test_full_flow()
	_clear_flags()
	await _test_walk_left()
	_clear_flags()
	await _test_exit_gate()
	await _test_restored("没开始", [], false, false, false)
	await _test_restored("石像睁了眼、还没说话", [FLAG_AWAKE], true, false, false)
	await _test_restored("说过话、还没读笔记", [FLAG_AWAKE, FLAG_NOTICED], true, true, false)
	await _test_restored("读过笔记（旧存档只有这一个 Flag）", [FLAG_NOTE], true, true, true)
	_clear_flags()
	print("[TEST:c02_statue] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _clear_flags() -> void:
	for flag: StringName in [FLAG_NOTE, FLAG_AWAKE, FLAG_NOTICED, FLAG_GARDEN_INSPECTED, FLAG_FRAGMENT,
			FLAG_C01_INCENSE, FLAG_ARRIVAL]:
		StoryFlagManager.clear_flag(flag)


func _test_arrival() -> void:
	StoryFlagManager.set_flag(FLAG_ARRIVAL)
	var level := (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var p: Player = level.get_node("Player")
	var dialogue = level.get_node("DialogueBox")
	var director = level.get_node("StoryDirector")
	_check(director.FLAG_ARRIVAL_PENDING == FLAG_ARRIVAL, "开头：和 c01 用的是同一个标记")
	_check(p.is_input_locked() and not dialogue.is_showing(), "开头：先锁住输入停一拍，不马上出字")
	await _wait_seconds(director.ARRIVAL_BEAT_SECONDS + 0.2)
	var lines: PackedStringArray = director.ARRIVAL_THOUGHT.split("\n")
	_check(lines.size() == 3, "开头：分三句")
	for line in lines:
		_check(dialogue.get_current_text() == line and p.is_input_locked(), "开头：丽娘说：%s" % line)
		_check(StoryFlagManager.has_flag(FLAG_ARRIVAL), "开头：没说完先不清标记")
		dialogue.advance()
	await _wait_frames(2)
	_check(not dialogue.is_showing() and not p.is_input_locked(), "开头：说完还输入")
	_check(not StoryFlagManager.has_flag(FLAG_ARRIVAL), "开头：说完清掉标记")
	level.queue_free()
	await _wait_frames(2)

	level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_seconds(level.get_node("StoryDirector").ARRIVAL_BEAT_SECONDS + 0.2)
	_check(not level.get_node("DialogueBox").is_showing() and not level.get_node("Player").is_input_locked(),
		"开头：重进不再说")
	level.queue_free()
	await _wait_frames(2)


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

	# --- 调查药圃之前：石像不能调查 ---
	var garden: Interactable = level.get_node("Props/FlowerSpot")
	var glow_art: CanvasItem = level.get_node("Background/StatueGlow")
	var detector = p.get_node("InteractionDetector")
	p.global_position = Vector2(3600.0, 559.0)
	await _wait_physics(6)
	_check(detector.call("get_current_target") == null, "没看药圃之前，站在石像前没有交互目标")
	_check(not glow_art.visible, "没看药圃之前，中间石像不亮")

	# --- 调查药圃 → 字关掉石像睁眼 ---
	p.global_position = Vector2(garden.global_position.x, 559.0)
	await _wait_physics(6)
	_check(detector.call("get_current_target") == garden, "站在药圃前，交互目标是药圃")
	garden.interact(p)
	await _wait_frames(2)
	_check(dialogue.is_showing() and not eyes_open.visible, "药圃的字还在放时石像仍闭眼")
	while not dialogue.get_node("Root/Portrait").visible and dialogue.is_showing():
		dialogue.advance()
		await _wait_frames(2)
	_check(dialogue.get_current_text().begins_with("这园里别的草木") and not eyes_open.visible,
		"丽娘接着说那丛花，石像还闭着眼")
	await _close_dialogue(dialogue)
	_check(eyes_open.visible, "药圃的字一关，石像睁眼")
	_check(StoryFlagManager.has_flag(FLAG_AWAKE), "写入 courtyard_02.statues_awake")
	await _wait_physics(20)
	_check(not dialogue.is_showing(), "站着没动：不说话")
	_check(detector.call("get_current_target") == garden and not glow_art.visible,
		"还没发觉：石像不能调查、不亮")

	# --- 往前走几步 → 自语 → 石像亮起、能调查 ---
	var from_x := p.global_position.x
	await _walk_until_dialogue(dialogue, 1.0)
	_check(dialogue.is_showing() and dialogue.get_current_text() == STATUES_THOUGHT,
		"往前走几步自动说：%s" % STATUES_THOUGHT)
	_check(p.global_position.x - from_x > 200.0 and p.global_position.x - from_x < 330.0,
		"走了 %d 像素才说" % int(p.global_position.x - from_x))
	_check(p.is_input_locked() and not glow_art.visible, "说话时锁住玩家，石像还没亮")
	await _close_dialogue(dialogue)
	_check(StoryFlagManager.has_flag(FLAG_NOTICED), "写入 courtyard_02.statues_noticed")
	_check(glow_art.visible and glow_art.modulate.a < 0.5, "说完中间石像开始慢慢亮起")
	await _wait_seconds(1.6)
	_check(glow_art.modulate.a > 0.99, "微光亮到位")
	p.global_position.x += 30.0
	await _wait_physics(20)
	_check(not dialogue.is_showing(), "那句只说一次")

	# 走回石像前，交互检测选中的应该是石像（和药圃重叠的地方也是石像优先）。
	p.global_position = Vector2(garden.global_position.x, 559.0)
	await _wait_physics(6)
	_check(detector.call("get_current_target") == statue, "走回来，交互目标是石像")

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
	_check(glow_art.visible, "没读笔记就离开：石像还亮着")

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
	dialogue.advance()
	await _wait_frames(2)
	_check(not overlay.visible, "笔记读完，纸张图收起")
	_check(dialogue.is_showing() and dialogue.get_current_text() == "云游……又是云游，难道这是云游的院子？"
		and (dialogue.get_node("Root/Portrait") as CanvasItem).visible, "接着是丽娘的对白（带立绘）")
	for line in NOTE_THOUGHT_END:
		dialogue.advance()
		await _wait_frames(2)
		_check(dialogue.get_current_text() == line, "丽娘接着说：%s" % line)
	dialogue.advance()
	await _wait_frames(2)
	_check(not dialogue.is_showing() and not p.is_input_locked(), "丽娘说完，还输入")
	_check(_is_front(page1, page2), "收起后纸张图复位到第一页在上")
	_check(eyes_open.visible, "笔记读完回到场景：石像还睁着眼")
	await _wait_seconds(1.6)
	_check(not glow_art.visible, "笔记读完：微光收掉")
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
	view.call("take_scroll")
	await _wait_seconds(0.4)
	_check(dialogue.get_current_text() == NOTE_FIRST_LINE and overlay.visible, "再点纸卷：能重读笔记")
	for i in 3:
		dialogue.advance()
		await _wait_frames(2)
	_check(not dialogue.is_showing() and not overlay.visible, "重读完丽娘不再重复那段对白")
	level.queue_free()
	await _wait_frames(2)


## 往左走也要触发；这时人还站在石像范围里，提示也得出得来。
func _test_walk_left() -> void:
	var level := (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var p: Player = level.get_node("Player")
	var dialogue = level.get_node("DialogueBox")
	var garden: Interactable = level.get_node("Props/FlowerSpot")
	var statue: Interactable = level.get_node("Props/StatueCompartment")
	p.global_position = Vector2(garden.global_position.x + 110.0, 559.0)
	await _wait_physics(6)
	garden.interact(p)
	await _wait_frames(2)
	await _close_dialogue(dialogue)
	await _walk_until_dialogue(dialogue, -1.0)
	_check(dialogue.get_current_text() == STATUES_THOUGHT, "往左走几步同样会说")
	await _close_dialogue(dialogue)
	await _wait_physics(6)
	_check(p.get_node("InteractionDetector").call("get_current_target") == statue,
		"说完时已经站在石像范围里：提示直接出现")
	level.queue_free()
	await _wait_frames(2)


func _test_exit_gate() -> void:
	_clear_flags()
	var level := (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var p: Player = level.get_node("Player")
	var dialogue = level.get_node("DialogueBox")
	var director = level.get_node("StoryDirector")
	var statue: Interactable = level.get_node("Props/StatueCompartment")
	var left_to: Array[String] = [""]
	level.level_left.connect(func(target: String) -> void: left_to[0] = target)

	await _touch_exit(p)
	_check(left_to[0] == "" and dialogue.get_current_text() == director.HERB_GARDEN_REMINDER,
		"出口：药圃没看过 → 不放行，提醒回去看花")
	dialogue.advance()
	_check(dialogue.get_current_text() == director.FRAGMENT_REMINDER, "出口：碎片也没捡 → 接着提醒碎片")
	await _close_dialogue(dialogue)
	_check(not p.is_input_locked(), "出口：提醒完能往回走")

	StoryFlagManager.set_flag(FLAG_FRAGMENT)
	StoryFlagManager.set_flag(FLAG_AWAKE)
	StoryFlagManager.set_flag(FLAG_NOTICED)
	await _touch_exit(p)
	_check(left_to[0] == "" and dialogue.get_current_text() == director.STATUE_REMINDER,
		"出口：石像亮了没去看 → 不放行，提醒回去看石像")
	dialogue.advance()
	_check(not dialogue.is_showing(), "出口：碎片已经有了 → 不再提碎片")

	p.global_position = Vector2(3400.0, 559.0)
	statue.note_found.emit(p)
	dialogue.show_text(NOTE_FIRST_LINE)
	dialogue.advance()
	_check(dialogue.get_current_text() == "云游……难道这是云游的院子？", "没看过 c01 香炉纸条：丽娘不说“又是”")
	dialogue.advance()
	_check(dialogue.get_current_text() == NOTE_THOUGHT_END[0], "没看过香炉：后面几句不变")
	await _close_dialogue(dialogue)
	await _wait_physics(3)
	await _touch_exit(p)
	_check(left_to[0] == "res://scenes/levels/courtyard_03.tscn" and not dialogue.is_showing(),
		"出口：读过笔记、碎片也有 → 放行去 c03")
	level.queue_free()
	await _wait_frames(2)
	_clear_flags()


## 先挪到出口外面再碰上去，保证每次都有一次新的进入。
func _touch_exit(p: Player) -> void:
	p.global_position = Vector2(4700.0, 559.0)
	await _wait_physics(4)
	p.global_position = Vector2(5000.0, 559.0)
	await _wait_physics(4)


func _test_restored(label: String, flags: Array, awake: bool, noticed: bool, found: bool) -> void:
	_clear_flags()
	for flag: StringName in flags:
		StoryFlagManager.set_flag(flag)
	var level := (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var statue: Interactable = level.get_node("Props/StatueCompartment")
	var p: Player = level.get_node("Player")
	var dialogue = level.get_node("DialogueBox")
	_check(bool(statue.call("is_revealed")) == found, "读档（%s）：暗格%s" % [label, "开着" if found else "合着"])
	_check(not (level.get_node("PaperOverlay/Root") as Control).visible, "读档（%s）：纸张图收着" % label)
	_check((level.get_node("Background/StatuesEyesOpen") as CanvasItem).visible == awake,
		"读档（%s）：石像%s" % [label, "睁眼" if awake else "闭眼"])
	_check((level.get_node("Background/StatueGlow") as CanvasItem).visible == (noticed and not found),
		"读档（%s）：中间石像%s" % [label, "亮着" if noticed and not found else "不亮"])
	await _wait_physics(6)
	_check(not dialogue.is_showing(), "读档（%s）：在出生点不会凭空说话" % label)
	p.global_position = Vector2(3600.0, 559.0)
	await _wait_physics(3)
	var target = p.get_node("InteractionDetector").call("get_current_target")
	_check((target == statue) == noticed,
		"读档（%s）：石像%s" % [label, "能调查" if noticed else "不能调查"])
	if awake and not noticed:
		p.global_position = Vector2(3400.0, 559.0)
		await _wait_physics(6)
		_check(dialogue.get_current_text() == STATUES_THOUGHT, "读档（%s）：离药圃几步远时补上那句" % label)
	level.queue_free()
	await _wait_frames(2)


## 按住方向走，直到对白弹出来（最多 3 秒）。
func _walk_until_dialogue(dialogue: Node, direction: float) -> void:
	var action := &"move_right" if direction > 0.0 else &"move_left"
	Input.action_press(action)
	for i in 180:
		await get_tree().physics_frame
		if dialogue.is_showing():
			break
	Input.action_release(action)


func _close_dialogue(dialogue: Node) -> void:
	for i in 20:
		if not dialogue.is_showing():
			return
		dialogue.advance()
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
