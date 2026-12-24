extends Node2D
## 和离书下香炉的冒烟测试：看过坠墙真相之前没有香炉（光读完信也没有）；看完停一拍香炉闪现（调过色）；
## 站在香炉前按 E → 丽娘两句 →「是否点燃香炉」选否只收框；再调查直接问，选是 →
## 点着、烟起、香头火星跳动 →「是否进入浮烟回忆」选否收框、保持点着；再调查直接问
## 进不进，选是 → 白幕 → 沉成黑 → 去皮影戏关（不还输入）；屏风出口已经拿掉；
## 读档照 Flag 恢复。
##
## headless 自动跑并退出（退出码 = 失败数）。

const INTERIOR_01_SCENE := "res://scenes/levels/interior_01.tscn"
const FLAG_SHELF_SOLVED := &"interior_01.shelf_puzzle_solved"
const FLAG_MIRROR_SEEN := &"interior_01.mirror_memory_seen"
const FLAG_LETTER_READ := &"interior_01.letter_read"
const FLAG_WALL_TRUTH_SEEN := &"interior_01.wall_truth_seen"
const FLAG_INCENSE_LIT := &"interior_01.incense_lit"
const SHADOW_PLAY_SCENE := "res://scenes/levels/interior_02.tscn"

var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.reset()
	StoryFlagManager.set_flag(FLAG_MIRROR_SEEN)
	StoryFlagManager.set_flag(FLAG_SHELF_SOLVED)
	StoryFlagManager.set_flag(FLAG_LETTER_READ)

	# --- 1. 读完信、还没看过真相 ---
	var level := _spawn_level()
	await _wait_frames(3)
	var body: Node2D = level.get_node("Player")
	var director: Node = level.get_node("StoryDirector")
	var art: Node2D = level.get_node("Props/IncenseBurner")
	var point: Interactable = level.get_node("Props/IncenseBurnerPoint")
	var dialogue: Node = level.get_node("DialogueBox")
	var fade: ScreenFade = level.get_node("IncenseFade")
	var detector: InteractionDetector = body.get_node("InteractionDetector")
	director.set(&"incense_appear_delay", 0.3)
	director.set(&"incense_to_white_duration", 0.2)
	director.set(&"incense_to_black_duration", 0.2)
	art.set(&"rise_seconds", 0.3)
	_check(not art.call("is_shown") and not _area_on(point), "看过真相之前没有香炉")
	_check(_screen_censer_shown(level) == [true, true], "看过真相之前，屏风右边原来的香炉和烟在")
	_check(level.get_node_or_null("Props/ScreenPassage") == null, "屏风出口已经拿掉（香炉顶替它）")
	_check(art.unlit_texture.resource_path.ends_with("interior_01/room/censer.png") and not art.call("is_graded"),
		"用的是里屋自己的黑白香炉，不用调色")
	_check(director.get(&"shadow_play_scene") == SHADOW_PLAY_SCENE, "进入浮烟回忆去的是皮影戏关")

	# --- 2. 看完真相回到屋里：站在原地，香炉闪现 ---
	body.global_position.x = point.global_position.x
	await _wait_frames(3)
	StoryFlagManager.set_flag(FLAG_WALL_TRUTH_SEEN)
	director.call("_bring_incense")
	await _wait_frames(2)
	_check(not art.call("is_shown"), "刚回到屋里还没闪现（停一拍）")
	_check(_screen_censer_shown(level) == [true, true], "闪现之前，屏风右边那只还在")
	_check(await _until(func() -> bool: return art.call("is_shown"), 300)
		and _screen_censer_shown(level) == [false, false], "闪现的同一刻，屏风右边那只和它的烟消失")
	_check(await _until(func() -> bool: return art.call("is_shown") and _area_on(point), 300), "香炉在和离书下闪现")
	_check(_screen_censer_shown(level) == [false, false], "闪现完，屋里只剩和离书下这一只")
	_check(await _until(func() -> bool: return detector.get_current_target() == point, 30),
		"站在原地就能调查香炉")

	# --- 3. 第一次调查：两句 → 不点 ---
	_press_interact()
	await _wait_frames(3)
	_check(body.get_input_lock_sources().has(director.INCENSE_LOCK), "调查香炉时锁输入")
	_check(dialogue.is_showing() and dialogue.get_current_text() == "“这香炉，何时出现在这里的？”",
		"丽娘第一句")
	dialogue.advance()
	await _wait_frames(2)
	_check(dialogue.get_current_text() == "“这一次……又是与娘有关的回忆吗？”", "丽娘第二句")
	dialogue.advance()
	_check(await _until(func() -> bool: return dialogue.is_choosing(), 60)
		and dialogue.get_current_text() == director.INCENSE_LIGHT_QUESTION, "问是否点燃香炉")
	dialogue.select_choice(1)
	_check(await _until(func() -> bool: return body.get_input_lock_sources().is_empty(), 120),
		"选否：收框、还输入")
	_check(not art.call("is_lit") and not StoryFlagManager.has_flag(FLAG_INCENSE_LIT), "选否：香炉没点")

	# --- 4. 再调查：直接问点不点 → 点 → 烟起 → 不进 ---
	_press_interact()
	_check(await _until(func() -> bool: return dialogue.is_choosing(), 60)
		and dialogue.get_current_text() == director.INCENSE_LIGHT_QUESTION, "再调查直接问是否点燃")
	dialogue.select_choice(0)
	await _wait_frames(3)
	_check(art.call("is_lit") and art.call("is_smoking"), "选是：香炉点着、烟升起")
	_check(not dialogue.is_choosing(), "烟升起来之前先不问")
	var tip: PointLight2D = art.get_node("EmberTip")
	var energies: Array[float] = []
	for i in 20:
		await _wait_frames(1)
		energies.append(tip.energy)
	_check((art.get_node("TipDot") as CanvasItem).modulate.a > 0.3 and (art.get_node("Unlit") as CanvasItem).modulate.a == 1.0,
		"香头有红火星、炉身没有跟着淡掉")
	_check(tip.enabled and energies.max() > 0.5 and energies.max() - energies.min() > 0.05,
		"香头火星亮着、在跳")
	_check(await _until(func() -> bool: return dialogue.is_choosing(), 120)
		and dialogue.get_current_text() == director.INCENSE_ENTER_QUESTION, "烟起后问是否进入浮烟回忆")
	dialogue.select_choice(1)
	_check(await _until(func() -> bool: return body.get_input_lock_sources().is_empty(), 120),
		"不进：收框、还输入")
	_check(art.call("is_smoking") and StoryFlagManager.has_flag(FLAG_INCENSE_LIT)
		and _area_on(point), "不进：香炉继续烧着、还能调查")

	# --- 5. 再调查：直接问进不进 → 进 ---
	_press_interact()
	_check(await _until(func() -> bool: return dialogue.is_choosing(), 60)
		and dialogue.get_current_text() == director.INCENSE_ENTER_QUESTION, "点着之后再调查直接问进不进")
	var left: Array[bool] = [false]
	level.level_completed.connect(func() -> void: left[0] = true)
	dialogue.select_choice(0)
	_check(await _until(func() -> bool: return fade.is_opaque(), 120)
		and fade.color.r > 0.5, "烟漫成白幕")
	_check(not left[0], "白幕时还没走")
	_check(await _until(func() -> bool: return left[0], 120), "白幕沉黑之后去皮影戏关")
	_check(fade.is_opaque() and fade.color.r < 0.05, "走的时候画面是黑的（接皮影戏关的黑幕）")
	_check(body.get_input_lock_sources().has(director.INCENSE_LOCK), "离关时不还输入")
	level.queue_free()
	await _wait_frames(2)

	# --- 6. 读档：看过真相 → 未点燃的香炉在 ---
	StoryFlagManager.reset()
	for flag: StringName in [FLAG_MIRROR_SEEN, FLAG_SHELF_SOLVED, FLAG_LETTER_READ, FLAG_WALL_TRUTH_SEEN]:
		StoryFlagManager.set_flag(flag)
	level = _spawn_level()
	await _wait_frames(3)
	art = level.get_node("Props/IncenseBurner")
	_check(art.call("is_shown") and not art.call("is_lit"), "读档：看过真相，香炉在、没点")
	_check(_area_on(level.get_node("Props/IncenseBurnerPoint")), "读档：香炉可以调查")
	_check(_screen_censer_shown(level) == [false, false], "读档：屏风右边那只不在了")
	level.queue_free()
	await _wait_frames(2)

	# --- 7. 读档：点过 → 烟在循环 ---
	StoryFlagManager.set_flag(FLAG_INCENSE_LIT)
	level = _spawn_level()
	await _wait_frames(3)
	art = level.get_node("Props/IncenseBurner")
	_check(art.call("is_lit") and art.call("is_smoking"), "读档：点过的香炉还烧着")
	_check(_area_on(level.get_node("Props/IncenseBurnerPoint")), "读档：点过的香炉还能调查（进皮影戏）")
	level.queue_free()
	await _wait_frames(2)

	print("[TEST:interior_01_incense] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _press_interact() -> void:
	Input.action_press(&"interact")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(&"interact")


func _spawn_level() -> Node:
	var level := (load(INTERIOR_01_SCENE) as PackedScene).instantiate()
	add_child(level)
	return level


## 屏风右边原来那只香炉、它的烟：各自看不看得见。
func _screen_censer_shown(level: Node) -> Array[bool]:
	var shown: Array[bool] = []
	for item_name: String in ["Censer", "CenserSmoke"]:
		shown.append((level.get_node("Background/Room/PortraitScreen/" + item_name) as CanvasItem).is_visible_in_tree())
	return shown


func _area_on(area: Area2D) -> bool:
	return area.monitorable and area.collision_layer != 0


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:interior_01_incense] %s  %s" % ["PASS" if condition else "FAIL", label])


func _until(cond: Callable, max_frames: int = 600) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return bool(cond.call())


func _wait_frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
