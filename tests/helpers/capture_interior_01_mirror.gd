extends Node
## 调试截图：interior_01 的铜镜反光和画中画。开窗跑（无头模式不渲染）：
##
##   Godot --path D:/22lotus res://tests/helpers/capture_interior_01_mirror.tscn \
##       -- --out=user://mirror
##
## 依次存 <out>_glint_a/b/c.png（反光扫过的三个时刻）、<out>_frame1.png、
## <out>_crossfade.png、<out>_frame2.png（带字幕），存完退出。

const SCENE := "res://scenes/levels/interior_01.tscn"


func _ready() -> void:
	var out := "user://mirror"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	StoryFlagManager.reset()
	var level := (load(SCENE) as PackedScene).instantiate()
	add_child(level)
	await get_tree().physics_frame
	var player := level.get_node("Player") as Node2D
	var glint := level.get_node("Props/MirrorGlint") as Node2D
	var view := level.get_node("MirrorInsetView")
	var mirror := level.get_node("Props/MirrorPoint") as Interactable

	# 先停在触发区外让相机就位，再一步踏进去。
	player.global_position.x = glint.global_position.x - 320.0
	await _frames(40)
	player.global_position.x = glint.global_position.x - 250.0
	var sweep: float = glint.get(&"sweep_seconds")
	await _seconds(sweep * 0.3)
	await _shot(out + "_glint_a.png")
	await _seconds(sweep * 0.2)
	await _shot(out + "_glint_b.png")
	await _seconds(sweep * 0.2)
	await _shot(out + "_glint_c.png")
	await _seconds(1.0)

	player.global_position.x = mirror.global_position.x - 40.0
	await _frames(30)
	mirror.interact(player)
	var fade: float = view.get(&"fade_seconds")
	var hold: float = view.get(&"hold_seconds")
	var cross: float = view.get(&"crossfade_seconds")
	await _seconds(fade + hold * 0.5)
	await _shot(out + "_frame1.png")
	await _seconds(hold * 0.5 + cross * 0.5)
	await _shot(out + "_crossfade.png")
	await _seconds(cross * 0.5 + 0.6)
	await _shot(out + "_frame2.png")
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
