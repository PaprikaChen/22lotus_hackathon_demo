extends Node
## 截图工具：courtyard_02 石像暗格 → 药圃笔记。必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/shot_c02_statue.tscn -- --out=C:/some/dir
##
## 七张：站在石像前 / 按 E 弹出画中画 / 点眉心后下巴滑到一半 / 暗格露出 /
## 点纸卷后的笔记第一页 / 翻到第三句时的第二页 / 笔记读完回到场景（石像睁眼）。
## 加 `--glow`：画中画弹出后隔 0.3 秒连拍 12 张（glow_00..11），看眉心光圈一整个呼吸周期的明暗。

const FLAG_NOTE := &"courtyard_02.herb_note_found"


func _ready() -> void:
	var out := "user://c02_statue"
	var glow_burst := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg == "--glow":
			glow_burst = true
	DirAccess.make_dir_recursive_absolute(out)
	StoryFlagManager.clear_flag(FLAG_NOTE)
	var level: Node = (load("res://scenes/levels/courtyard_02.tscn") as PackedScene).instantiate()
	add_child(level)
	await _settle(5)
	var p := level.get_node(^"Player") as CharacterBody2D
	var statue := level.get_node(^"Props/StatueCompartment")
	p.global_position = Vector2(statue.global_position.x - 20.0, 559.0)
	await _settle(40)
	await _save(out, "1_world")
	statue.call("interact", p)
	await _settle(30)
	await _save(out, "2_inset")
	if glow_burst:
		for i in 12:
			await get_tree().create_timer(0.3).timeout
			await _save(out, "glow_%02d" % i)
	var view: Node = statue.call("get_inset_view")
	view.call("press_brow")
	await get_tree().create_timer(0.75).timeout
	await _save(out, "3_chin_dropping")
	await get_tree().create_timer(1.0).timeout
	await _save(out, "4_revealed")
	view.call("take_scroll")
	await get_tree().create_timer(0.5).timeout
	await _settle(10)
	await _save(out, "5_note")
	var dialogue := level.get_node(^"DialogueBox")
	dialogue.call("advance")
	dialogue.call("advance")
	await _settle(10)
	await _save(out, "6_note_page2")
	for i in 20:
		if not bool(dialogue.call("is_showing")):
			break
		dialogue.call("advance")
		await _settle(2)
	await _settle(10)
	await _save(out, "7_world_eyes_open")
	StoryFlagManager.clear_flag(FLAG_NOTE)
	get_tree().quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _save(out: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("[shot] ", name)
