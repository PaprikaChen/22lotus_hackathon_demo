extends Node
## 截图工具：地上的箱子碎片 + 画中画。必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/shot_box_fragment.tscn -- --out=C:/some/dir [--level=c02]
##
## --level：c02（默认，路上第二块）/ c01（家丁走远后墙下那块）/ memory（香炉记忆
## 三段看完后的第三块）。
## c01 / c02 两张：站在碎片旁 / 按 E 弹出画中画之后。
## memory 两张：前一句对白 / 对白翻过去后弹出的盖子画中画。

const LEVELS := {
	"c01": {
		"scene": "res://scenes/levels/courtyard_01.tscn",
		"pickup": ^"Props/WestWall/FragmentPickup",
		"player_x": 6860.0,
		"player_y": 559.0,
	},
	"c02": {
		"scene": "res://scenes/levels/courtyard_02.tscn",
		"pickup": ^"Props/BoxFragment",
		"player_x": 2500.0,
		"player_y": 586.0,
	},
}


func _ready() -> void:
	var out := "user://box_fragment"
	var which := "c02"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg.begins_with("--level="):
			which = arg.substr(8)
	DirAccess.make_dir_recursive_absolute(out)
	if which == "memory":
		await _shoot_memory(out)
		return
	var cfg: Dictionary = LEVELS[which]
	MemoryManager.reset()
	StoryFlagManager.clear_flag(&"courtyard_02.box_fragment_taken")
	if which == "c01":
		StoryFlagManager.set_flag(&"courtyard_01.cat_encountered")
		StoryFlagManager.set_flag(&"courtyard_01.wall_examined")
		StoryFlagManager.set_flag(&"courtyard_01.wall_attempt_finished")
		StoryFlagManager.set_flag(&"courtyard_01.scare.statue_willow")
	else:
		MemoryManager.unlock_memory(&"travel_trunk_fragment")
	var level: Node = (load(cfg.scene) as PackedScene).instantiate()
	add_child(level)
	await _settle(5)
	var p := level.get_node(^"Player") as CharacterBody2D
	p.global_position = Vector2(cfg.player_x, cfg.player_y)
	await _settle(40)
	_save(out, "%s_1_ground" % which)
	var pickup := level.get_node(cfg.pickup)
	pickup.call("interact", p)
	await _settle(30)
	_save(out, "%s_2_inset" % which)
	get_tree().quit(0)


func _shoot_memory(out: String) -> void:
	MemoryManager.reset()
	MemoryManager.unlock_memory(&"travel_trunk_fragment")
	MemoryManager.advance_memory(&"travel_trunk_fragment")
	StoryFlagManager.clear_flag(&"courtyard_03.box_fragment_taken")
	var level: Node = (load("res://scenes/levels/courtyard_03_incense_memory.tscn") as PackedScene).instantiate()
	add_child(level)
	await _settle(40)
	var dialogue := level.get_node(^"DialogueBox")
	var view := level.get_node(^"FragmentInsetView")
	level.get_node(^"StoryDirector").call("_grant_box_fragment")
	await _settle(90)
	_save(out, "memory_1_line")
	for i in 300:
		if bool(view.call("is_open")):
			break
		if bool(dialogue.call("is_showing")) and i % 3 == 0:
			dialogue.call("advance")
		await get_tree().process_frame
	await _settle(30)
	_save(out, "memory_2_inset")
	get_tree().quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _save(out: String, tag: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(out.path_join("%s.png" % tag))
