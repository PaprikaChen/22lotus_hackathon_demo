extends Node
## 调试工具：截香炉回忆 v2 试验关的画面，用来肉眼看地图、窗下提示和三段窥视回忆。
## 无头不渲染，必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/helpers/capture_incense_memory_v2.tscn -- --out=C:/tmp/incense_v2
##
## 先截地图（丽娘站在香炉花窗下，带交互提示）；隔 --drift 秒再截一张（对比看云的
## 漂移）；再让丽娘从左边走过鱼群截一张（看倒影和受惊的鱼）。然后依次打开三段
## 回忆：每段先截点窗瞬间（背影）/ 拉近 / 泛白三张，再隔 --gap 秒截两张（对比能看出晃动和
## 骨骼摆动），最后统一写盘。
## --peeps=0 跳过三段回忆，只截地图；--only=ripples 只截水纹调试图；
## --only=steps 只截丽娘走路时的脚下水纹（概率临时调成 1，看样子用）；
## --only=reflection 只截丽娘站着 / 走路时的倒影（水纹全关，调倒影用）；
## --only=clouds 只截云：原位一张、隔 --drift 秒两张看平移和翻涌，再把中景云挪到刚从
## 右边进画的位置截两张（看补全的云头）。
## --only=grade 只截丽娘调色：原画（不套材质）一张、关卡里的调色一张；
## 加 --variants=<json> 可以一次截多组参数（[{"name":…, "params":{uniform: 值或 [r,g,b]}}]，
## params 为 null 表示原画），调色用。
## --only=fragment 只截箱子碎片那段（跳过三扇窗，直接开始聚鱼）：鱼聚着绕圈 / 走近惊散 /
## 木板浮到一半 / 浮稳带提示 / 画中画 / 下黑边那句 / 淡出纯白。

const LEVEL := "res://scenes/levels/courtyard_03_incense_memory_v2.tscn"
const WINDOWS: Array[StringName] = [&"IncenseBurnerWindow", &"WoodenHorseWindow", &"PrayerClothWindow"]


