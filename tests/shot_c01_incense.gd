extends Node
## 截图工具：courtyard_01 香炉。必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/shot_c01_incense.tscn -- --out=C:/some/dir
##
## 三张：第一句 / 香灰里有东西 + 选项 / 拿出来之后的纸条。

const FLAGS: Array[StringName] = [
	&"courtyard_01.incense_note_read", &"courtyard_01.inspected.incense_burner",
]


func _ready() -> void:
	var out := "user://c01_incense"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	for flag in FLAGS:
		StoryFlagManager.clear_flag(flag)
	for flag: StringName in [&"courtyard_01.cat_encountered", &"courtyard_01.wall_attempt_finished",
			&"courtyard_01.window_encountered", &"courtyard_01.scare.statue_willow"]:
		StoryFlagManager.set_flag(flag)
	var level: Node = (load("res://scenes/levels/courtyard_01.tscn") as PackedScene).instantiate()
	add_child(level)
	await _settle(5)
	var p := level.get_node(^"Player") as CharacterBody2D
	var burner := level.get_node(^"Props/IncenseBurner") as Node2D
	var dialogue := level.get_node(^"DialogueBox")
	p.global_position.x = burner.global_position.x - 60.0
	await _settle(40)
	burner.call("interact", p)
	await _settle(10)
	await _save(out, "1_burner")
	dialogue.call("advance")
	await _settle(10)
	await _save(out, "2_choice")
	dialogue.call("select_choice", 0)
	await _settle(10)
	await _save(out, "3_note")
	get_tree().quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _save(out: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("[shot] ", name)
