extends Node2D
## courtyard_03 第二次循环新增美术的回归（`[TEST:c03_loop2]` 行）。
##
## 覆盖：
##   · 新节点都在、贴图都加载上了；旧的整幅眼珠图（Background/Eye、StatueEyes/Art）已撤掉
##   · 绘制顺序：灯笼区家丁在中景后面、假山花窗家丁在中景上面但只从窗洞里露出来（夹在假山和墙之间）、
##     妈妈 / 木马 / 红布条在中景前面、浮游花在最前景、
##     眼珠压在镂空石像下面
##   · 红布条 4 帧在动
##   · 突脸：走过触发线才闪现、播完消失、写持久 Flag；假山花窗家丁左窗一个 → 右窗两个 → 五个停两帧；柳树妈妈带演出
##     （停住 + 收黑边 + 妈妈自己快闪两下、现身后两秒淡出，屏幕不闪 + 放黑边解锁）；
##     两处妈妈出现的同一刻放音效（和 c01 柳树石像同一个）；
##     回程那两处（墓碑妈妈、灯笼区花窗家丁）香炉回忆做完之前不触发；重进本关不再播
##   · 走过主门：草丛那句限时字幕，不锁玩家，只出一次
##   · 墓碑调查：丽娘的对白，最后碑文那句是字幕；不露出是谁的墓
##   · 眼珠跟着玩家左右偏
##   · 墙下木箱：回忆前和解灯谜时压暗，回忆结束恢复
##   · 红色人头灯笼 + 红光：原版灯笼和解灯谜（灯谜版灯笼）时都收着；香炉回忆结束后
##     原版长图撤掉、换上人头灯笼和红光，跟着灯笼右挪
##
## headless 自动跑并退出（退出码 = 失败数）。

const C03 := "res://scenes/levels/courtyard_03.tscn"
const SCARE_FLAGS: Array[StringName] = [
	&"courtyard_03.scare.servant_windows",
	&"courtyard_03.scare.servant_lantern_window",
	&"courtyard_03.scare.mother_willow",
	&"courtyard_03.scare.mother_tomb",
]
const STORY_FLAGS: Array[StringName] = [
	&"courtyard_03.fire_borrowed",
	&"courtyard_03.inspected.investigation_point_03",
	&"courtyard_03.lanterns_changed",
	&"courtyard_03.incense_memory_finished",
	&"courtyard_03.incense_memory_return_pending",
	&"courtyard_03.box_assembled",
	&"courtyard_03.wall_attempt_finished",
]
const GROUND_Y := 600.0
const MOTHER_STING := "res://assets/audio/sfx/scare/statue_flash_scrape.wav"

