extends Node2D
## 主屋「木头 → 娘的独白 → 坠墙真相 → 灵堂 → 香炉」整条链的冒烟测试：信读完就结束；还差画像 / 药碗时只提一句；
## 最后一样看完木头才醒（阶段 4、发光、响、提示按 Tab）；没点开不往下走，香炉也不出现；梦奁里那一页
## 「拿出来看」→ 箱盖缺口 → 黑屏独白（逐句、街声起落）→ 真相 → 灵堂（没有台词）→ 回到屋里（不闪一下）→ 一亮香炉就出现 → 人走近香炉才闪现；
## 四种读档都恢复得对。自动退出（退出码 = 失败数）。
## 开窗跑并带 `-- --out=<目录>`：顺便存截图。

const SCENE := "res://scenes/levels/interior_01.tscn"
const BOX := "res://scenes/ui/memory_box_ui.tscn"
const TOAST := "res://scenes/ui/memory_toast.tscn"
const LAST_FRAGMENT: Texture2D = preload(
	"res://assets/art/sprites/interactables/hallway_chase/last_fragment_inset.png")
const TRUNK := &"travel_trunk_fragment"
const HAIRPIN := &"mountain_bird_hairpin"
const SHELF_DONE: Array[StringName] = [&"interior_01.mirror_memory_seen", &"interior_01.shelf_puzzle_solved"]

var _pass_count := 0
var _fail_count := 0
var _out := ""
var _level: Node = null
var _body: Node2D = null
var _director: Node = null
var _dialogue: Node = null
var _box: CanvasLayer = null
var _art: Node2D = null
var _glow: Node = null


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	_run.call_deferred()


