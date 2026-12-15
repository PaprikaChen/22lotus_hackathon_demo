extends Node
## 截图工具：拼箱子特写在各个三渲二风格下的样子（开局 / 拿着一块 / 拼好）。必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/shot_box_toon.tscn -- --out=C:/some/dir [--styles=dusk,dusk_grey]
##
## 存成 <out>/<风格>_<状态>.png，然后自动退出。

const BoxLegoUI := preload("res://scripts/ui/box_lego_ui.gd")
const ToonStyle := preload("res://scripts/ui/box_toon_style.gd")


func _ready() -> void:
	var out := "user://box_toon"
	var styles: Array = ToonStyle.STYLES.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg.begins_with("--styles="):
			styles = Array(arg.substr(9).split(",")).map(func(n: String) -> StringName: return StringName(n))
	DirAccess.make_dir_recursive_absolute(out)
	for style: StringName in styles:
		var ui: CanvasLayer = BoxLegoUI.new()
		ui.toon_style = String(style)
		add_child(ui)
		ui.open()
		await _settle(20)
		_save(out, style, "1_start")
		var puzzle = ui.get_puzzle()
		puzzle.pick(&"left")
		puzzle.hover_at(puzzle.target_center(&"left"))
		ui._say(ui.thought_marks)   # 顺便看心声文字的样子
		await _settle(30)
		_save(out, style, "2_held")
		puzzle.cancel()
		puzzle.auto_solve()
		await _settle(60)
		_save(out, style, "3_solved")
		ui.queue_free()
		await _settle(2)
	get_tree().quit(0)


func _settle(frames: int) -> void:
	for _i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _save(dir: String, style: StringName, state: String) -> void:
	var path := "%s/%s_%s.png" % [dir, style, state]
	var err := get_viewport().get_texture().get_image().save_png(path)
	print("[SHOT] %s err=%d" % [path, err])