func _ready() -> void:
	var args := _parse_args()
	var out: String = args.get("out", "user://incense_v2")
	var gap := float(args.get("gap", "1.6"))
	var drift := float(args.get("drift", "4.0"))
	var peeps: bool = args.get("peeps", "1") != "0"
	var level := (load(LEVEL) as PackedScene).instantiate()
	add_child(level)
	var player := level.get_node("Player") as CharacterBody2D
	var director := level.get_node("StoryDirector")
	var peep := level.get_node("MemoryPeepView")
	while player.is_input_locked():
		await get_tree().process_frame

	var shots: Dictionary = {}
	if args.get("only", "") == "ripples":
		await _capture_ripples(level, player, shots)
		_save(shots, out)
		return
	if args.get("only", "") == "clouds":
		await _capture_clouds(level, player, shots, drift)
		_save(shots, out)
		return
	if args.get("only", "") == "reflection":
		await _capture_reflection(level, player, shots)
		_save(shots, out)
		return
	if args.get("only", "") == "grade":
		await _capture_grade(level, player, shots, args.get("variants", ""))
		_save(shots, out)
		return
	if args.get("only", "") == "steps":
		await _capture_steps(level, player, shots)
		_save(shots, out)
		return
	if args.get("only", "") == "fragment":
		await _capture_fragment(level, player, shots)
		_save(shots, out)
		return
	var burner := level.get_node("Props/IncenseBurnerWindow") as Node2D
	player.global_position = Vector2(burner.global_position.x - 40.0, 483.0)
	await _wait(0.4)
	shots["map"] = await _grab()
	await _wait(drift)
	shots["map_drift"] = await _grab()

	var fish: Array = level.get_node("MapBack/Fish").call(&"get_fish_nodes")
	if not fish.is_empty():
		player.global_position = Vector2((fish[0] as Node2D).global_position.x - 220.0, 483.0)
		await _wait(0.2)
		Input.action_press(&"move_right")
		await _wait(0.75)
		shots["walk_fish"] = await _grab()
		Input.action_release(&"move_right")
		await _wait(0.6)
		shots["walk_fish_after"] = await _grab()

	var lines := level.get_node("MemoryLines")
	var narration := level.get_node("NarrationOverlay")
	var dialogue := level.get_node("DialogueBox")
	for window_name: StringName in WINDOWS:
		if not peeps:
			break
		var window := level.get_node("Props/%s" % window_name) as Interactable
		player.global_position = Vector2(window.global_position.x, 483.0)
		await _wait(0.2)
		var key := String(window_name).to_snake_case()
		# 窗前一张：看哪扇亮着、哪扇还暗着。
		shots[key + "_0_order"] = await _grab()
		window.interact(player)
		# 转场：刚点下（换背影）一张、拉近中途一张、开始泛白后一张。
		shots[key + "_click"] = await _grab()
		await _wait(0.4)
		shots[key + "_zoom"] = await _grab()
		await _wait(0.55)
		shots[key + "_white"] = await _grab()
		while not peep.is_open():
			await get_tree().process_frame
		# 第一句字幕一张；跳到第二句（带动作提示）隔 gap 秒再一张。
		await _wait(float(lines.get(&"lead_in_seconds")) + 0.5)
		shots[key + "_a"] = await _grab()
		lines.call(&"advance")
		await _wait(gap)
		shots[key + "_b"] = await _grab()
		lines.call(&"skip_all")
		while not bool(peep.call(&"is_dismiss_enabled")) or peep.call(&"get_hint_alpha") < 0.9:
			await get_tree().process_frame
		shots[key + "_c_hint"] = await _grab()
		peep.request_dismiss()
		# 退出后白幕上的旁白：第一页一张，然后一页页翻完。
		while narration.call(&"get_current_text") == "":
			await get_tree().process_frame
		await _wait(0.6)
		shots[key + "_d_narration"] = await _grab()
		while narration.is_showing():
			narration.call(&"advance")
			await get_tree().process_frame
		# 第一扇窗后丽娘自己那句回声。
		var t := 0.0
		while not bool(dialogue.call(&"is_showing")) and director.is_playing() and t < 3.0:
			await get_tree().process_frame
			t += get_process_delta_time()
		if bool(dialogue.call(&"is_showing")):
			await _wait(0.8)
			shots[key + "_e_echo"] = await _grab()
			dialogue.call(&"advance")
		while director.is_playing():
			await get_tree().process_frame
		await _wait(float(director.get(&"window_state_fade_seconds")) + 0.2)
		shots[key + "_f_after"] = await _grab()

	_save(shots, out)


## 只看水纹（--only=ripples）：丽娘挪开，在水面上错开时间放几圈受惊 / 平时的水纹，
## 隔一会儿截一张，便于反复调笔触和浓淡。
func _capture_ripples(level: Node, player: CharacterBody2D, shots: Dictionary) -> void:
	player.global_position = Vector2(1300.0, 483.0)
	var ripples := level.get_node("MapBack/Ripples")
	ripples.set(&"ambient_interval", Vector2.ZERO)
	await _wait(0.3)
	ripples.call(&"spawn_ripple", Vector2(1150.0, 1080.0), true)
	await _wait(0.5)
	ripples.call(&"spawn_ripple", Vector2(1700.0, 1140.0), false)
	await _wait(0.4)
	ripples.call(&"spawn_ripple", Vector2(2150.0, 1060.0), true)
	for i in 4:
		await _wait(0.45)
		shots["ripples_%d" % i] = await _grab()