func _run() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.reset()
	MemoryManager.reset()
	for flag in SHELF_DONE:
		StoryFlagManager.set_flag(flag)
	MemoryManager.set_memory_stage(TRUNK, 3)
	MemoryManager.mark_as_read(TRUNK)
	MemoryManager.unlock_memory(HAIRPIN)
	await _spawn()

	# --- 1. 读信 ---
	_body.global_position.x = 4937.0
	await _frames(5)
	_director.call("_on_letter_examined", _body)
	var view: VerticalLetterView = _director.call("get_letter_view")
	var captions: Array[String] = []
	for i in 3000:
		await get_tree().process_frame
		if not view.is_showing() and i > 30:
			break
		var caption := view.get_caption_text()
		if not caption.is_empty() and not captions.has(caption):
			captions.append(caption)
		view.advance()
	_check(captions == [_director.LETTER_INTRO, _director.LETTER_CLOSING, _director.LETTER_HIDDEN_NOTE],
		"信读完：没写完 → 纸保存得很好、放了很久，然后收掉")
	_check(await _until(func() -> bool: return _dialogue.is_showing(), 60)
		and _dialogue.get_current_text() == _director.LETTER_THOUGHT, "丽娘接一句：为什么没有写完")
	await _shot("01_letter_thought")
	# 下一句会紧接着出来，所以只按到这一句没了为止。
	for i in 200:
		if _dialogue.get_current_text() != _director.LETTER_THOUGHT:
			break
		_dialogue.advance()
		await get_tree().process_frame

	# --- 2. 画像、药碗还没看 → 只提一句 ---
	_check(await _until(func() -> bool: return _dialogue.is_showing(), 60)
		and _dialogue.get_current_text() == _director.MORE_TO_SEE_LINE, "还差画像 / 药碗：提一句")
	await _press_tab()
	_check(not _box.is_open() and _dialogue.is_showing(), "普通台词放着时按 Tab 打不开梦奁")
	await _close_dialogue()
	await _wait(0.5)
	_check(not _flag("fragment_awake") and not _glow.is_active(), "没看全之前木头不醒")
	StoryFlagManager.set_flag(_director.FLAG_MEDICINE_MEMORY_SEEN)
	var portrait: CanvasLayer = _level.get_node("PortraitInspectView")
	_director.call("_on_portrait_examined", _body)
	await _frames(5)
	_dialogue.select_choice(0)
	_check(await _until(func() -> bool:
		return _dialogue.get_current_text() == _director.PORTRAIT_FACE_TEXT.split("\n")[0], 600),
		"画像：选「伸手揭开」直接展开，接旁白")
	await _close_dialogue()
	portrait.call("show_detail", _director.PORTRAIT_INSCRIPTION)
	for i in 60:
		if _dialogue.get_current_text() == _director.PORTRAIT_LINES:
			break
		_dialogue.advance()
		await get_tree().process_frame
	_check(_dialogue.get_current_text() == _director.PORTRAIT_LINES, "看到题字，当场认出是娘")
	await _close_dialogue()
	portrait.call("request_leave")
	await _frames(30)
	_check(MemoryManager.get_current_stage(HAIRPIN) == 1, "有山鸟簪：簪子进入「母亲佩戴过」")

	# --- 3. 最后一样看完 → 木头醒 ---
	_check(await _until(func() -> bool: return _dialogue.is_showing(), 240)
		and _dialogue.get_current_text() == "刚刚捡起的碎片好像有了新的动静。", "木头响，提示看梦奁")
	_check(MemoryManager.get_current_stage(TRUNK) == 4
		and MemoryManager.get_unread_state(TRUNK) == MemoryManager.UNREAD_UPDATED, "木头进入阶段 4、标成有新页")
	_check(_glow.is_active() and _glow.get_knock_count() == 1, "人身上发光、响了一声")
	await _wait(0.6)
	await _shot("03_awake")
	await _close_dialogue()
	_check(_body.get_input_lock_sources().is_empty(), "提示完还输入")
	await _wait(1.3)
	await _shot("04a_between")
	_glow.set(&"_until_knock", 0.05)
	await _wait(0.2)
	await _shot("04b_knock")
	_check(_glow.get_knock_count() == 2 and _level.get_node("MemoryToast").pending_count() > 0,
		"不去看：隔一阵再响一声、再提示")
	_check(not _art.call("is_shown") and not _truth().is_playing(), "没点开之前不往下走，香炉也没出现")

	# --- 4. 梦奁 → 拿出来看 ---
	_box.open()
	_check(not _box.is_entry_action_visible(), "刚打开没有动作按钮")
	_box.call("_on_slot_pressed", HAIRPIN)
	_check(not _box.is_entry_action_visible(), "别的信物没有动作按钮")
	_box.call("_on_slot_pressed", TRUNK)
	_check(_box.is_entry_action_visible(), "木头那页有「拿出来看」")
	var icon: TextureRect = _box.get_node("Root/DetailPanel/Icon")
	_check(icon.visible and icon.texture == LAST_FRAGMENT, "那页配的是游廊捡到碎片时的那张图")
	var trunk_data := MemoryManager.get_memory_data(TRUNK)
	_check(trunk_data.get_stage_icon(2) == trunk_data.icon and trunk_data.get_stage_icon(3) == LAST_FRAGMENT,
		"前三块还是原来的木板图，游廊那块起换图")
	await _wait(0.3)
	await _shot("05_box")
	_box.close()
	await _frames(3)
	_check(not _truth().is_playing() and _body.get_input_lock_sources().is_empty(), "只看不拿：合上就回屋里")
	_body.global_position.x = 3500.0  # 离香炉远一点，后面验证人在远处香炉也照样出现
	_box.open()
	_box.call("_on_slot_pressed", TRUNK)
	var lid_spoke := [false]
	var note_lid_line := func(_line: String) -> void: lid_spoke[0] = true
	_dialogue.line_shown.connect(note_lid_line)
	_box.press_entry_action()
	_check(not _box.is_open() and not get_tree().paused, "按下后梦奁合上、解除暂停")
	_check(_body.get_input_lock_sources().has(_director.TRUTH_LOCK), "整段锁输入")
	var bgm: LevelBgm = _level.get_node("TruthBgm")
	_check(bgm.playing, "一点「拿出来看」回忆的音乐就起")
	var lid := _level.get_node("LidGapView")
	_check(await _until(func() -> bool: return lid.is_open(), 120) and lid.frames[0] == LAST_FRAGMENT, "拿出来看也是同一张图")
	await _wait(1.8)
	_check(lid.is_open() and not _mono().is_playing(), "箱盖的画自己停一会儿，看得清")
	await _shot("06_lid")
	_check(await _until(func() -> bool: return _mono().is_playing(), 300) and not lid_spoke[0], "箱盖那里没有台词，自己接到独白")
	_dialogue.line_shown.disconnect(note_lid_line)

	# --- 5. 娘的独白 → 真相 → 灵堂 → 回屋 ---
	await _run_monologue()
	_check(await _until(func() -> bool: return _dialogue.is_showing(), 60)
		and _dialogue.get_current_text() == _director.MONOLOGUE_AFTER_LINE and not _truth().is_playing(),
		"独白放完还黑着，丽娘叫一声阿娘")
	var face := (_dialogue.get_node("Root/Portrait") as TextureRect)
	var face_art := face.texture as AtlasTexture
	_check(face.is_visible_in_tree() and face_art != null and face_art.atlas == _director.LINIANG_SCARED
		and face_art.region == (_dialogue.liniang_portrait as AtlasTexture).region, "这一声用惊恐立绘，裁切和平时一样")
	await _shot("06c_after_monologue")
	await _close_dialogue()
	_check(await _until(func() -> bool: return _truth().is_playing(), 120), "独白之后接坠墙真相")
	_check(bgm.playing and _truth().is_music_playing() and not (_level.get_node("Bgm") as LevelBgm).playing,
		"音乐一路放进坠墙真相，屋里的音乐没混进来")
	var music_back := [false]
	_truth().connect(&"frame_shown", func(step: int) -> void:
		music_back[0] = music_back[0] or (_truth().get_psd_frame(step - 1) > 8 and bgm.playing))
	_check(_mono().get_overlay() != null and _mono().get_overlay().layer < _truth().canvas_layer,
		"独白的黑底垫在真相下面，画面从黑里亮起来")
	var mourning := [false]
	var spoke := [false]
	_truth().connect(&"mourning_shown", func() -> void: mourning[0] = true)
	_dialogue.line_shown.connect(func(_line: String) -> void: spoke[0] = spoke[0] or _truth().is_playing())
	_check(await _until(func() -> bool: return mourning[0], 1800), "放到灵堂")
	await _shot("07_mourning")
	var fade: ScreenFade = _level.get_node("MemoryFade")
	var opaque_on_finish := [false]
	_truth().finished.connect(func() -> void: _note_opaque.call_deferred(fade, opaque_on_finish))
	_check(await _until(func() -> bool: return not _truth().is_playing(), 1800), "灵堂不等人，自己演完")
	_check(not spoke[0], "坠墙和灵堂里一句台词都没有")
	_check(not music_back[0] and not bgm.playing, "过了第一次花屏音乐就停，到演完都没再响")
	await _frames(2)
	_check(_mono().get_overlay() == null, "演完收掉独白的黑底")
	_check(opaque_on_finish[0], "演完那一帧黑幕已经接住（不闪一下屋里）")
	_check(not _box.is_entry_action_visible() and _flag("wall_truth_seen"), "记下看过真相")
	# 人在远处时操作一还就接着说「闻到香」，对话框又会锁上，所以只看这段演出自己的锁。
	_check(await _until(func() -> bool: return not _body.get_input_lock_sources().has(_director.TRUTH_LOCK), 600)
		and not fade.is_opaque(), "亮回屋里、放开演出的锁")
	_check(_art.call("is_shown") and not _glow.is_active(), "一退出回忆香炉就出现（人在远处也一样）、身上不发光")
	await _shot("08_back")

	# --- 6. 人在远处：闻到香来指路，走过去就能调查 ---
	_check(await _until(func() -> bool: return _dialogue.is_showing(), 240)
		and _dialogue.get_current_text() == _director.INCENSE_SCENT_LINE, "离得远：闻到香来指路")
	await _close_dialogue()
	var point: Interactable = _level.get_node("Props/IncenseBurnerPoint")
	_body.global_position.x = 4860.0
	_check(await _until(func() -> bool:
		return _body.get_node("InteractionDetector").get_current_target() == point, 180)
		and _body.get_input_lock_sources().is_empty(), "走过去：香炉可以调查、输入已还")
	var eye := (point.get_node("EyeAnchor") as Node2D).global_position
	var size: Vector2 = _art.unlit_texture.get_size() * _art.global_scale
	_check(Rect2(_art.global_position, size).grow(-size.x * 0.25).has_point(eye), "调查点落在炉身上")
	await _wait(0.5)
	await _shot("09_incense")
	_director.call("_play_wall_truth")
	_check(not _truth().is_playing(), "看过之后不会再触发")
	await _despawn()

	# --- 7. 读档 ---
	_out = ""
	StoryFlagManager.clear_flag(&"interior_01.wall_truth_seen")
	MemoryManager.mark_as_read(TRUNK)
	await _spawn()
	_check(_glow.is_active() and _glow.get_knock_count() == 0 and not _art.call("is_shown"),
		"读档：醒了没看 → 接着发光，先不响")
	_box.open()
	_box.call("_on_slot_pressed", TRUNK)
	_check(_box.is_entry_action_visible(), "读档：木头那页还能「拿出来看」")
	_box.close()
	await _despawn()

	StoryFlagManager.clear_flag(&"interior_01.fragment_awake")
	await _spawn()
	_check(await _until(func() -> bool: return _flag("fragment_awake"), 240), "读档：该醒没来得及醒 → 补上")
	await _until(func() -> bool: return _dialogue.is_showing(), 120)
	_check(_dialogue.get_current_text() == "刚刚捡起的碎片好像有了新的动静。", "提示的第一句刚出来")
	await _press_tab()
	_check(_box.is_open() and not _dialogue.is_showing(), "不用按空格：直接按 Tab 就收掉字幕、打开梦奁")
	_check(_body.get_input_lock_sources() == [_box.LOCK_SOURCE], "提示自己的锁已放开，只剩梦奁的")
	_box.call("_on_slot_pressed", TRUNK)
	_check(_box.is_entry_action_visible(), "这样打开也有「拿出来看」")
	await _press_tab()
	await _frames(3)
	_check(not _box.is_open() and not get_tree().paused and not _dialogue.is_showing()
		and _body.get_input_lock_sources().is_empty(), "再按 Tab 合上：输入还了、字幕不会再冒出来")
	await _despawn()

	StoryFlagManager.set_flag(&"interior_01.wall_truth_seen")
	await _spawn()
	_check(_art.call("is_shown") and not _glow.is_active(), "读档：看过真相 → 香炉在、不发光")
	await _despawn()

	print("[TEST:interior_01_truth] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


## 逐句推进独白，同时记下每句出来时街声有多响。
func _run_monologue() -> void:
	var lines: Array = _mono().LINES
	var shown: Array[String] = []
	var street: Array[float] = []
	var pictured: Array[StringName] = []
	var music := true
	var started: Array[int] = [-1]
	var wordless_heard := false
	_mono().line_started.connect(func(index: int) -> void: started[0] = index)
	_check(await _until(func() -> bool: return _mono().is_playing(), 120), "沉黑，开始独白")
	_check(not _truth().is_playing(), "独白没完之前不放真相")
	for i in 6000:
		if not _mono().is_playing():
			break
		var text: String = _mono().get_overlay().get_current_text()
		if started[0] >= 0 and lines[started[0]][0] == "" and _mono().get_street_level() > 0.0:
			wordless_heard = true
		if not text.is_empty() and (shown.is_empty() or shown[-1] != text):
			await _wait(0.15)
			music = music and (_level.get_node("TruthBgm") as LevelBgm).playing
			shown.append(text)
			street.append(_mono().get_street_level())
			pictured.append(_mono().get_picture_id())
			if shown.size() in [1, 2, 3, 4, 7, 8, 9, 14]:
				await _shot("06b_line%02d" % shown.size())
		_mono().get_overlay().advance()
		await get_tree().process_frame
	_check(shown == lines.map(func(line: Array) -> String: return line[0]).filter(
		func(line: String) -> bool: return not line.is_empty()), "每句按顺序都放到")
	_check(wordless_heard, "没有字的那一屏只听得见街声")
	var first: int = _index_of_cue(&"street_far") + 1
	var wish: int = _index_of_text(shown, "神明在上")
	_check(street.slice(0, first).max() == 0.0, "听见之前没有街声")
	var climbed: int = _index_of_text(shown, "攀上墙头")
	var last_seen: int = _index_of_text(shown, "一墙之隔")
	var box_line: int = _index_of_text(shown, "往来江州时所带")
	_check(climbed >= 0 and climbed < last_seen and last_seen < wish and box_line >= 0, "墙头、一墙之隔、许愿、箱子那几句都在，先后没乱")
	_check(range(shown.size()).all(func(i: int) -> bool:
		if i == box_line:
			return pictured[i] == _mono().BOX
		return pictured[i] == (_mono().ON_WALL if i >= climbed and i <= last_seen else &"")),
		"说到箱子来历配箱子的图，攀上墙头到一墙之隔是她坐在墙头的画，其余（含“也罢”和许愿）全黑")
	_check(street.slice(first, last_seen + 1).min() > 0.0, "从听见到一墙之隔一直有街声")
	_check(street.slice(wish).max() == 0.0, "许愿时街声全静")
	_check(music, "整段独白音乐没断过")


func _index_of_text(shown: Array[String], part: String) -> int:
	for i in shown.size():
		if shown[i].contains(part):
			return i
	return -1


func _index_of_cue(cue: StringName) -> int:
	var lines: Array = _mono().LINES
	for i in lines.size():
		if lines[i][1] == cue:
			return i
	return -1


func _mono() -> Node:
	return _level.get_node("Cutscenes/MotherMonologue")


func _spawn() -> void:
	_level = (load(SCENE) as PackedScene).instantiate()
	# 独立运行时这两个由 LevelBase 现装；这里当子场景实例化，自己装上。
	_box = (load(BOX) as PackedScene).instantiate()
	_box.name = "MemoryBoxUI"
	_level.add_child(_box)
	var toast := (load(TOAST) as PackedScene).instantiate()
	toast.name = "MemoryToast"
	_level.add_child(toast)
	add_child(_level)
	_body = _level.get_node("Player")
	_box.set_player(_body)
	_director = _level.get_node("StoryDirector")
	_dialogue = _level.get_node("DialogueBox")
	_art = _level.get_node("Props/IncenseBurner")
	_glow = _level.get_node("Player/KeepsakeGlow")
	_director.set(&"fragment_wake_delay", 0.3)
	_director.set(&"incense_appear_delay", 0.1)
	_director.set(&"truth_black_hold", 0.2)
	_director.set(&"truth_back_duration", 0.4)
	_truth().playback_speed = 8.0
	for property: StringName in [&"to_black_seconds", &"before_first_seconds", &"listen_seconds", &"wordless_seconds",
			&"silence_seconds", &"after_last_seconds", &"street_in_seconds", &"street_open_seconds",
			&"picture_in_seconds", &"picture_alone_seconds", &"picture_out_seconds",
			&"box_in_seconds", &"box_alone_seconds", &"box_out_seconds"]:
		_mono().set(property, 0.15)
	_mono().set(&"line_fade_seconds", 0.05)
	await _frames(5)


func _despawn() -> void:
	_level.queue_free()
	await _frames(3)


func _truth() -> Cutscene:
	return _level.get_node("Cutscenes/WallTruth") as Cutscene


func _note_opaque(fade: ScreenFade, result: Array) -> void:
	result[0] = fade.is_opaque()


func _flag(short_name: String) -> bool:
	return StoryFlagManager.has_flag(StringName("interior_01." + short_name))


## 按一下 Tab 再松开。梦奁打开时世界是暂停的，所以等 process 帧。
func _press_tab() -> void:
	Input.action_press(&"open_memory_box")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(&"open_memory_box")
	await get_tree().process_frame
	await get_tree().process_frame


func _close_dialogue() -> void:
	for i in 200:
		if not _dialogue.is_showing():
			break
		_dialogue.advance()
		await get_tree().process_frame
	await _frames(2)


func _shot(label: String) -> void:
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [_out, label])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(cond: Callable, max_frames: int = 600) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return bool(cond.call())


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:interior_01_truth] %s  %s" % ["PASS" if condition else "FAIL", label])
