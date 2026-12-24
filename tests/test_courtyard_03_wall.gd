extends Node2D
## 箱子碎片后两块 + courtyard_03 回程墙下（第二次尝试）的冒烟测试（`[TEST:c03_wall]` 行）。
##
## 覆盖：
##   · c02：没捡碎片出口不放行；走过不自动捡，按 E → 画中画 → 再按一下收下第二块
##     （梦奁推进一阶）、读档不再出现
##   · 香炉回忆：三段看完后先说一句 → 弹出盖子的画中画 → 再按一下收下第三块碎片
##     （梦奁再推进一阶）、不重复推进
##   · c03 回程墙下：右闸门先关着、墙下只有底座 + 后板 → 拼箱子 → 站上去进记忆 → 撑不上去 →
##     被家丁发现（闪一下多一批家丁脑袋、批间不闪，挤满后不再闪 → 台词 → 丽娘摔下箱子 → 停在全黑）→
##     从站上箱子到摔下去丽娘一直是背影，黑下来换回 →
##     写完成 Flag、箱子完好 → 切到游廊
##   · 演完后读档：箱子保持拼好、不能再交互
##
## headless 自动跑并退出（退出码 = 失败数）。

const C02 := "res://scenes/levels/courtyard_02.tscn"
const C03 := "res://scenes/levels/courtyard_03.tscn"
const C03_MEMORY := "res://scenes/levels/courtyard_03_incense_memory.tscn"
const TRUNK := &"travel_trunk_fragment"
const FLAGS: Array[StringName] = [
	&"courtyard_02.box_fragment_taken",
	&"courtyard_03.box_fragment_taken",
	&"courtyard_03.box_assembled",
	&"courtyard_03.wall_attempt_finished",
	&"courtyard_03.wall_memory_seen",
	&"courtyard_03.incense_memory_return_pending",
]

