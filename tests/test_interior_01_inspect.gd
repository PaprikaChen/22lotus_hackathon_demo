extends Node2D
## 屏风画像、书案（药碗 / 两种药包）、窗边石头点选细看的冒烟测试，点击走真实鼠标事件。
## 开窗跑并带 `-- --out=user://inspect` 时顺便存截图。自动退出（退出码 = 失败数）。

const SCENE := "res://scenes/levels/interior_01.tscn"
## 书案画中画里没打开的药包；近景里“安神花”药签翘起的那个角、没到底的一截、撕过头的一截（游戏区坐标）。
const SEALED_AT := Vector2(1060, 380)
const SLIP_CORNER := Vector2(890, 210)
const SHORT_PULL := Vector2(-120, 40)
const LONG_PULL := Vector2(-330, 110)
const WRONG_WAY_PULL := Vector2(150, -70)

var _pass_count := 0
var _fail_count := 0
var _out := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	_run.call_deferred()


func _run() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.reset()
	var level := (load(SCENE) as PackedScene).instantiate()
	add_child(level)
	await _frames(3)
	var body: Node2D = level.get_node("Player")
	var director: Node = level.get_node("StoryDirector")
	var director_script: GDScript = director.get_script()
	var dialogue: Node = level.get_node("DialogueBox")
	var detector: InteractionDetector = body.get_node("InteractionDetector")

	# --- 屏风画像 ---
	var point: Interactable = level.get_node("Props/ScreenPortrait")
	var view: CanvasLayer = level.get_node("PortraitInspectView")
	body.global_position.x = point.global_position.x
	await _frames(60)
	_check(detector.get_current_target() == point, "走到屏风前，当前目标是画卷")
	_check(_room_portrait(level) == &"rolled", "没展开过：屋里屏风上的画卷着")
	await _shot("room")
	await _press_interact()
	_check(view.is_open() and view.is_covered(), "按 E 弹出合上的画卷")
	_check(body.get_input_lock_sources().has(director.PORTRAIT_LOCK), "看画时锁输入")
	_check(dialogue.is_choosing() and dialogue.get_current_text().is_empty(), "先出两个选项，不带问句")
	await _frames(40)
	await _shot("portrait_closed")
	await _press_interact()
	_check(view.is_open() and view.is_covered(), "还在选的时候按 E 不会离开")
	dialogue.select_choice(1)
	await _frames(2)
	_check(dialogue.get_current_text() == director.PORTRAIT_OUTLINE_TEXT and view.is_covered(),
		"选「先绕到画前仔细观察」：多一句过渡，画还合着")
	await _shot("portrait_outline")
	dialogue.advance()
	await _frames(2)
	_check(not view.is_covered() and not dialogue.is_showing(), "过渡句关掉后画卷开始展开，展开时没有字")
	for i in 5:
		await _seconds(0.6)
		await _shot("unroll_%d" % i)
	_check(await _until_text(dialogue, director.PORTRAIT_FACE_TEXT.split("\n")[0]), "展开完接旁白")
	await _shot("portrait_face")
	await _click(Vector2(843, 498))
	_check(not view.is_detail_visible(&"Inscription"), "旁白没关之前不能点")
	_check(await _until_closed(dialogue), "旁白放完，进入局部调查")
	await _frames(40)
	await _shot("portrait_open")
	await _press_interact()
	await _frames(40)
	_check(not view.is_open() and not dialogue.is_showing() and body.get_input_lock_sources().is_empty(),
		"没看题字就离开：直接还输入，不说认亲台词")
	_check(_room_portrait(level) == &"unrolled", "展开过：屋里屏风上的画也垂开了")
	await _shot("room_unrolled")
	_check(not StoryFlagManager.has_flag(director.FLAG_PORTRAIT_SEEN)
		and point.get_inspect_state() == Interactable.InspectState.UPDATED, "不算认出是娘，调查点提示还有东西")
	await _press_interact()
	_check(view.is_open() and not view.is_covered() and not dialogue.is_showing(), "再看：直接是展开的画，不再问")
	var spots: Control = view.get_node("Root/Frame/Hotspots")
	await _click(Vector2(768, 157))
	await _click(Vector2(724, 255))
	_check(not view.is_detail_visible(&"Hairpin") and not view.is_detail_visible(&"Clothes") and not dialogue.is_showing(),
		"认出是娘之前，簪子和衣服点不了")
	_check(spots.get_node("Inscription").visible and not spots.get_node("Hairpin").visible
		and not spots.get_node("Clothes").visible, "只有题字那处有眼睛图标")
	for spot: Array in [[&"Inscription", Vector2(843, 498)], [&"Hairpin", Vector2(768, 157)],
			[&"Clothes", Vector2(724, 255)]]:
		_check(not view.is_detail_visible(spot[0]), "%s 点之前不显示" % spot[0])
		await _click(spot[1])
		_check(view.is_detail_visible(spot[0]), "点 %s 出特写" % spot[0])
		var lines: PackedStringArray = director.PORTRAIT_DETAIL_TEXTS[spot[0]].split("\n")
		_check(dialogue.get_current_text() == lines[0], "点 %s 出对应的文字" % spot[0])
		await _frames(40)
		await _shot("portrait_%s_1" % spot[0])
		for i in range(1, lines.size()):
			dialogue.advance()
			_check(dialogue.get_current_text() == lines[i], "%s 文字翻到第 %d 句" % [spot[0], i + 1])
			await _shot("portrait_%s_%d" % [spot[0], i + 1])
		if spot[0] == &"Inscription":
			await _recognize_mother(view, dialogue, director)
			_check(spots.get_node("Hairpin").visible and spots.get_node("Clothes").visible, "认出之后开放簪子和衣服")
			await _shot("portrait_unlocked")
		elif spot[0] == &"Hairpin":
			await _click(Vector2(724, 255))
			_check(not view.is_detail_visible(&"Clothes"), "文字没关之前点不了别处")
			dialogue.advance()
			_check(not dialogue.is_showing() and view.is_open(), "文字关掉后画还在")
			_check(body.get_input_lock_sources().has(director.PORTRAIT_LOCK), "文字关掉后仍锁着输入")
			_check(not StoryFlagManager.has_flag(director.FLAG_PORTRAIT_EXPLORED), "还差衣服没看：不算看全")
		else:
			var spoken: PackedStringArray = (director.PORTRAIT_DETAIL_THOUGHTS[&"Clothes"] + "\n"
				+ director.PORTRAIT_EXPLORED_LINES).split("\n")
			for i in spoken.size():
				dialogue.advance()
				_check(dialogue.get_current_text() == spoken[i], "丽娘：%s" % spoken[i])
				await _shot("portrait_explored_%d" % i)
			dialogue.advance()
			_check(not dialogue.is_showing() and StoryFlagManager.has_flag(director.FLAG_PORTRAIT_EXPLORED),
				"三处都看过：丽娘想明白了，记下看全")
	_check(view.is_detail_visible(&"Inscription") and view.is_detail_visible(&"Hairpin"), "几处特写同时留着")
	await _shot("portrait_all")
	await _press_interact()
	await _frames(40)
	_check(not view.is_open() and not dialogue.is_showing(), "离开时不再重复")
	_check(body.get_input_lock_sources().is_empty() and StoryFlagManager.has_flag(director.FLAG_PORTRAIT_SEEN),
		"还输入、记下看过画像")
	_check(point.get_inspect_state() == Interactable.InspectState.SEEN, "记成看过")
	await _press_interact()
	await _click(Vector2(843, 498))
	_check(await _until_closed(dialogue), "再看一次，题字照样出旁白")
	await _frames(5)
	_check(not dialogue.is_showing(), "认出过之后，题字后面不再接对白")
	await _click(Vector2(768, 157))
	_check(dialogue.is_showing(), "再看一次，点簪子照样出文字")
	await _press_interact()
	_check(view.is_open() and dialogue.is_showing(), "文字没关时按 E 不会离开")
	_check(await _until_closed(dialogue) and not dialogue.is_showing(), "看全过之后，不再重复后面那段")
	await _press_interact()
	await _frames(40)
	_check(not view.is_open() and not dialogue.is_showing() and body.get_input_lock_sources().is_empty(),
		"第二次看完离开、还输入")

	# --- 书案：一个大调查点，药碗和药包从画中画里点开 ---
	var desk: Interactable = level.get_node("Props/medicine")
	var desk_view: CanvasLayer = level.get_node("DeskInspectView")
	var desk_spots: Control = desk_view.get_node("Root/Frame/Hotspots")
	var packets_view: CanvasLayer = level.get_node("PacketsInspectView")
	view = level.get_node("BowlInspectView")
	_check(not level.has_node("Props/MedicineBowl"), "左边矮桌上的药碗调查点已经拿掉")
	for x: float in [4210.0, 4530.0]:
		body.global_position.x = x
		await _frames(30)
		_check(detector.get_current_target() == desk, "站在书案前 x%d，目标都是书案" % int(x))
	body.global_position.x = 4285.0
	await _frames(60)
	await _shot("desk_room")
	await _press_interact()
	_check(desk_view.is_open() and not dialogue.is_showing() and not view.is_open() and not packets_view.is_open(),
		"按 E 出案面的画中画，还没有字")
	_check(desk_view.get_node("Root/Frame").get_global_rect().is_equal_approx(Rect2(0, 90, 1472, 648)), "画中画不压到上下黑边")
	_check(body.get_input_lock_sources().has(director.MEMORY_LOCK), "看书案时锁输入")
	await _frames(40)
	await _shot("desk_view")

	# 打开的药包：药纸近景 + 一句旁白，关掉字回到案前。
	await _click(Vector2(720, 400))
	_check(packets_view.is_open() and dialogue.get_current_text() == director.OPEN_PACKET_TEXT, "点打开的药包：出它自己的画中画和旁白")
	_check(not desk_spots.get_node("Bowl").is_visible_in_tree(), "看药包时案上的图标收起")
	await _frames(40)
	await _shot("desk_packets")
	await _click(Vector2(480, 150))
	_check(not view.is_open(), "看药包时点不到后面的药碗")
	_check(await _until_closed(dialogue), "药包旁白关掉")
	await _frames(50)
	_check(not packets_view.is_open() and desk_view.is_open() and desk_spots.get_node("Bowl").is_visible_in_tree(), "回到案前，可以接着点")
	_check(not StoryFlagManager.has_flag(director.FLAG_MEDICINE_PACKETS_SEEN), "没打开的药包还没看：不算看全")

	await _peel_sealed_packet(level, director, dialogue, desk_view)
	await _press_interact()
	await _frames(40)
	_check(not desk_view.is_open() and body.get_input_lock_sources().is_empty(), "按 E 离开书案、还输入")
	_check(desk.get_inspect_state() == Interactable.InspectState.UPDATED, "药碗还没看：调查点提示还有东西")

	# 药碗：看过碗里再放下，第一次接回忆，回忆完回到案前。
	await _press_interact()
	await _click(Vector2(610, 150))
	_check(view.is_open() and not packets_view.is_open() and dialogue.get_current_text() == director.BOWL_TEXT,
		"点药碗：出碗的画中画和旁白")
	await _click(Vector2(714, 200))
	_check(not view.is_detail_visible(&"Inside"), "旁白没关之前不能点")
	_check(await _until_closed(dialogue), "旁白关掉")
	_check(view.is_open(), "旁白关掉后碗还在，可以细看")
	await _frames(40)
	await _shot("bowl_front")
	await _press_interact()
	await _frames(40)
	_check(not view.is_open() and desk_view.is_open() and not dialogue.is_showing()
		and not StoryFlagManager.has_flag(director.FLAG_MEDICINE_MEMORY_SEEN), "没看碗里就放下：不接回忆，回到案前")
	await _click(Vector2(480, 150))
	await _until_closed(dialogue)
	await _click(Vector2(714, 200))
	_check(view.is_detail_visible(&"Inside"), "点碗口看碗里")
	await _frames(40)
	await _shot("bowl_inside")
	_check(dialogue.get_current_text() == director.BOWL_DETAIL_TEXTS[&"Inside"].split("\n")[0], "碗里有自己的文字")
	await _click(Vector2(200, 300))
	_check(view.is_detail_visible(&"Inside"), "文字没关之前点不回去")
	await _until_closed(dialogue)
	await _click(Vector2(200, 300))
	_check(not view.is_detail_visible(&"Inside"), "再点一下回到正面")
	await _click(Vector2(723, 480))
	_check(view.is_detail_visible(&"Bottom"), "点碗足看碗底")
	await _frames(40)
	await _shot("bowl_bottom")
	_check(dialogue.get_current_text() == director.BOWL_DETAIL_TEXTS[&"Bottom"], "碗底有自己的文字")
	await _until_closed(dialogue)
	_check(not StoryFlagManager.has_flag(director.FLAG_MEDICINE_MEMORY_SEEN), "细看期间回忆还没开始")
	await _press_interact()
	_check(not view.is_open() and desk_view.is_open() and not body.get_input_lock_sources().is_empty(), "放下碗：回忆从案前接起")
	_check(await _until_text(dialogue, director.LINIANG_LINE), "失焦后接丽娘那句，回忆流程照旧")
	await _shot("bowl_line")
	dialogue.advance()
	_check(await _pump_memory(level, director), "回忆和黑底解说放完，落 Flag")
	await _frames(80)
	_check(desk_view.is_open() and desk_spots.get_node("OpenPacket").is_visible_in_tree(), "回忆完回到案前，还能点药包")
	await _shot("desk_after_memory")
	await _press_interact()
	await _frames(40)
	_check(not desk_view.is_open() and body.get_input_lock_sources().is_empty(), "离开书案、还输入")
	_check(desk.get_inspect_state() == Interactable.InspectState.SEEN, "两样都看过：记成看过")

	# 看过回忆：只细看，不重播。
	await _press_interact()
	await _click(Vector2(480, 150))
	_check(view.is_open() and await _until_closed(dialogue), "再看药碗，旁白照样出")
	await _frames(40)
	await _press_interact()
	await _frames(40)
	_check(not view.is_open() and desk_view.is_open() and not dialogue.is_showing()
		and desk_spots.get_node("Bowl").is_visible_in_tree(), "看过回忆：放下碗直接回到案前")
	await _press_interact()
	await _frames(40)
	_check(not desk_view.is_open() and body.get_input_lock_sources().is_empty(), "离开还输入")

	# --- 窗边石头 ---
	var stones_view: CanvasLayer = level.get_node("StonesInspectView")
	(level.get_node("Props/stones") as Interactable).interact(body)
	await _frames(40)
	_check(stones_view.is_open() and dialogue.is_showing(), "石头的大图和总述一起出")
	await _shot("stones_intro")
	_check(await _until_closed(dialogue), "总述关掉")
	await _frames(20)
	await _shot("stones")
	for spot: Array in [[&"Stone1", Vector2(366, 290)], [&"Stone2", Vector2(590, 350)],
			[&"Stone3", Vector2(840, 360)], [&"Stone4", Vector2(1090, 340)], [&"Note", Vector2(826, 453)]]:
		await _click(spot[1])
		_check(dialogue.get_current_text() == director.STONE_TEXTS[spot[0]], "点 %s：%s" % spot)
		await _frames(30)
		await _shot("stones_%s" % spot[0])
		_check(stones_view.is_detail_visible(&"Note") == (spot[0] == &"Note"), "只有纸条换成近景")
		await _until_closed(dialogue)
	await _click(Vector2(200, 100))
	_check(not stones_view.is_detail_visible(&"Note"), "再点一下回到石头")
	await _press_interact()
	await _frames(40)
	_check(not stones_view.is_open() and body.get_input_lock_sources().is_empty(), "离开石头、还输入")

	# --- 读档 ---
	level.queue_free()
	await _frames(3)
	level = (load(SCENE) as PackedScene).instantiate()
	add_child(level)
	await _frames(3)
	_check(_room_portrait(level) == &"unrolled", "读档：展开过的画直接是垂开的样子")
	_check((level.get_node("Props/medicine") as Interactable).get_inspect_state() == Interactable.InspectState.SEEN,
		"读档：书案记成看过")
	(level.get_node("Props/medicine") as Interactable).interact(level.get_node("Player"))
	await _click(SEALED_AT)
	_check(level.get_node("SealedPacketView").is_peeled()
		and level.get_node("DialogueBox").get_current_text() == director_script.SEALED_PACKETS_THOUGHT,
		"读档：药签还是撕掉的样子")

	print("[TEST:interior_01_inspect] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


## 屋里屏风上现在画的是哪一种样子（两张不会同时显示）。
func _room_portrait(level: Node) -> StringName:
	var rolled := level.get_node("Background/Room/PortraitScreen/PortraitRolled") as CanvasItem
	var unrolled := level.get_node("Background/Room/PortraitScreen/PortraitUnrolled") as CanvasItem
	if rolled.visible == unrolled.visible:
		return &"both"
	return &"rolled" if rolled.visible else &"unrolled"


## 题字旁白的最后一句还在屏上：接着是丽娘的对白，说完回到画前。
func _recognize_mother(view: CanvasLayer, dialogue: Node, director: Node) -> void:
	dialogue.advance()
	await _frames(2)
	_check(dialogue.get_current_text() == director.PORTRAIT_LINES
		and dialogue.get_node("Root/Panel/Margin/HBox/TextColumn/SpeakerLabel").text == "丽娘",
		"题字旁白念完，丽娘当场用对白认出是娘")
	await _frames(40)
	await _shot("portrait_spoken")
	await _press_interact()
	_check(view.is_open() and dialogue.get_current_text() == director.PORTRAIT_LINES, "对白没说完按 E 不会离开")
	dialogue.advance()
	await _frames(40)
	_check(view.is_open() and not dialogue.is_showing(), "对白说完还在画前，可以接着看")


## 一路推进定格 CG 和黑底解说，直到落「看过回忆」。
func _pump_memory(level: Node, director: Node) -> bool:
	for i in 1500:
		if StoryFlagManager.has_flag(director.FLAG_MEDICINE_MEMORY_SEEN):
			return true
		if i % 20 == 0:
			level.get_node("CGSequence").advance()
			level.get_node("MemoryNarration").advance()
		await get_tree().physics_frame
	return false


## 没打开的药包：近景里旁白念完才能撕；没撕就离开不算看过；松手会贴回去；撕过头露出“浮游花”，
## 丽娘才说那句；再看直接是撕掉的样子。
func _peel_sealed_packet(level: Node, director: Node, dialogue: Node, desk_view: CanvasLayer) -> void:
	var sealed: CanvasLayer = level.get_node("SealedPacketView")
	var slip: Control = sealed.get_node("Root/Frame/Base/SlipTop")
	await _click(SEALED_AT)
	_check(sealed.is_open() and dialogue.get_current_text() == director.SEALED_PACKETS_TEXT.split("\n")[0],
		"点没打开的药包：出它自己的近景和旁白")
	await _frames(40)
	await _shot("sealed_intro")
	await _drag(SLIP_CORNER, LONG_PULL)
	await _frames(20)
	_check(slip.get_progress() < 0.01 and not sealed.is_peeled(), "旁白没关之前撕不动")
	_check(await _until_closed(dialogue) and not sealed.is_peeled(), "旁白关掉，药签还在")
	await _press_interact()
	await _frames(40)
	_check(not sealed.is_open() and desk_view.is_open() and not dialogue.is_showing()
		and not StoryFlagManager.has_flag(director.FLAG_SEALED_PACKETS_SEEN), "没撕就离开：回到案前，不算看过")

	await _click(SEALED_AT)
	_check(await _until_closed(dialogue), "再点开，旁白照样出")
	_hover(SLIP_CORNER)
	await _frames(40)
	await _shot("sealed_hover")
	await _drag(SLIP_CORNER, SHORT_PULL, false)
	await _frames(25)
	_check(slip.is_grabbed() and slip.get_progress() > 0.1 and not sealed.is_peeled(), "拖着纸角，药签跟着掀起来")
	await _shot("sealed_half")
	await _release(SLIP_CORNER + SHORT_PULL)
	_hover(Vector2(200, 500))
	await _frames(60)
	_check(not sealed.is_peeled() and slip.get_progress() < 0.1, "没撕过头就松手：贴回去")
	await _drag(SLIP_CORNER, WRONG_WAY_PULL, false)
	await _frames(25)
	_check(slip.get_progress() > 0.1, "往外拖也会掀起来")
	await _shot("sealed_wrong_way")
	await _release(SLIP_CORNER + WRONG_WAY_PULL)
	_hover(Vector2(200, 500))
	await _frames(40)
	await _drag(SLIP_CORNER, LONG_PULL, false)
	for i in 6:
		await _shot("sealed_peel_%02d" % i)
		await _frames(4)
	_check(sealed.is_peeled(), "拖过头：药签撕下来")
	await _release(SLIP_CORNER + LONG_PULL)
	for i in 120:
		if not slip.visible:
			break
		await get_tree().physics_frame
	_check(not slip.visible and not dialogue.is_showing(), "药签飘走后先停一下，看清“浮游花”")
	await _shot("sealed_reveal")
	_check(await _until_text(dialogue, director.SEALED_PACKETS_THOUGHT), "丽娘接一句")
	_check(StoryFlagManager.has_flag(director.FLAG_MEDICINE_PACKETS_SEEN), "两种药包都看过")
	await _frames(20)
	await _shot("sealed_peeled")
	_check(await _until_closed(dialogue), "丽娘说完")
	await _frames(40)
	_check(not sealed.is_open() and desk_view.get_node("Root/Frame/Hotspots/Bowl").is_visible_in_tree(), "收起，回到案前")

	await _click(SEALED_AT)
	_check(sealed.is_open() and not slip.visible and dialogue.get_current_text() == director.SEALED_PACKETS_THOUGHT,
		"再看：直接是“浮游花”，不再念旁白、不用再撕")
	await _until_closed(dialogue)
	await _frames(40)


## `at` = 游戏区坐标（PSD 画布像素）。
func _click(at: Vector2) -> void:
	await _frames(30)
	_hover(at)
	_button(at, true)
	_button(at, false)
	await _frames(2)


## 按住 `from` 分几步拖出去；`let_go` = false 时一直按着。
func _drag(from: Vector2, by: Vector2, let_go: bool = true) -> void:
	await _frames(30)
	_hover(from)
	_button(from, true)
	for i in range(1, 9):
		_hover(from + by * i / 8.0, true)
		await _frames(1)
	if let_go:
		await _release(from + by)


func _release(at: Vector2) -> void:
	_button(at, false)
	await _frames(2)


func _hover(at: Vector2, holding: bool = false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at + Vector2(0, 90)
	motion.global_position = motion.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if holding else 0
	get_viewport().push_input(motion, true)


func _button(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at + Vector2(0, 90)
	event.global_position = event.position
	get_viewport().push_input(event, true)


## 画中画在 _process 里认按键，玩家的交互检测在物理帧里认：两种帧都等够，
## 开窗掉帧时才不会漏掉这一下。
func _press_interact() -> void:
	await _frames(25)  # 字刚关掉的头 0.35 秒不收离开键
	Input.action_press(&"interact")
	await _both_frames(3)
	Input.action_release(&"interact")
	await _both_frames(3)


func _both_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
		await get_tree().physics_frame


func _until_closed(dialogue: Node) -> bool:
	for i in 600:
		if not dialogue.is_showing():
			return true
		if i % 3 == 0:
			dialogue.advance()
			if not dialogue.is_showing():
				return true
		await get_tree().physics_frame
	return false


func _until_text(dialogue: Node, text: String) -> bool:
	for i in 600:
		if dialogue.get_current_text() == text:
			return true
		await get_tree().physics_frame
	return false


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(id: String) -> void:
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s_%s.png" % [_out, id])


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:interior_01_inspect] %s  %s" % ["PASS" if condition else "FAIL", label])


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
