extends Node2D
## 药碗 / 屏风画像点选细看的冒烟测试，点击走真实鼠标事件。
## 开窗跑并带 `-- --out=user://inspect` 时顺便存截图。自动退出（退出码 = 失败数）。

const SCENE := "res://scenes/levels/interior_01.tscn"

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
	var dialogue: Node = level.get_node("DialogueBox")
	var detector: InteractionDetector = body.get_node("InteractionDetector")

	# --- 屏风画像 ---
	var point: Interactable = level.get_node("Props/ScreenPortrait")
	var view: CanvasLayer = level.get_node("PortraitInspectView")
	body.global_position.x = point.global_position.x
	await _frames(60)
	_check(detector.get_current_target() == point, "走到屏风前，当前目标是画卷")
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
		"选「先绕到画前」：多一句过渡，画还合着")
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
	_check(await _until_closed(dialogue), "两句旁白放完，进入局部调查")
	await _frames(40)
	await _shot("portrait_open")
	await _press_interact()
	await _frames(40)
	_check(not view.is_open() and not dialogue.is_showing() and body.get_input_lock_sources().is_empty(),
		"没看题字就离开：直接还输入，不说认亲台词")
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
		# 簪子那段不关，验证直接点下一处会换成新的文字；衣服那段看完关掉。
		if spot[0] == &"Clothes":
			dialogue.advance()
			_check(not dialogue.is_showing() and view.is_open(), "文字关掉后画还在")
			_check(body.get_input_lock_sources().has(director.PORTRAIT_LOCK), "文字关掉后仍锁着输入")
	_check(view.is_detail_visible(&"Inscription") and view.is_detail_visible(&"Hairpin"), "几处特写同时留着")
	await _shot("portrait_all")
	await _press_interact()
	await _frames(40)
	_check(not view.is_open() and not dialogue.is_showing(), "离开时不再重复那两句")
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
	await _frames(40)
	_check(not view.is_open() and not dialogue.is_showing() and body.get_input_lock_sources().is_empty(),
		"第二次文字没关就离开：文字一起收掉、还输入")

	# --- 药碗 ---
	var bowl: Interactable = level.get_node("Props/MedicineBowl")
	view = level.get_node("BowlInspectView")
	body.global_position.x = bowl.global_position.x
	await _frames(60)
	bowl.interact(body)
	await _frames(3)
	_check(view.is_open() and dialogue.is_showing(), "药碗大图和旁白同时出")
	await _click(Vector2(714, 200))
	_check(not view.is_detail_visible(&"Inside"), "旁白没关之前不能点")
	_check(await _until_closed(dialogue), "旁白关掉")
	_check(view.is_open(), "旁白关掉后碗还在，可以细看")
	await _frames(40)
	await _shot("bowl_front")
	await _click(Vector2(714, 200))
	_check(view.is_detail_visible(&"Inside"), "点碗口看碗里")
	await _frames(40)
	await _shot("bowl_inside")
	await _click(Vector2(200, 300))
	_check(not view.is_detail_visible(&"Inside"), "再点一下回到正面")
	await _click(Vector2(723, 480))
	_check(view.is_detail_visible(&"Bottom"), "点碗足看碗底")
	await _frames(40)
	await _shot("bowl_bottom")
	_check(not StoryFlagManager.has_flag(director.FLAG_MEDICINE_MEMORY_SEEN), "细看期间回忆还没开始")
	await _press_interact()
	_check(not view.is_open() and not body.get_input_lock_sources().is_empty(), "离开后锁着输入接回忆")
	var line := false
	for i in 600:
		if dialogue.is_showing():
			line = dialogue.get_current_text() == director.LINIANG_LINE
			break
		await get_tree().physics_frame
	_check(line, "失焦后接丽娘那句，回忆流程照旧")
	level.queue_free()
	await _frames(3)

	# --- 看过回忆：细看完直接还输入 ---
	StoryFlagManager.set_flag(director_flag())
	level = (load(SCENE) as PackedScene).instantiate()
	add_child(level)
	await _frames(3)
	body = level.get_node("Player")
	dialogue = level.get_node("DialogueBox")
	view = level.get_node("BowlInspectView")
	(level.get_node("Props/MedicineBowl") as Interactable).interact(body)
	await _until_closed(dialogue)
	await _frames(40)
	await _press_interact()
	await _frames(40)
	_check(not view.is_open() and body.get_input_lock_sources().is_empty(), "看过回忆后只细看，离开就还输入")

	# --- 石头字条 ---
	(level.get_node("Props/stones") as Interactable).interact(body)
	await _frames(3)
	var note: Control = level.get_node("StoneOverlay/Root/Detail")
	for i in 300:
		if note.is_visible_in_tree():
			break
		if i % 3 == 0:
			dialogue.advance()
		await get_tree().physics_frame
	await _frames(40)
	_check(note.is_visible_in_tree() and dialogue.is_showing(), "石头下的字条和第二段旁白一起显示")
	await _shot("stone_note")
	await _until_closed(dialogue)

	# --- 书案药材 ---
	var desk: Interactable = level.get_node("Props/medicine")
	var desk_image: TextureRect = level.get_node("MedicineOverlay/Root/MedicineImage")
	body.global_position.x = desk.global_position.x + 128.0
	await _frames(60)
	_check((body.get_node("InteractionDetector") as InteractionDetector).get_current_target() == desk,
		"走到书案前，当前目标是书案药材")
	await _shot("desk_room")
	await _press_interact()
	_check(desk_image.is_visible_in_tree() and dialogue.get_current_text() == desk.display_text.split("\n")[0],
		"按 E 出案上药材的近景和旁白")
	_check(desk_image.get_global_rect().is_equal_approx(Rect2(0, 90, 1472, 648)), "近景不压到上下黑边")
	await _frames(40)
	await _shot("desk_1")
	dialogue.advance()
	await _frames(2)
	_check(desk_image.is_visible_in_tree() and dialogue.is_showing(), "翻到第二句时近景还在")
	await _shot("desk_2")
	await _until_closed(dialogue)
	await _frames(3)
	_check(not desk_image.is_visible_in_tree() and body.get_input_lock_sources().is_empty(), "字关掉后近景收起、还输入")

	print("[TEST:interior_01_inspect] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


## 题字旁白的最后一句还在屏上：接着是丽娘的对白，说完回到画前。
func _recognize_mother(view: CanvasLayer, dialogue: Node, director: Node) -> void:
	dialogue.advance()
	await _frames(2)
	var spoken: PackedStringArray = director.PORTRAIT_LINES.split("\n")
	_check(dialogue.get_current_text() == spoken[0]
		and dialogue.get_node("Root/Panel/Margin/HBox/TextColumn/SpeakerLabel").text == "丽娘",
		"题字旁白念完，丽娘当场用对白认出是娘")
	await _frames(40)
	await _shot("portrait_spoken_1")
	await _press_interact()
	_check(view.is_open() and dialogue.get_current_text() == spoken[0], "对白没说完按 E 不会离开")
	dialogue.advance()
	_check(dialogue.get_current_text() == spoken[1], "对白第二句")
	await _shot("portrait_spoken_2")
	dialogue.advance()
	await _frames(40)
	_check(view.is_open() and not dialogue.is_showing(), "对白说完还在画前，可以接着看")


func director_flag() -> StringName:
	return &"interior_01.medicine_memory_seen"


## `at` = 游戏区坐标（PSD 画布像素）。
func _click(at: Vector2) -> void:
	await _frames(30)
	var pos := at + Vector2(0, 90)
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	get_viewport().push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = pos
		event.global_position = pos
		get_viewport().push_input(event, true)
	await _frames(2)


## 画中画在 _process 里认按键，玩家的交互检测在物理帧里认：两种帧都等够，
## 开窗掉帧时才不会漏掉这一下。
func _press_interact() -> void:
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