var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	WorldTimeManager.reset_state()
	for flag: StringName in FLAGS:
		StoryFlagManager.clear_flag(flag)
	MemoryManager.reset()
	MemoryManager.unlock_memory(TRUNK)  # c01 已经拿到第一块
	await _test_c02_fragment()
	await _test_memory_fragment()
	StoryFlagManager.set_flag(&"courtyard_03.lanterns_changed")
	StoryFlagManager.set_flag(&"courtyard_03.incense_memory_finished")
	await _test_c03_escape()
	await _test_c03_reload_after_wall()
	print("[TEST:c03_wall] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _test_c02_fragment() -> void:
	# 出口还要读过药圃笔记（那道门槛在 test_courtyard_02_statue 里测），这里只看碎片。
	StoryFlagManager.set_flag(&"courtyard_02.herb_note_found")
	var level = (load(C02) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var p: Node2D = level.get_node("Player")
	var dialogue = level.get_node("DialogueBox")
	var director = level.get_node("StoryDirector")
	var pickup: Interactable = level.get_node("Props/BoxFragment")
	var left_to: Array[String] = [""]
	level.level_left.connect(func(target: String) -> void: left_to[0] = target)

	# 没捡碎片就走到出口：不切关，给一句念头
	p.global_position = Vector2(5000.0, 586.0)
	await _wait_frames(4)
	_check(left_to[0] == "" and dialogue.is_showing()
		and dialogue.get_current_text() == director.FRAGMENT_REMINDER, "c02：没捡碎片，出口不放行")
	dialogue.hide_box()

	# 走过不再自动捡；按 E → 画中画 → 再按一下 → 收下
	p.global_position = Vector2(2600.0, 586.0)
	await _wait_frames(4)
	_check(not StoryFlagManager.has_flag(&"courtyard_02.box_fragment_taken"), "c02：走过不会自动捡")
	_check(pickup.visible and pickup.monitorable, "c02：碎片躺在路上可以调查")
	pickup.interact(p)
	await _wait_frames(2)
	var view: CanvasLayer = pickup.get_inset_view()
	_check(view.is_open(), "c02：按 E 弹出画中画")
	_check(not StoryFlagManager.has_flag(&"courtyard_02.box_fragment_taken"), "c02：只看画中画还没收下")
	view.request_collect()
	_check(await _until(func() -> bool: return dialogue.is_showing(), 300), "c02：收下后有一句说明")
	_check(StoryFlagManager.has_flag(&"courtyard_02.box_fragment_taken"), "c02：再按一下收下碎片")
	_check(MemoryManager.get_current_stage(TRUNK) == 1, "c02：梦奁【箱子碎片】推进到第二块")
	_check(not view.is_open(), "c02：收下后画中画收起")
	await _pump_dialogue(dialogue)
	await _wait_frames(3)
	_check(not p.is_input_locked(), "c02：说明放完还输入")
	level.queue_free()
	await _wait_frames(2)
	level = (load(C02) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	_check(not level.get_node("Props/BoxFragment").visible, "c02 读档：碎片不再出现")
	level.queue_free()
	await _wait_frames(2)
	StoryFlagManager.clear_flag(&"courtyard_02.herb_note_found")


func _test_memory_fragment() -> void:
	var level = (load(C03_MEMORY) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(3)
	var director = level.get_node("StoryDirector")
	var dialogue = level.get_node("DialogueBox")
	var view: CanvasLayer = level.get_node("FragmentInsetView")
	var inset_tex: Texture2D = director.box_fragment_inset
	_check(inset_tex != null and inset_tex.resource_path.ends_with("inset_03.png"), "回忆：第三块配的是盖子的画中画")
	director._grant_box_fragment()
	_check(await _until(func() -> bool: return view.is_open(), 300, dialogue), "回忆：前一句放完弹出画中画")
	_check(not dialogue.is_showing(), "回忆：画中画开着时没有对白挡着")
	_check((view.get_node("Root/Inset") as TextureRect).texture == inset_tex, "回忆：画中画显示的是盖子")
	_check(not StoryFlagManager.has_flag(&"courtyard_03.box_fragment_taken"), "回忆：只看画中画还没收下")
	view.request_collect()
	_check(await _until(func() -> bool: return dialogue.is_showing(), 300), "回忆：收下后有一句")
	_check(StoryFlagManager.has_flag(&"courtyard_03.box_fragment_taken"), "回忆：再按一下收下第三块碎片")
	_check(MemoryManager.get_current_stage(TRUNK) == 2, "回忆：梦奁【箱子碎片】推进到第三块")
	_check(not view.is_open(), "回忆：收下后画中画收起")
	await _pump_dialogue(dialogue)
	_check(not dialogue.is_showing(), "回忆：说明放完")
	director._grant_box_fragment()
	await _wait_frames(2)
	_check(MemoryManager.get_current_stage(TRUNK) == 2 and not dialogue.is_showing(), "回忆：不会重复推进")
	level.queue_free()
	await _wait_frames(2)


func _test_c03_escape() -> void:
	var level = (load(C03) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(4)
	var p: Player = level.get_node("Player")
	var director = level.get_node("StoryDirector")
	var dialogue = level.get_node("DialogueBox")
	var box_spot: Interactable = level.get_node("Props/WestWall/BoxSpot")
	var box_ui = level.get_node("BoxAssembly")
	var memory = level.get_node("Cutscenes/WallMemory")
	var gate: CollisionShape2D = level.get_node("Bounds/GateWallRight/CollisionShape2D")
	var lantern: Node2D = level.get_node("Props/WestWall/WatchLantern")
	var tint: CanvasLayer = level.get_node("SlowTint")

	_check(not gate.disabled, "回程墙下这段之前右闸门还关着")
	_check(is_equal_approx((level.get_node("Lanterns/LanternOne/Art") as Node2D).position.x,
		director.LANTERN_SETTLED_SHIFT_X), "回忆之后灯笼挪开，给墙下箱子腾地方")
	_check(box_spot.monitorable, "回忆之后墙下箱子可以交互")
	_check(level.get_node("Props/WestWall/BoxSkeleton").visible
		and not level.get_node("Props/WestWall/BoxAssembled").visible, "拼之前墙下只有底座 + 后板")

	# --- 拼箱子 ---
	p.global_position = Vector2(6950.0, 559.0)
	await _wait_frames(2)
	box_spot.interact(p)
	_check(await _until(func() -> bool: return box_ui.is_open(), 300, dialogue), "先一句念头，再翻出拼箱界面")
	await _wait_frames(40)
	_check(box_ui.get_puzzle().get_post_material() != null, "拼箱界面用暗夜风格")
	box_ui.get_puzzle().auto_solve()
	_check(await _until(func() -> bool: return not box_ui.is_open(), 900), "拼完界面收起")
	_check(StoryFlagManager.has_flag(director.FLAG_BOX_ASSEMBLED), "拼好记 Flag")
	_check(level.get_node("Props/WestWall/BoxAssembled").visible
		and not level.get_node("Props/WestWall/BoxSkeleton").visible, "墙下底座 + 后板换成拼好的箱子")

	# --- 站上去 → 记忆 → 撑不上去 → 被家丁发现（闪烁 + 花窗挤满家丁 → 摔下箱子 → 黑幕）→ 游廊 ---
	memory.playback_speed = 20.0
	memory.fade_in_seconds = 0.05
	memory.cut_black_seconds = 0.05
	var crowd = level.get_node("Cutscenes/ServantCrowd")
	crowd.first_head_delay = 0.15
	crowd.first_interval = 0.3  # 比一次闪（黑 0.1 + 亮 0.08）长，才看得出批与批之间不闪
	crowd.last_interval = 0.25
	crowd.crowd_hold_seconds = 0.3
	crowd.pre_fall_seconds = 0.05
	crowd.after_fall_seconds = 0.1
	crowd.black_hold_seconds = 0.1
	var fade: ScreenFade = level.get_node("ScreenFade")
	var visual: Node2D = p.get_node("PlayerVisual")
	var filled: Array[bool] = [false]
	var fell: Array[bool] = [false]
	var fell_rotation: Array[float] = [0.0]
	var back_at_fall: Array[bool] = [false]
	var back_during_climb: Array[bool] = [true]
	var completed: Array[bool] = [false]
	var left_to: Array[String] = [""]
	director.servant_crowd_filled.connect(func() -> void: filled[0] = true)
	var on_fell := func() -> void:
		fell[0] = true
		fell_rotation[0] = visual.rotation
		back_at_fall[0] = director.is_back_pose_shown() and not visual.get_node("Sprite").visible
	crowd.fell.connect(on_fell)
	director.wall_attempt_completed.connect(func() -> void: completed[0] = true)
	level.level_left.connect(func(target: String) -> void: left_to[0] = target)
	box_spot.interact(p)
	await _wait_frames(4)
	_check(dialogue.get_current_text() == director.BOX_READY_THOUGHT and not memory.is_playing(), "站上去之前先说一句")
	await _pump_dialogue(dialogue)
	await _wait_frames(4)
	_check(memory.is_playing(), "站上箱子进入母亲坐墙头的记忆")
	_check(absf(p.global_position.y - director.BOX_TOP_Y) < 4.0, "人站在箱顶上")
	var back_pose: Sprite2D = visual.get_node_or_null("BackPose")
	_check(director.back_pose_texture != null
		and director.back_pose_texture.resource_path.ends_with("liniang_back.png"),
		"关卡挂上了丽娘背影 liniang_back.png")
	_check(back_pose != null and back_pose.visible and back_pose.texture == director.back_pose_texture
		and not visual.get_node("Sprite").visible, "一站上箱子就换成背影（挂在 PlayerVisual 下、原 Sprite 藏起）")
	var sprite: AnimatedSprite2D = visual.get_node("Sprite")
	_check(back_pose != null and back_pose.offset == sprite.offset and back_pose.scale == sprite.scale.abs()
		and back_pose.centered == sprite.centered, "背影照抄玩家 Sprite 的缩放偏移（脚底对齐）")
	var watch_climb := func() -> bool:
		back_during_climb[0] = back_during_climb[0] and director.is_back_pose_shown()
		return crowd.is_playing()
	_check(await _until(watch_climb, 900, dialogue), "撑不上去之后，进入被家丁发现的过场")
	_check(back_during_climb[0], "记忆、扒墙、心声一路都是背影")
	_check(level.get_node_or_null("Props/WestWall/GuardFace") == null, "原来的占位家丁脸不再出现")
	var flicker: CanvasLayer = crowd.get_node_or_null("ServantCrowdFlicker")
	_check(flicker != null and flicker.layer < 50, "全场闪烁层盖在世界上、压在黑边和对白框下面")
	_check(crowd.get_light_state().is_zero_approx(), "开头还没冒脑袋时画面不闪")
	var max_heads: Array[int] = [0]
	var batches: Array[int] = []  # 每批多冒出来几个
	var dark_onsets: Array[int] = [0]  # 变黑了几次
	var was_dark: Array[bool] = [false]
	var heads_in_dark: Array[bool] = [true]  # 每批脑袋都是趁黑放上去的
	var lights: Array[Vector2] = []  # 每一帧的明暗（看批与批之间是不是静着）
	var watch_crowd := func() -> bool:
		var light: Vector2 = crowd.get_light_state()
		lights.append(light)
		var dark := light.x > 0.5
		if dark and not was_dark[0]:
			dark_onsets[0] += 1
		was_dark[0] = dark
		var n: int = crowd.get_head_count()
		if n > max_heads[0]:
			batches.append(n - max_heads[0])
			max_heads[0] = n
			heads_in_dark[0] = heads_in_dark[0] and dark
		return filled[0]
	_check(await _until(watch_crowd, 900), "花窗里的家丁脑袋挤满了")
	_check(dark_onsets[0] == crowd.wave_count and heads_in_dark[0],
		"只在冒脑袋时闪：闪 %d 次、每次趁黑多一批" % dark_onsets[0])
	var steady_frames := 0
	for i in range(1, lights.size()):
		if lights[i].is_equal_approx(lights[i - 1]):
			steady_frames += 1
	_check(steady_frames > lights.size() / 2, "批与批之间画面静着不闪（%d / %d 帧不变）" % [steady_frames, lights.size()])
	var growing := true
	for i in range(1, batches.size()):
		growing = growing and batches[i] >= batches[i - 1]
	_check(max_heads[0] == crowd.head_count and batches.size() == crowd.wave_count
		and batches[0] > 1 and growing,
		"家丁几个几个一起冒，分 %d 批、越往后越多（%s，共 %d 个）" % [batches.size(), str(batches), max_heads[0]])
	var crowd_root: Node2D = level.get_node_or_null("Background/BehindMiddle/ServantCrowd")
	_check(crowd_root != null and crowd_root.get_child_count() == crowd.window_polygons.size(),
		"脑袋挂在中景后面，每扇花窗一个裁切区")
	_check(dialogue.is_showing() and dialogue.get_current_text() == director.GUARD_FACE_LINE,
		"挤满后家丁开口")
	_check(director.GUARD_FACE_LINE == "小姐，找到您了……", "台词是「小姐，找到您了……」")
	_check(dialogue.is_boss_style() and dialogue.is_line_trembling(), "诡异版对话框：Boss 黑团样式、字一个个打颤")
	var laugh: AudioStreamPlayer = director.get_node_or_null("GuardLaugh")
	_check(director.guard_laugh_sound != null and laugh != null and laugh.stream == director.guard_laugh_sound
		and laugh.playing, "同时放家丁冷笑")
	var boss_material: ShaderMaterial = dialogue.get("_boss_material")
	var agitation: Array[float] = []
	for i in 24:
		agitation.append(float(boss_material.get_shader_parameter(&"agitation")))
		await _wait_frames(1)
	_check(agitation.min() > 1.1 and agitation.max() - agitation.min() > 0.01,
		"黑团比平时躁、跟着心跳起伏（%.2f–%.2f）" % [agitation.min(), agitation.max()])
	_check(not fell[0], "台词放完之前还没摔")
	_check(p.is_input_locked(), "整段演出锁着输入")
	_check(not WorldTimeManager.is_slow_time_active(), "不再自动觉醒神之力")
	_check(not lantern.visible and not tint.visible, "旧版的巡夜灯笼和慢时间颜色都不出现")
	var filled_light: Vector2 = crowd.get_light_state()
	var still: Array[bool] = [filled_light.y == 0.0]
	var watch_fall := func() -> bool:
		still[0] = still[0] and crowd.get_light_state().is_equal_approx(filled_light)
		return fell[0]
	_check(await _until(watch_fall, 900, dialogue), "台词之后丽娘从箱子上摔下来")
	await _wait_frames(4)
	still[0] = still[0] and crowd.get_light_state().is_equal_approx(filled_light)
	_check(still[0], "挤满之后到摔下落地都不再闪")
	_check(absf(rad_to_deg(fell_rotation[0])) > 45.0, "摔到地上时身子倒下了")
	_check(back_at_fall[0], "倒下去的也是背影")
	_check(not dialogue.is_boss_style()
		and is_equal_approx(float(boss_material.get_shader_parameter(&"agitation")), 1.0),
		"台词翻掉后黑团收起、强度复原")
	_check(await _until(func() -> bool: return completed[0], 900, dialogue), "摔下之后黑幕、整段收尾")
	_check(fade.is_opaque(), "最后停在全黑")
	_check(level.get_node_or_null("Background/BehindMiddle/ServantCrowd") == null
		or level.get_node("Background/BehindMiddle/ServantCrowd").is_queued_for_deletion(), "黑下来后家丁脑袋收掉")
	_check(is_zero_approx(visual.rotation) and visual.position.is_zero_approx(), "黑下来后丽娘的画面复原")
	_check(not director.is_back_pose_shown() and visual.get_node("Sprite").visible, "黑下来后背影收掉、换回原来的 Sprite")
	_check(StoryFlagManager.has_flag(director.FLAG_WALL_ATTEMPT_FINISHED), "写下回程墙下完成 Flag")
	_check(StoryFlagManager.has_flag(&"hallway_chase.enter_fade_pending"), "写下交接 Flag：游廊进关接着黑、再慢慢亮起")
	_check(level.get_node("Props/WestWall/BoxAssembled").visible
		and not level.get_node("Props/WestWall/BoxCollapsed").visible, "箱子完好，没有塌")
	await _wait_frames(2)
	_check(left_to[0] == "res://scenes/levels/hallway_chase.tscn", "昏倒后直接去游廊")
	level.queue_free()
	await _wait_frames(3)


func _test_c03_reload_after_wall() -> void:
	# 演完之后（例如读到 c03 的旧档）：箱子还在墙下、拼好的，不能再交互，暗处遮罩不显示。
	var level = (load(C03) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(4)
	_check(level.get_node("Props/WestWall/BoxAssembled").visible
		and not level.get_node("Props/WestWall/BoxSkeleton").visible, "读档：墙下箱子保持拼好")
	_check(not level.get_node("Props/WestWall/BoxSpot").monitorable, "读档：演完后箱子不能再交互")
	_check(not level.get_node("Props/WestWall/HideSpot").visible, "旧版躲藏暗处不显示")
	level.queue_free()
	await _wait_frames(2)


# --- 工具 ----------------------------------------------------------------------

func _pump_dialogue(dialogue: Node, max_frames: int = 300) -> void:
	for i in max_frames:
		if not dialogue.is_showing():
			return
		if not dialogue.is_choosing() and i % 3 == 0:
			dialogue.advance()
		await get_tree().physics_frame


func _until(cond: Callable, max_frames: int = 600, dialogue: Node = null) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		if dialogue != null and dialogue.is_showing() and not dialogue.is_choosing() and i % 3 == 0:
			dialogue.advance()
		await get_tree().physics_frame
	return bool(cond.call())


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:c03_wall] %s  %s" % ["PASS" if condition else "FAIL", label])


func _wait_frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
