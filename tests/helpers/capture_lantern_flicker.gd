extends Node
## 调试工具：录游廊灯笼的闪烁（hallway_lantern_flicker.gd）。无头不渲染，必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/helpers/capture_lantern_flicker.tscn -- --out=C:/tmp/lantern
##
## 把丽娘放到灯笼下（--x，默认 1900），直接打开闪烁，按真实时间每 --interval 秒存一张，
## 共 --seconds 秒；同时打印每盏灯笼的亮度，方便看各盏是不是各闪各的。

const LEVEL := "res://scenes/levels/hallway_chase.tscn"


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
	var x := float(args.get("x", "1900"))
	body.global_position = Vector2(x, level.get_floor_y_at(x) - 2.0)
	for i in 30:
		await get_tree().process_frame
	var flicker: Node = level.get_node("LanternFlicker")
	flicker.set_active(true)
	var lanterns := level.get_node("Background/Art/Lanterns").get_children()
	var interval := float(args.get("interval", "0.05"))
	var seconds := float(args.get("seconds", "4.0"))
	var shots: Array[Image] = []
	var start := Time.get_ticks_msec()
	var next := 0.0
	while (Time.get_ticks_msec() - start) / 1000.0 < seconds:
		await RenderingServer.frame_post_draw
		var now := (Time.get_ticks_msec() - start) / 1000.0
		if now >= next:
			shots.append(get_viewport().get_texture().get_image())
			var row := PackedStringArray()
			for lantern: Sprite2D in lanterns:
				row.append("%.2f" % lantern.modulate.v)
			print("[LANTERN] %.2f  %s" % [now, " ".join(row)])
			next += interval
	var out: String = args.get("out", "user://lantern_flicker")
	DirAccess.make_dir_recursive_absolute(out)
	for i in shots.size():
		shots[i].save_png("%s/lantern_%03d.png" % [out, i])
	print("[CAPTURE] %d frames -> %s" % [shots.size(), out])
	get_tree().quit(0)
