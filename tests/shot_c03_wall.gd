extends Node
## 截图工具：c03 回程墙下（香炉回忆之后、箱子已拼好），站在地上 / 站上箱子各一张。必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/shot_c03_wall.tscn -- --out=C:/some/dir [--lantern_dx=0]
##
## --lantern_dx：在关卡已有位置上，再临时把灯笼横向挪多少像素看效果（不改场景）。

const C03 := "res://scenes/levels/courtyard_03.tscn"


func _ready() -> void:
	var out := "user://c03_wall"
	var dx := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg.begins_with("--lantern_dx="):
			dx = float(arg.substr(13))
	DirAccess.make_dir_recursive_absolute(out)
	StoryFlagManager.set_flag(&"courtyard_03.lanterns_changed")
	StoryFlagManager.set_flag(&"courtyard_03.incense_memory_finished")
	StoryFlagManager.set_flag(&"courtyard_03.box_assembled")
	StoryFlagManager.clear_flag(&"courtyard_03.wall_attempt_finished")
	var level: Node = (load(C03) as PackedScene).instantiate()
	add_child(level)
	await _settle(5)
	if dx != 0.0:
		for path: NodePath in [^"Lanterns/LanternOne/Art", ^"Lanterns/LanternTwo/Art"]:
			(level.get_node(path) as Node2D).position.x += dx
	var p := level.get_node(^"Player") as CharacterBody2D
	p.global_position = Vector2(6800.0, 559.0)
	await _settle(40)
	_save(out, "1_ground_dx%d" % dx)
	var director := level.get_node(^"StoryDirector")
	director.call("_stand_on_box")
	await _settle(30)
	_save(out, "2_on_box_dx%d" % dx)
	get_tree().quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _save(out: String, tag: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(out.path_join("c03_%s.png" % tag))