## 只看脚下水纹（--only=steps）：关掉鱼的水纹，丽娘站着时脚下点一圈截两张（看和脚、
## 倒影怎么叠），再让她往右走、每步必出（一次一圈）截几张。
func _capture_steps(level: Node, player: CharacterBody2D, shots: Dictionary) -> void:
	var ripples := level.get_node("MapBack/Ripples")
	ripples.set(&"ambient_interval", Vector2.ZERO)
	ripples.set(&"startle_chance", 0.0)
	ripples.set(&"step_chance", 0.0)
	player.global_position = Vector2(500.0, 483.0)
	await _wait(0.4)
	ripples.call(&"spawn_step_ripple", ripples.to_local(player.global_position))
	await _wait(0.5)
	shots["step_stand_a"] = await _grab()
	await _wait(0.8)
	shots["step_stand_b"] = await _grab()
	await _wait(1.2)
	ripples.set(&"step_chance", 1.0)
	player.global_position = Vector2(300.0, 483.0)
	await _wait(0.2)
	Input.action_press(&"move_right")
	for i in 4:
		await _wait(0.7)
		shots["step_walk_%d" % i] = await _grab()
	Input.action_release(&"move_right")
	await _wait(0.8)
	shots["step_walk_after"] = await _grab()


func _capture_clouds(level: Node, player: CharacterBody2D, shots: Dictionary, drift: float) -> void:
	# 截图窗口会抢键盘焦点，锁住输入免得别处打字把丽娘带着走。
	player.lock_input(&"capture")
	player.global_position = Vector2(1300.0, 483.0)
	await _wait(0.3)
	shots["clouds_0"] = await _grab()
	await _wait(drift)
	shots["clouds_1"] = await _grab()
	await _wait(drift)
	shots["clouds_2"] = await _grab()
	# 调试用：直接把中景云的平移位置挪到右边刚进画处。
	var mid := level.get_node("MapFront/MidCloud") as Node2D
	var base: Vector2 = mid.call(&"get_base_position")
	mid.call(&"set_base_position", Vector2(2944.0 - 1150.0, base.y))
	await _wait(0.2)
	shots["clouds_enter_0"] = await _grab()
	await _wait(drift)
	shots["clouds_enter_1"] = await _grab()


## 只看倒影（--only=reflection）：水纹全关，丽娘站着隔一会儿截三张（看晃动），
## 关掉前景雾再截一张（看裙边和倒影的接缝本身），再往右走截三张（看走路帧的接缝）。
func _capture_reflection(level: Node, player: CharacterBody2D, shots: Dictionary) -> void:
	var ripples := level.get_node("MapBack/Ripples")
	ripples.set(&"ambient_interval", Vector2.ZERO)
	ripples.set(&"startle_chance", 0.0)
	ripples.set(&"step_chance", 0.0)
	player.global_position = Vector2(620.0, 483.0)
	await _wait(0.6)
	for i in 3:
		shots["refl_stand_%d" % i] = await _grab()
		await _wait(0.45)
	# 前景雾挡着裙摆下沿，关掉前景再截一张看接缝本身。
	var front := level.get_node("MapFront") as CanvasItem
	front.visible = false
	shots["refl_stand_nofront"] = await _grab()
	front.visible = true
	player.global_position = Vector2(420.0, 483.0)
	await _wait(0.2)
	Input.action_press(&"move_right")
	await _wait(0.5)
	for i in 3:
		shots["refl_walk_%d" % i] = await _grab()
		await _wait(0.13)
	Input.action_release(&"move_right")


## 只看丽娘调色（--only=grade）：水纹全关，丽娘站在两扇窗之间，按每组参数各截一张。
func _capture_grade(level: Node, player: CharacterBody2D, shots: Dictionary, variants_path: String) -> void:
	player.lock_input(&"capture")
	var ripples := level.get_node("MapBack/Ripples")
	ripples.set(&"ambient_interval", Vector2.ZERO)
	ripples.set(&"startle_chance", 0.0)
	ripples.set(&"step_chance", 0.0)
	player.global_position = Vector2(620.0, 483.0)
	var sprite := player.get_node("PlayerVisual/Sprite") as CanvasItem
	var shipped := sprite.material as ShaderMaterial
	var variants: Array = [{"name": "off", "params": null}, {"name": "level", "params": {}}]
	if variants_path != "":
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(variants_path))
		if parsed is Array:
			variants = parsed
	await _wait(0.4)
	for v: Dictionary in variants:
		if v.get("params") == null:
			sprite.material = null
		else:
			var m := shipped.duplicate() as ShaderMaterial
			var params: Dictionary = v["params"]
			for k: String in params:
				var value: Variant = params[k]
				if value is Array:
					var a: Array = value
					value = Color(float(a[0]), float(a[1]), float(a[2]), 1.0)
				m.set_shader_parameter(k, value)
			sprite.material = m
		await _wait(0.15)
		shots["grade_" + String(v.get("name", "v"))] = await _grab()
	sprite.material = shipped


