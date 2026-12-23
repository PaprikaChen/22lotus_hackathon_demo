extends Node
## 截图工具：courtyard_02 药圃 → 石像睁眼 → 石像暗格 → 药圃笔记。必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/shot_c02_statue.tscn -- --out=C:/some/dir
##
## 先四张药圃：0a 看药圃的字（闭眼）/ 0b 字关掉（睁眼）/ 0c 走开几步的自语 / 0d 中间石像亮起。
## 再八张：走回石像前 / 按 E 弹出画中画 / 点眉心后下巴滑到一半 / 暗格露出 /
## 点纸卷后的笔记第一页 / 翻到第三句时的第二页 / 6b 读完后丽娘的自语 / 回到场景（微光收掉）。
## 加 `--glow`：画中画弹出后隔 0.3 秒连拍 12 张（glow_00..11），看眉心光圈一整个呼吸周期的明暗。

const FLAGS: Array[StringName] = [
	&"courtyard_02.herb_note_found", &"courtyard_02.statues_awake",
	&"courtyard_02.statues_noticed", &"courtyard_02.inspected.flower_spot",
]


func _ready() -> void:
	var out := "user://c02_statue"
	var glow_burst := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg == "--glow":
			glow_burst = true
	DirAccess.make_dir_recursive_absolute(out)
	_clear_flags()
	StoryFlagManager.set_flag(&"courtyard_01.incense_note_read")
	var level: Node = (load("res://scenes/levels/courtyard_02.tscn") as PackedScene).instantiate()
	add_child(level)
	await _settle(5)
	var p := level.get_node(^"Player") as CharacterBody2D
	var statue := level.get_node(^"Props/StatueCompartment")
	var garden := level.get_node(^"Props/FlowerSpot")
	var dialogue := level.get_node(^"DialogueBox")
	p.global_position = Vector2(garden.global_position.x + 40.0, 559.0)
	await _settle(30)
	garden.call("interact", p)
	await _settle(10)
	await _save(out, "0a_garden_text")
	await _close_dialogue(dialogue)
	await _settle(10)
	await _save(out, "0b_eyes_open")
	p.global_position.x += 270.0
	await _settle(30)
	await _save(out, "0c_thought")
	await _close_dialogue(dialogue)
	await get_tree().create_timer(2.2).timeout
	await _save(out, "0d_glow")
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
	dialogue.call("advance")
	dialogue.call("advance")
	await _settle(10)
	await _save(out, "6_note_page2")
	dialogue.call("advance")
	await _settle(20)
	await _save(out, "6b_note_thought")
	await _close_dialogue(dialogue)
	await get_tree().create_timer(1.8).timeout
	await _save(out, "7_world_eyes_open")
	_clear_flags()
	get_tree().quit(0)


func _clear_flags() -> void:
	for flag in FLAGS:
		StoryFlagManager.clear_flag(flag)


func _close_dialogue(dialogue: Node) -> void:
	for i in 20:
		if not bool(dialogue.call("is_showing")):
			return
		dialogue.call("advance")
		await _settle(2)


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _save(out: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("[shot] ", name)
