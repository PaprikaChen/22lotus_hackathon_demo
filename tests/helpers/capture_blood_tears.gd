extends Node
## 调试工具：截线稿世界里佛泪和河水的血泪候选色（dream_paint 的 ink_blood_tear；泪和水同色）。无头不渲染，必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/helpers/capture_blood_tears.tscn -- --out=C:/tmp/tears
##
## 把丽娘放到 --xs（逗号分隔，默认 3400：三道泪和河水都在画面里）处，打开 DreamGap 进线稿世界，
## 分别在胭脂雾（家丁出现前）和青绿梦境（家丁出现后）两种天色下，逐个候选色各存一张。
## 第一张 "old_pink" 是关掉血泪时线稿原来的粉色；定稿色是 B（Sky.INK_BLOOD_COLOR）。

const LEVEL := "res://scenes/levels/hallway_chase.tscn"
## 名字 → 颜色；null 表示保持现状。
const CANDIDATES := {
	"old_pink": null,
	"a_dried": Color("6e1a1c"),
	"b_lacquer": Color("8e2420"),
	"c_crimson": Color("86203a"),
	"d_rouge": Color("9a4048"),
	"e_fresh": Color("a8121e"),
}


func _ready() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			args[arg.substr(2, arg.find("=") - 2)] = arg.substr(arg.find("=") + 1)
	StoryFlagManager.clear_flag(&"hallway_chase.ghost_defeated")
	var level := (load(LEVEL) as PackedScene).instantiate()
	level.set(&"jump_tutorial_enabled", false)
	level.set(&"dream_gap_tutorial_enabled", false)
	add_child(level)
	for i in 6:
		await get_tree().process_frame
	level.get_node("DialogueBox").hide_box()
	var body: Node2D = level.get_node("Player")
	var sky: Node = level.get_node("Background/Art/Far/Sky")
	var mats: Array[ShaderMaterial] = []
	for path: NodePath in sky.ink_water_paths:
		mats.append((sky.get_node(path) as CanvasItem).material as ShaderMaterial)
	var out: String = args.get("out", "user://blood_tears")
	DirAccess.make_dir_recursive_absolute(out)
	WorldTimeManager.max_slow_duration = 9999.0
	for x_text in String(args.get("xs", "3400")).split(","):
		var x := float(x_text)
		body.global_position = Vector2(x, level.get_floor_y_at(x) - 2.0)
		body.set_physics_process(false) # 站在河边石头上容易滑进河里被复位，截图时钉住
		for i in 40:
			await get_tree().process_frame
		if not WorldTimeManager.is_slow_time_active():
			WorldTimeManager.request_slow_time()
		await get_tree().create_timer(1.2, true, false, true).timeout
		print("[POS] want %d got %s cam %s" % [int(x), body.global_position, get_viewport().get_camera_2d().get_screen_center_position()])
		for mood in [0, 1]:
			sky.set_mood(mood, 0.0)
			for key: String in (CANDIDATES.keys() if not args.has("only") else [args["only"]]):
				var color: Variant = CANDIDATES[key]
				for mat in ([] if args.has("plain") else mats): # --plain=1：不改材质，看游戏里实际的颜色
					mat.set_shader_parameter(&"ink_blood_tear", color != null)
					if color != null:
						mat.set_shader_parameter(&"ink_blood_color", color)
				for i in 3:
					await RenderingServer.frame_post_draw
				var file := "%s/x%d_%s_%s.png" % [out, int(x), ["calm", "dread"][mood], key]
				get_viewport().get_texture().get_image().save_png(file)
				print("[CAPTURE] ", file)
	get_tree().quit(0)