var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	WorldTimeManager.reset_state()
	for flag: StringName in SCARE_FLAGS + STORY_FLAGS:
		StoryFlagManager.clear_flag(flag)
	await _test_first_pass()
	await _test_lanterns_during_riddle()
	await _test_return_pass()
	await _test_reload_no_replay()
	for flag: StringName in SCARE_FLAGS + STORY_FLAGS:
		StoryFlagManager.clear_flag(flag)
	print("[TEST:c03_loop2] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _test_first_pass() -> void:
	var level := await _load_level()
	var p: Node2D = level.get_node("Player")

	# 节点与贴图
	for path: String in [
			"Background/Loop2Middle/WindowOpening/ServantPeekWindows/Art/Servant1",
			"Background/BehindMiddle/ServantPeekLanternWindow/Art",
			"Background/Loop2Middle/FloatingFlowers",
			"Background/Loop2Middle/FallenHorse",
			"Background/Loop2Middle/RibbonCleanPatch",
			"Background/Loop2Middle/RedRibbons",
			"Background/Loop2Middle/MotherPeekWillow/Art",
			"Background/Loop2Middle/MotherPeekTomb/Art",
			"StatueEyes/LeftStatue/LeftEye",
			"StatueEyes/LeftStatue/RightEye",
			"StatueEyes/RightStatue/LeftEye",
			"StatueEyes/RightStatue/RightEye",
			"StatueEyes/StatueFront",
			"Lanterns/LanternOne/Art/RedGlows/Glow03",
			"Lanterns/LanternOne/Art/RedGlows/Glow04",
			"Lanterns/LanternOne/Art/RedGlows/Glow05",
			"Lanterns/LanternTwo/Art/RedGlows/Glow01",
			"Lanterns/LanternTwo/Art/RedGlows/Glow02",
			"Lanterns/LanternOne/Art/HeadLanterns/Head03",
			"Lanterns/LanternOne/Art/HeadLanterns/Head04",
			"Lanterns/LanternOne/Art/HeadLanterns/Head06",
			"Lanterns/LanternTwo/Art/HeadLanterns/Head01",
			"Lanterns/LanternTwo/Art/HeadLanterns/Head02",
			"Lanterns/LanternTwo/Art/HeadLanterns/Head05"]:
		var sprite := level.get_node_or_null(path) as Sprite2D
		_check(sprite != null and sprite.texture != null, "节点和贴图在：%s" % path)
	_check(level.get_node_or_null("Background/Eye") == null
		and level.get_node_or_null("StatueEyes/Art") == null, "旧的整幅眼珠图已撤掉")

	# 绘制顺序（z 相同时按树序）
	var back: CanvasItem = level.get_node("Background/Back")
	var behind: CanvasItem = level.get_node("Background/BehindMiddle")
	var middle: CanvasItem = level.get_node("Background/Middle")
	var loop2_middle: CanvasItem = level.get_node("Background/Loop2Middle")
	var front: CanvasItem = level.get_node("Background/Front")
	var statue_eyes: CanvasItem = level.get_node("StatueEyes")
	_check(behind.z_index == back.z_index and behind.get_index() > back.get_index()
		and behind.z_index < middle.z_index, "灯笼区家丁突脸画在远景之上、中景之下")
	# 假山和墙画在同一张中景上：家丁画在中景之上、用窗洞蒙版裁切，才会在假山前、墙后。
	var opening := loop2_middle.get_node("WindowOpening") as Sprite2D
	_check(opening.clip_children == CanvasItem.CLIP_CHILDREN_ONLY and opening.texture != null
		and opening.z_index == 0 and opening.get_index() == 0, "假山花窗家丁画在中景之上，只在窗洞里露出来")
	_check_window_mask(opening)
	_check(loop2_middle.z_index == middle.z_index and loop2_middle.get_index() > middle.get_index()
		and loop2_middle.z_index < p.z_index, "妈妈 / 木马 / 布条在中景之上、玩家之下")
	var flowers := loop2_middle.get_node("FloatingFlowers") as Sprite2D
	var pond := flowers.get_node("BridgePond") as Polygon2D
	_check(not flowers.z_as_relative and flowers.z_index > level.get_node("Lanterns").z_index
		and flowers.z_index > front.z_index and flowers.z_index > p.z_index
		and flowers.material is ShaderMaterial, "桥前浮游花带风摆，画在丽娘和桥栏前")
	_check(pond.texture != null and not pond.z_as_relative and pond.z_index == middle.z_index
		and not loop2_middle.has_node("FlowersOccluder"), "水面补底留在中景，旧花丛遮挡已移除")
	_check(statue_eyes.z_index == front.z_index, "石像和眼珠跟前景同一层（画在前景之后）")
	var statue_front: Node = level.get_node("StatueEyes/StatueFront")
	_check(statue_front.get_index() > level.get_node("StatueEyes/LeftStatue").get_index()
		and statue_front.get_index() > level.get_node("StatueEyes/RightStatue").get_index(),
		"镂空石像压在眼珠上面")
	var lantern_art: Sprite2D = level.get_node("Lanterns/LanternOne/Art")
	_check(is_equal_approx(lantern_art.scale.x, 0.6), "灯笼长图缩放 0.6（人头灯笼和红光按画布坐标摆放的前提）")

	# 红布条在动
	var ribbons: Sprite2D = level.get_node("Background/Loop2Middle/RedRibbons")
	_check(ribbons.hframes == 4, "红布条 4 帧")
	var frame_before := ribbons.frame
	await get_tree().create_timer(1.2).timeout
	_check(ribbons.frame != frame_before, "红布条在换帧")

	# 突脸都还没出现
	var windows: Node = level.get_node("Background/Loop2Middle/WindowOpening/ServantPeekWindows")
	var windows_art: Node2D = windows.get_node("Art")
	var willow: Node = level.get_node("Background/Loop2Middle/MotherPeekWillow")
	var tomb: Node = level.get_node("Background/Loop2Middle/MotherPeekTomb")
	var lantern_window: Node = level.get_node("Background/BehindMiddle/ServantPeekLanternWindow")
	_check(not windows_art.visible and not willow.get_node("Art").visible, "进关时突脸都藏着")

	# 眼珠：玩家在左边 → 往左偏
	var left_statue: Node2D = level.get_node("StatueEyes/LeftStatue")
	# 出生点也在左边，进关后眼珠早就偏过去了：拿组件记下的静止位置比。
	var left_base: Vector2 = left_statue.get(&"_base_position")
	p.global_position = Vector2(900.0, GROUND_Y)
	await _wait_seconds(0.6)
	_check(left_statue.position.x < left_base.x - 1.0, "玩家在左，眼珠往左偏")

	# 主门：走过去才出草丛那句字幕，不停住玩家，到时间自己收，走回来不重复
	var caption: Node = level.get_node("DialogueBox")
	p.global_position = Vector2(1050.0, GROUND_Y)
	await _wait_seconds(0.1)
	_check(not caption.is_showing(), "还在主门调查点前：草丛那句没出来")
	p.global_position = Vector2(1180.0, GROUND_Y)
	await _wait_seconds(0.1)
	_check(caption.is_subtitle_active() and caption.get_current_text() == "这里的草好像更茂盛了。\n是我的错觉吗……",
		"走过主门：出草丛那句字幕（当前「%s」）" % caption.get_current_text())
	_check(not p.call(&"is_input_locked"), "草丛那句不停住玩家")
	await _wait_seconds(2.8)
	_check(not caption.is_showing(), "草丛那句到时间自己收掉")
	p.global_position = Vector2(900.0, GROUND_Y)
	await _wait_seconds(0.1)
	p.global_position = Vector2(1180.0, GROUND_Y)
	await _wait_seconds(0.1)
	_check(not caption.is_showing(), "走回来再经过主门：不重复")

	# 花窗家丁：越过触发线 → 左窗一个 → 右窗两个 → 五个 → 还是五个 → 消失（用户 2026-12-24 定的五帧）、写 Flag
	p.global_position = Vector2(1550.0, GROUND_Y)
	await _wait_seconds(0.1)
	_check(not windows.is_playing(), "还没到 x1600：花窗家丁没出来")
	p.global_position = Vector2(1620.0, GROUND_Y)
	await _wait_seconds(0.1)
	_check(windows_art.visible and _visible_servants(windows_art) == ["Servant1"], "第 1 帧：左窗一个家丁")
	_check(StoryFlagManager.has_flag(&"courtyard_03.scare.servant_windows"), "花窗家丁写了持久 Flag")
	await _wait_seconds(0.4)
	_check(_visible_servants(windows_art) == ["Servant4", "Servant5"], "第 2 帧：右窗两个，左窗空了")
	await _wait_seconds(0.35)
	_check(_visible_servants(windows_art).size() == 5, "第 3 帧：五个一起")
	await _wait_seconds(0.35)
	_check(windows_art.visible and _visible_servants(windows_art).size() == 5, "第 4 帧：还是五个")
	await windows.scare_finished
	_check(not windows_art.visible and windows.has_played(), "花窗家丁播完消失")
	_check(caption.get_current_text() == "……" and p.call(&"is_input_locked"), "突脸完丽娘定一定神")
	caption.advance()
	_check(caption.get_current_text() == "还是小心点吧，别被发现了。", "丽娘第二句")
	caption.advance()
	await _wait_frames(2)
	_check(not caption.is_showing() and not p.call(&"is_input_locked"), "说完还输入")

	# 柳树妈妈：按住右键走过去 → 停住站着（不在原地迈腿）+ 收上下黑边 → 妈妈自己快闪两下
	# → 现身、两秒淡出（屏幕不闪）→ 放黑边、解锁
	var bars: Node = level.get_node("FrameBars")
	var willow_art: Sprite2D = willow.get_node("Art")
	var sprite: AnimatedSprite2D = level.get_node("Player/PlayerVisual/Sprite")
	var normal_height: float = bars.get(&"gameplay_height")
	p.global_position = Vector2(3560.0, GROUND_Y)
	Input.action_press(&"move_right")
	var walk_deadline := Time.get_ticks_msec() + 3000
	while not willow.is_playing() and Time.get_ticks_msec() < walk_deadline:
		await get_tree().process_frame
	_check(willow.is_playing(), "按住右键走到 x3600：演出开始")
	await _wait_seconds(0.1)
	_check(p.call(&"is_input_locked"), "走过 x3600：玩家当场停住（输入锁住）")
	var willow_sting := _sting_of(willow)
	_check(not willow_art.visible, "黑边收好之前妈妈还没出来")
	_check(willow_sting != null and not willow_sting.playing, "柳树妈妈：音效接上了，没提前响")
	var stop_x := p.global_position.x
	while not willow_art.visible and willow.is_playing():
		await get_tree().process_frame
	_check(willow_sting != null and willow_sting.playing, "柳树妈妈：第一下亮起的同一刻放音效")
	_check(is_equal_approx(float(bars.get(&"gameplay_height")), 590.0), "上下黑边收到 590（同追逐战击杀演出）")
	_check(absf(p.global_position.x - stop_x) < 1.0 and sprite.animation == &"idle"
		and p.call(&"get_state") == Player.State.INTERACT,
		"演出中一直按着右键也不走：站着播待机（当前 %s）" % sprite.animation)
	# 眼珠：玩家在右边 → 往右偏
	_check(left_statue.position.x > left_base.x + 1.0, "玩家在右，眼珠往右偏")
	var willow_log := await _watch_flashes(willow)
	_check(not willow_log["screen_flashed"], "柳树妈妈：整个屏幕不闪")
	_check(int(willow_log["shows"]) == 3 and willow_log["flashes_opaque"],
		"妈妈自己快闪两下再现身（亮起 %d 次，应为 3）" % willow_log["shows"])
	_check(willow_log["fades_smoothly"] and int(willow_log["fade_ms"]) > 1900
		and int(willow_log["fade_ms"]) < 2250, "现身后约两秒逐渐淡出（%d 毫秒）" % willow_log["fade_ms"])
	_check(not willow_art.visible, "柳树妈妈播完消失")
	_check(is_equal_approx(float(bars.get(&"gameplay_height")), normal_height)
		and not p.call(&"is_input_locked"), "播完放开黑边、玩家能走了")
	await _wait_seconds(0.3)
	_check(p.global_position.x > stop_x + 5.0, "解锁后还按着右键：接着往右走")
	Input.action_release(&"move_right")

	# 回程那两处：香炉回忆前走过也不触发
	p.global_position = Vector2(6400.0, GROUND_Y)
	await _wait_seconds(0.2)
	_check(not tomb.has_played() and not tomb.get_node("Art").visible, "回忆前走过墓碑：墓碑妈妈不出现")
	_check(not lantern_window.has_played() and not lantern_window.get_node("Art").visible,
		"回忆前走过灯笼区：花窗家丁不出现")

	# 墓碑：丽娘两句 → 碑文字幕（下黑边、没有说话人，不露名字） → 关框解锁
	var dialogue: Node = level.get_node("DialogueBox")
	var speaker: Label = dialogue.get_node("Root/Panel/Margin/HBox/TextColumn/SpeakerLabel")
	p.global_position = Vector2(5425.0, GROUND_Y)
	await _wait_seconds(0.1)
	level.get_node("Props/InvestigationPoint03").interact(p)
	var expected: Array[String] = [
		"刚刚这里好像没有墓碑，什么时候出现的？",
		"蜡烛也都自己点燃了……",
		"墓碑上的字不知为何已经看不清了，认不出是谁的墓碑。",
	]
	for line: String in expected:
		if line != expected[0]:
			dialogue.advance()
		var is_caption := line.begins_with("墓碑上的字")
		_check(dialogue.get_current_text() == line and speaker.visible != is_caption
			and (is_caption or speaker.text == "丽娘") and p.call(&"is_input_locked"),
			"墓碑：%s「%s」" % ["字幕" if is_caption else "丽娘的对话框", line])
	dialogue.advance()
	await _wait_frames(2)
	dialogue.advance()
	_check(dialogue.is_choosing(), "墓碑：说完问要不要借火")
	dialogue.select_choice(1)
	await _wait_frames(2)
	_check(not dialogue.is_showing() and not p.call(&"is_input_locked"), "墓碑：不借就关框、玩家能走")

	# 原版灯笼：人头灯笼和红光都收着
	_check(not _any_settled_lantern_visible(level) and lantern_art.texture != null,
		"原版灯笼时：人头灯笼和红光都收着，原版长图在")
	_check(_box_is_dim(level), "回忆前：墙下木箱压暗")
	await _free_level(level)


func _test_lanterns_during_riddle() -> void:
	StoryFlagManager.set_flag(&"courtyard_03.lanterns_changed")
	var level := await _load_level()
	var lantern_art: Sprite2D = level.get_node("Lanterns/LanternOne/Art")
	_check(not _any_settled_lantern_visible(level) and lantern_art.texture != null,
		"解灯谜（灯谜版灯笼）时：人头灯笼和红光仍收着")
	_check(_box_is_dim(level), "解灯谜时：墙下木箱仍压暗")
	await _free_level(level)


func _test_return_pass() -> void:
	StoryFlagManager.set_flag(&"courtyard_03.incense_memory_finished")
	var level := await _load_level()
	var p: Node2D = level.get_node("Player")
	var lantern_art: Sprite2D = level.get_node("Lanterns/LanternOne/Art")
	var all_shown := true
	for lantern: String in ["LanternOne", "LanternTwo"]:
		all_shown = all_shown and (level.get_node("Lanterns/%s/Art" % lantern) as Sprite2D).texture == null
		for part: String in ["HeadLanterns", "RedGlows"]:
			all_shown = all_shown and (level.get_node("Lanterns/%s/Art/%s" % [lantern, part]) as CanvasItem).visible
	_check(all_shown, "回忆结束：原版长图撤掉，换上人头灯笼和红光")
	_check(not _box_is_dim(level), "回忆结束：墙下木箱恢复原亮度")
	var head: Node2D = level.get_node("Lanterns/LanternOne/Art/HeadLanterns/Head03")
	var glows: Node2D = level.get_node("Lanterns/LanternOne/Art/RedGlows")
	_check(is_equal_approx(lantern_art.position.x, 450.0)
		and is_equal_approx(glows.global_position.x, 450.0)
		and is_equal_approx(head.global_position.x, 450.0 + 11560.0 * 0.6),
		"回忆结束：灯笼右挪，人头灯笼和红光跟着挪")
	var tomb: Node = level.get_node("Background/Loop2Middle/MotherPeekTomb")
	var lantern_window: Node = level.get_node("Background/BehindMiddle/ServantPeekLanternWindow")
	p.global_position = Vector2(4900.0, GROUND_Y)
	await _wait_seconds(0.1)
	_check(tomb.is_playing(), "回程走过 x4850：墓碑妈妈开始播")
	var tomb_log := await _watch_blackouts(tomb)
	_check(int(tomb_log["shows"]) == 1 and tomb_log["shown_in_black"] and tomb_log["hidden_in_black"]
		and int(tomb_log["blackouts"]) >= 3, "墓碑妈妈也是全屏闪黑、只露一面")
	_check(tomb_log["sting_on_time"] and not tomb_log["sting_early"], "墓碑妈妈：出现的同一刻放音效")
	_check(not tomb.get_node("Art").visible, "墓碑妈妈播完消失")
	p.global_position = Vector2(6400.0, GROUND_Y)
	await _wait_seconds(0.1)
	var art: Sprite2D = lantern_window.get_node("Art")
	_check(art.visible and art.position == Vector2(11273, 453), "回程走过 x6350：灯笼区花窗家丁闪现")
	await lantern_window.scare_finished
	_check(not art.visible, "灯笼区花窗家丁播完消失")
	await _free_level(level)


func _test_reload_no_replay() -> void:
	var level := await _load_level()
	var all_played := true
	for path: String in [
			"Background/Loop2Middle/WindowOpening/ServantPeekWindows",
			"Background/BehindMiddle/ServantPeekLanternWindow",
			"Background/Loop2Middle/MotherPeekWillow",
			"Background/Loop2Middle/MotherPeekTomb"]:
		all_played = all_played and level.get_node(path).has_played()
	_check(all_played, "重进本关：四处突脸都不再播")
	var p: Node2D = level.get_node("Player")
	p.global_position = Vector2(1950.0, GROUND_Y)
	await _wait_seconds(0.1)
	_check(not level.get_node("Background/Loop2Middle/WindowOpening/ServantPeekWindows/Art").visible, "重进后走过花窗不再闪现")
	await _free_level(level)


# --- 工具 ----------------------------------------------------------------------

func _load_level() -> Node:
	var level := (load(C03) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	return level


func _free_level(level: Node) -> void:
	level.queue_free()
	await _wait_frames(2)


## 花窗里此刻亮着的家丁节点名。
func _visible_servants(art: Node2D) -> Array:
	return art.get_children().filter(func(child: CanvasItem) -> bool: return child.visible).map(
		func(child: Node) -> String: return String(child.name))


## 窗洞蒙版：假山那块是开的（家丁挡住假山），窗棂和墙是关的（墙挡住家丁）。坐标是 PSD 画布坐标。
func _check_window_mask(opening: Sprite2D) -> void:
	var image := opening.texture.get_image()
	var alpha_at := func(canvas_pos: Vector2i) -> float:
		return image.get_pixelv(canvas_pos - Vector2i(opening.offset)).a
	_check(alpha_at.call(Vector2i(3450, 620)) > 0.99 and alpha_at.call(Vector2i(3840, 620)) > 0.99,
		"窗洞里的假山不挡家丁")
	_check(alpha_at.call(Vector2i(3474, 620)) < 0.01 and alpha_at.call(Vector2i(3864, 620)) < 0.01
		and alpha_at.call(Vector2i(3700, 620)) < 0.01, "窗棂和墙挡住家丁")


## 从 `Art` 第一次亮起盯到播完：亮起几次、快闪时是不是全亮、最后一次亮起到消失多久、
## 透明度是不是一路往下走（中途没有突然消失）、屏幕有没有跟着闪。
func _watch_flashes(scare: Node) -> Dictionary:
	var art: CanvasItem = scare.get_node("Art")
	var log := {"shows": 0, "flashes_opaque": true, "fade_ms": 0, "fades_smoothly": true,
		"screen_flashed": false}
	var was_visible := false
	var shown_at := 0
	var last_alpha := 1.0
	while scare.is_playing():
		log["screen_flashed"] = log["screen_flashed"] or scare.has_node("ScreenBlackout")
		if art.visible and not was_visible:
			log["shows"] += 1
			log["flashes_opaque"] = log["flashes_opaque"] and art.modulate.a > 0.9
			shown_at = Time.get_ticks_msec()
			last_alpha = art.modulate.a
		elif art.visible:
			log["fades_smoothly"] = log["fades_smoothly"] and art.modulate.a <= last_alpha
			last_alpha = art.modulate.a
		elif was_visible:
			log["fade_ms"] = Time.get_ticks_msec() - shown_at
		was_visible = art.visible
		await get_tree().process_frame
	log["fades_smoothly"] = log["fades_smoothly"] and last_alpha < 0.1
	return log


## 突脸的音效播放器（没接 `sting` 就是 null）；顺便确认用的是 c01 柳树石像那一个。
func _sting_of(scare: Node) -> AudioStreamPlayer:
	for child: Node in scare.get_children():
		var player := child as AudioStreamPlayer
		if player != null and player.stream != null and player.stream.resource_path == MOTHER_STING:
			return player
	return null


## 从现在盯到播完：黑了几下、`Art` 出现几次、在第几下黑时出现、露面多久、出现和消失是不是都藏在黑里、
## 音效是不是在出现的同一刻响。
func _watch_blackouts(scare: Node) -> Dictionary:
	var art: CanvasItem = scare.get_node("Art")
	var log := {"blackouts": 0, "shows": 0, "appear_on": 0, "seen_ms": 0,
		"shown_in_black": true, "hidden_in_black": true, "covers_screen": true, "opaque": true,
		"sting_on_time": false, "sting_early": false}
	var sting := _sting_of(scare)
	var was_black := false
	var was_visible := art.visible
	var seen_from := 0
	while scare.is_playing():
		var layer := scare.get_node_or_null("ScreenBlackout")
		var black: ColorRect = null if layer == null else layer.get_child(0) as ColorRect
		var is_black := black != null and black.visible
		if is_black and not was_black:
			log["blackouts"] += 1
			log["covers_screen"] = log["covers_screen"] \
				and black.get_global_rect().encloses(get_viewport().get_visible_rect())
			log["opaque"] = log["opaque"] and black.color == Color.BLACK
		if art.visible and not was_visible:
			log["shows"] += 1
			log["appear_on"] = log["blackouts"]
			log["shown_in_black"] = log["shown_in_black"] and is_black
			log["sting_on_time"] = sting != null and sting.playing
		elif was_visible and not art.visible:
			log["hidden_in_black"] = log["hidden_in_black"] and is_black
		if art.visible and not is_black and seen_from == 0:
			seen_from = Time.get_ticks_msec()
		elif seen_from > 0 and is_black and log["seen_ms"] == 0:
			log["seen_ms"] = Time.get_ticks_msec() - seen_from
		log["sting_early"] = log["sting_early"] or (log["shows"] == 0 and sting != null and sting.playing)
		was_black = is_black
		was_visible = art.visible
		await get_tree().process_frame
	return log


func _box_is_dim(level: Node) -> bool:
	var box: CanvasItem = level.get_node("Props/WestWall/BoxSkeleton")
	return box.self_modulate.v < 0.9


func _any_settled_lantern_visible(level: Node) -> bool:
	for path: String in [
			"Lanterns/LanternOne/Art/HeadLanterns", "Lanterns/LanternOne/Art/RedGlows",
			"Lanterns/LanternTwo/Art/HeadLanterns", "Lanterns/LanternTwo/Art/RedGlows"]:
		if (level.get_node(path) as CanvasItem).visible:
			return true
	return false


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:c03_loop2] %s  %s" % ["PASS" if condition else "FAIL", label])


## 按真实时间等：无头模式下几个物理帧可能挤在同一次主循环里，_process 还没跑。
func _wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
	await get_tree().process_frame


func _wait_frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
