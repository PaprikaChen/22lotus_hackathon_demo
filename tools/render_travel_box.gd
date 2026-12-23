extends SceneTree
## 给「拼好的箱子」拍一张干净的图：用 c03 拼箱子那套 3D 模型和画风，装齐三块，
## 去掉操作说明，四周淡成透明。主屋娘的独白第一次提到箱子时用（mother_monologue.gd）。
##
## 要开窗跑（无头模式不渲染）：
##   Godot --path D:/22lotus -s res://tools/render_travel_box.gd
## 导出 assets/art/cg/mother_monologue/travel_box.png，之后要重新导入一次。

const OUT := "res://assets/art/cg/mother_monologue/travel_box.png"
const PUZZLE := preload("res://scripts/ui/box_lego_puzzle_3d.gd")
## 图里 1 个世界像素 = 2 个贴图像素；墨线、抖动跟着放大，和拼箱子界面里一样粗。
const SCALE := 2
const VIEW := Vector2i(1472, 828)
const CROP := Vector2i(820, 520)
const YAW := 0.45
const PITCH := 0.32
const DISTANCE := 4.3
## 镜头对准箱子中心偏上一点（箱子在图里就偏下）。
const LOOK_UP := 0.05


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = VIEW * SCALE
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var puzzle: Node3D = PUZZLE.new()
	puzzle.flip_enabled = true
	puzzle.toon_style = &"dread"  # 和 courtyard_03.tscn 的 BoxAssembly 一致
	viewport.add_child(puzzle)
	for i in 5:
		await process_frame
	puzzle.auto_solve()
	await create_timer(3.5).timeout  # 等锁死演出和扬起的灰过去
	puzzle._yaw = YAW
	puzzle._pitch = PITCH
	puzzle._distance = DISTANCE
	puzzle._focus = Vector3(0.8, 0.6 + LOOK_UP, 0.415)
	var post: ShaderMaterial = puzzle.get_post_material()
	post.set_shader_parameter(&"letterbox", 0.0)
	post.set_shader_parameter(&"vignette", 0.0)
	for key: StringName in [&"line_px", &"wobble"]:
		post.set_shader_parameter(key, float(post.get_shader_parameter(key)) * SCALE)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := viewport.get_texture().get_image()
	shot.convert(Image.FORMAT_RGBA8)
	var size := CROP * SCALE
	var image := shot.get_region(Rect2i((VIEW * SCALE - size) / 2, size))
	for y in size.y:
		for x in size.x:
			var from_center := (Vector2(x, y) / Vector2(size) - Vector2(0.5, 0.5)) * 2.0
			var color := image.get_pixel(x, y)
			color.a = 1.0 - smoothstep(0.62, 1.0, from_center.length())
			image.set_pixel(x, y, color)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	print("[travel_box] complete=%s save=%d" % [puzzle.is_complete(), image.save_png(OUT)])
	quit()
