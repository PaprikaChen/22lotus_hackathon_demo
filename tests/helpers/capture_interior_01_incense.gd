extends Node
## 调试截图：interior_01 和离书下的香炉。开窗跑（无头模式不渲染）：
##
##   Godot --path D:/22lotus res://tests/helpers/capture_interior_01_incense.tscn \
##       -- --out=user://incense
##
## 依次存 <out>_appear.png（闪现后）、<out>_lines.png（丽娘第一句）、
## <out>_light_q.png（是否点燃）、<out>_smoke.png（点着、烟起）、
## <out>_enter_q.png（是否进入浮烟回忆）、<out>_lit_idle.png（问题还开着、烟在循环）、
## <out>_to_white.png / <out>_to_black.png（选「是」后白幕、沉黑），存完退出。

const SCENE := "res://scenes/levels/interior_01.tscn"


func _ready() -> void:
	var out := "user://incense"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	StoryFlagManager.reset()
	StoryFlagManager.set_flag(&"interior_01.mirror_memory_seen")
	StoryFlagManager.set_flag(&"interior_01.shelf_puzzle_solved")
	StoryFlagManager.set_flag(&"interior_01.letter_read")
	var level := (load(SCENE) as PackedScene).instantiate()
	add_child(level)
	await get_tree().physics_frame
	var player := level.get_node("Player") as Node2D
	var director := level.get_node("StoryDirector")
	var art := level.get_node("Props/IncenseBurner")
	var point := level.get_node("Props/IncenseBurnerPoint") as Interactable
	var dialogue := level.get_node("DialogueBox")

	player.global_position.x = point.global_position.x - 150.0
	await _frames(40)
	director.set(&"incense_appear_delay", 0.2)
	# 香炉在坠墙真相之后才出现：跳过那段演出，直接从「回到屋里」接。
	StoryFlagManager.set_flag(&"interior_01.wall_truth_seen")
	await director.call("_bring_incense")
	await _seconds(0.3)
	await _shot(out + "_appear.png")

	point.interact(player)
	await _frames(10)
	await _shot(out + "_lines.png")
	dialogue.advance()
	await _frames(2)
	dialogue.advance()
	await _frames(10)
	await _shot(out + "_light_q.png")
	dialogue.select_choice(0)
	await _seconds(1.0)
	await _shot(out + "_smoke.png")
	await _seconds(1.2)
	await _shot(out + "_enter_q.png")
	await _seconds(1.5)
	await _shot(out + "_lit_idle.png")
	dialogue.select_choice(0)
	await _seconds(0.8)
	await _shot(out + "_to_white.png")
	await _seconds(1.6)
	await _shot(out + "_to_black.png")
	get_tree().quit(0)


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var err := get_viewport().get_texture().get_image().save_png(path)
	print("[CAPTURE] %s (err=%d)" % [ProjectSettings.globalize_path(path), err])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout
