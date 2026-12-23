extends Node
## 调试截图：interior_01 的竖排信笺写满时的样子。开窗跑（无头模式不渲染）：
##   Godot --path D:/22lotus res://tests/helpers/capture_letter.tscn -- --out=user://letter.png

const DIRECTOR := "res://scenes/levels/interior_01_story_director.gd"


func _ready() -> void:
	var out := "user://letter.png"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	var constants := (load(DIRECTOR) as GDScript).get_script_constant_map()
	var view := VerticalLetterView.new()
	view.fade_duration = 0.0
	view.reveal_duration = 0.0
	add_child(view)
	_play(view, constants)
	for i in 60:
		await get_tree().process_frame
		if view.get_caption_text() == constants["LETTER_CLOSING"]:
			break
		view.advance()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()


func _play(view: VerticalLetterView, constants: Dictionary) -> void:
	await view.show_letter(constants["LETTER_TEXT"])
	await view.show_caption(constants["LETTER_CLOSING"])
