extends Node
## 把游廊捡到第四块碎片时的画中画（`scenes/ui/last_fragment_view.tscn`，碎片是代码拼的）
## 渲染成一张贴图，给梦奁详情页和主屋「拿出来看」用，保证几处是同一张图。
## 那个画中画的画面改了就重跑一次（要开窗，无头不渲染），再让编辑器重新导入：
##
##   Godot --path D:/22lotus res://tools/render_last_fragment_inset.tscn

const VIEW := preload("res://scenes/ui/last_fragment_view.tscn")
const LID: Texture2D = preload("res://assets/art/sprites/interactables/courtyard_03/wall_box/inset_03.png")
const OUT := "res://assets/art/sprites/interactables/hallway_chase/last_fragment_inset.png"


func _ready() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(LID.get_size())
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var view := VIEW.instantiate()
	# 原尺寸、顶格、碎片停在中间位置不浮动。
	view.source_scale = 1.0
	view.source_top_y = 0.0
	view.gameplay_height = float(viewport.size.y)
	view.float_pixels = 0.0
	view.fade_seconds = 0.01
	viewport.add_child(view)
	view.get_node(^"Root/Backdrop").visible = false
	view.get_node(^"Root/Hint").visible = false
	view.open(LID)
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var error := viewport.get_texture().get_image().save_png(OUT)
	print("[RENDER] last_fragment_inset: %s %s" % [viewport.size, error_string(error)])
	get_tree().quit(0 if error == OK else 1)