## 只看箱子碎片（--only=fragment）：清掉碎片 Flag，直接开始聚鱼，按流程各截一张。
func _capture_fragment(level: Node, player: CharacterBody2D, shots: Dictionary) -> void:
	StoryFlagManager.clear_flag(&"courtyard_03.box_fragment_taken")
	var reveal := level.get_node("Props/FishFragment") as Node2D
	var school := level.get_node("MapBack/Fish")
	var pickup := reveal.call(&"get_pickup") as Area2D
	var center := reveal.global_position
	# 照实际流程：鱼群正围在最后一扇（岁安绦）窗下，丽娘刚从那扇窗回来；再领去木马窗下。
	var cloth := level.get_node("Props/PrayerClothWindow") as Node2D
	school.call(&"gather_at", school.to_local(Vector2(cloth.global_position.x, center.y)))
	player.global_position = Vector2(cloth.global_position.x + 30.0, 483.0)
	player.lock_input(&"capture")
	var lt := 0.0
	while not bool(school.call(&"is_gathered")) and lt < 8.0:
		await get_tree().process_frame
		lt += get_process_delta_time()
	reveal.call(&"start")
	await _wait(float(reveal.get(&"lead_hold_seconds")) * 0.6)
	shots["frag_0_lead"] = await _grab()
	await _wait(float(reveal.get(&"lead_hold_seconds")) * 0.4 + 1.6)
	shots["frag_0_lead_glide"] = await _grab()
	player.unlock_input(&"capture")
	player.global_position = Vector2(center.x + 300.0, 483.0)
	var t := 0.0
	while not bool(school.call(&"is_gathered")) and t < 8.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	await _wait(1.0)
	shots["frag_1_gather"] = await _grab()
	var scattered := [false]
	reveal.connect(&"scattered", func() -> void: scattered[0] = true)
	Input.action_press(&"move_left")
	while not scattered[0]:
		await get_tree().process_frame
	Input.action_release(&"move_left")
	await _wait(0.35)
	shots["frag_2_scatter"] = await _grab()
	await _wait(float(reveal.get(&"emerge_delay")) + float(reveal.get(&"emerge_seconds")) * 0.4)
	shots["frag_3_emerge"] = await _grab()
	while not bool(reveal.call(&"is_ready_to_collect")):
		await get_tree().process_frame
	player.global_position = Vector2(center.x + 90.0, 483.0)
	await _wait(0.4)
	shots["frag_4_ready"] = await _grab()
	pickup.call(&"interact", player)
	await _wait(0.5)
	shots["frag_5_inset"] = await _grab()
	(pickup.call(&"get_inset_view") as CanvasLayer).call(&"request_collect")
	await _wait(0.6)
	shots["frag_6_taken"] = await _grab()
	var director := level.get_node("StoryDirector")
	await _wait(float(director.get(&"taken_text_seconds")) + float(director.get(&"leave_fade_seconds")) * 0.5)
	shots["frag_7_leaving"] = await _grab()


func _save(shots: Dictionary, out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	for key: String in shots:
		var path := "%s/%s.png" % [out, key]
		(shots[key] as Image).save_png(path)
		print("[CAPTURE] ", ProjectSettings.globalize_path(path))
	get_tree().quit(0)


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _parse_args() -> Dictionary:
	var result := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var parts := arg.substr(2).split("=", true, 1)
			result[parts[0]] = parts[1]
	return result
