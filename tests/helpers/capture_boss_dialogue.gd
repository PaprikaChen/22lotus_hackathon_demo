extends Node
## 调试工具：录花窗家丁那段对白，用来肉眼看 Boss 对话框的黑团动态。无头不渲染，必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/helpers/capture_boss_dialogue.tscn -- --out=C:/tmp/boss
##
## 从对白框出现起按真实时间每 --interval 秒存一张（共 --seconds 秒），再翻到末句录同样长。
## 帧先存在内存里，录完统一写盘。

const LEVEL := "res://scenes/levels/hallway_chase.tscn"

var _args: Dictionary


func _ready() -> void:
	_args = _parse_args()
	StoryFlagManager.clear_flag(&"hallway_chase.ghost_defeated")
	StoryFlagManager.clear_flag(&"hallway_chase.window_encounter_seen")
	var level := (load(LEVEL) as PackedScene).instantiate()
	level.set(&"jump_tutorial_enabled", false)
	level.set(&"dream_gap_tutorial_enabled", false)
	add_child(level)
	for i in 6:
		await get_tree().process_frame
	var dialogue: CanvasLayer = level.get_node("DialogueBox")
	dialogue.hide_box()
	dialogue.clear_subtitle()
	level.get_node("WindowEncounter").play()
	while not dialogue.is_showing():
		await get_tree().process_frame
	var interval := float(_args.get("interval", "0.08"))
	var seconds := float(_args.get("seconds", "2.4"))
	var shots: Array[Image] = []
	shots.append_array(await _record(interval, seconds))
	dialogue.advance()
	dialogue.advance()
	shots.append_array(await _record(interval, seconds * 0.5))
	var out: String = _args.get("out", "user://boss_dialogue")
	DirAccess.make_dir_recursive_absolute(out)
	for i in shots.size():
		shots[i].save_png("%s/boss_%03d.png" % [out, i])
	print("[CAPTURE] boss style=%s, %d frames -> %s" % [dialogue.is_boss_style(), shots.size(), out])
	get_tree().quit(0)


func _record(interval: float, seconds: float) -> Array[Image]:
	var shots: Array[Image] = []
	var start := Time.get_ticks_msec()
	var next := 0.0
	while (Time.get_ticks_msec() - start) / 1000.0 < seconds:
		await RenderingServer.frame_post_draw
		var now := (Time.get_ticks_msec() - start) / 1000.0
		if now >= next:
			shots.append(get_viewport().get_texture().get_image())
			next += interval
	return shots


func _parse_args() -> Dictionary:
	var result := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			result[arg.substr(2, arg.find("=") - 2)] = arg.substr(arg.find("=") + 1)
	return result
