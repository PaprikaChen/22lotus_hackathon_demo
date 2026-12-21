extends Node
## 调试工具：海报素材巡游截图。逐关把丽娘摆到各个点位、等镜头停稳，每个点拍两张：
##   *_A.png  游戏画面（有丽娘；对话框、交互提示、菜单等 UI 全藏掉）
##   *_B.png  空景（再藏掉丽娘的立绘，灯光保留）
## 皮影戏（--level=shadow）每幕把皮影摆回原画位置、开演后拍：A 带字幕，B 不带字幕。
## 无头不渲染，必须开窗跑，一关一个进程：
##
##   Godot --path D:/22lotus --windowed --resolution 2560x1440 \
##       res://tests/helpers/capture_poster_tour.tscn -- --level=c01 --out=C:/some/dir
##
## 只读关卡、不存档。剧情导演停掉、Area2D 全部关掉监听，瞬移不会触发剧情和陷阱。
## 截出来的图带上下黑边，裁边另做。

const LEVELS: Dictionary = {
	"c01": {"scene": "res://scenes/levels/courtyard_01.tscn", "points": [
		[1000.0, "锈门"], [1800.0, "杂草"], [2600.0, "春幡"], [3300.0, "石桥"],
		[4464.0, "香炉"], [4950.0, "刻痕与木马"], [5800.0, "布条"], [6950.0, "西墙"], [8650.0, "里院门"]]},
	"c02": {"scene": "res://scenes/levels/courtyard_02.tscn", "points": [
		[500.0, "游廊入口"], [1250.0, "仕女图"], [2600.0, "路边木板"], [3740.0, "石像与浮游花"],
		[4800.0, "出口"]]},
	"c03": {"scene": "res://scenes/levels/courtyard_03.tscn", "points": [
		[1025.0, "似曾路过"], [2200.0, "佛像"], [3300.0, "中段"], [4500.0, "香炉"],
		[5425.0, "墓碑"], [6300.0, "灯谜墙前"], [6950.0, "西墙残箱"], [7215.0, "灯笼"]]},
	"memory": {"scene": "res://scenes/levels/courtyard_03_incense_memory.tscn", "points": [
		[700.0, "记忆左"], [1349.0, "香炉"], [1952.0, "木马"], [2646.0, "岁安绦"], [3300.0, "记忆右"]]},
	"hallway": {"scene": "res://scenes/levels/hallway_chase.tscn", "points": [
		[300.0, "梦醒处"], [1000.0, "匾额门洞"], [2000.0, "游廊"], [2915.0, "倒柱"], [3500.0, "河面", "hover"],
		[4030.0, "倒梁"], [4500.0, "莲桩河面", "hover"], [5200.0, "对岸"], [5706.0, "家训柱"]]},
	"c04": {"scene": "res://scenes/levels/courtyard_04.tscn", "points": [
		[300.0, "醒来处"], [1300.0, "院中"], [2300.0, "小径"], [3250.0, "浮游花圃"],
		[4650.0, "锁住的院门"], [5450.0, "破窗"]]},
	"i01": {"scene": "res://scenes/levels/interior_01.tscn", "points": [
		[262.0, "矮桌"], [542.0, "药碗"], [1300.0, "屋中"], [1908.0, "破窗"], [2323.0, "书架"],
		[2802.0, "旧柜"], [3201.0, "镜屏"], [3500.0, "屏风"], [4350.0, "书案"], [4937.0, "信与架子"]]},
}
const SHADOW_SCENE: String = "res://scenes/levels/interior_02.tscn"
const MENU_SCENE: String = "res://scenes/ui/MainMenu.tscn"
const PROLOGUE_SCENE: String = "res://scenes/ui/prologue.tscn"
const UI_LAYER_NAMES: Array[String] = ["UI", "DialogueBox", "ScreenFade", "RotaryLock",
	"PauseMenu", "ControlHint", "MemoryBoxUI", "MemoryToast", "WorldDimmer"]

var _out: String = "user://poster_tour"


func _ready() -> void:
	var args := _parse_args()
	_out = args.get("out", _out)
	DirAccess.make_dir_recursive_absolute(_out)
	var which: String = args.get("level", "c01")
	match which:
		"shadow":
			await _shoot_shadow_play()
		"menu":
			await _shoot_plain(MENU_SCENE, "menu", [90])
		"prologue":
			await _shoot_plain(PROLOGUE_SCENE, "prologue", [60, 240, 480])
		_:
			if not LEVELS.has(which):
				push_error("capture_poster_tour: 未知关卡 %s" % which)
				get_tree().quit(1)
				return
			await _shoot_level(which, LEVELS[which])
	get_tree().quit(0)


func _shoot_level(key: String, cfg: Dictionary) -> void:
	var level: Node = (load(cfg.scene) as PackedScene).instantiate()
	if key == "hallway":
		level.set(&"jump_tutorial_enabled", false)
		level.set(&"dream_gap_tutorial_enabled", false)
	add_child(level)
	await _frames(10)
	_neutralize(level)
	_report_layers()
	var player := level.get_node(^"Player") as CharacterBody2D
	var ref_y: float = player.global_position.y
	var index: int = 0
	for point: Array in cfg.points:
		index += 1
		if point.size() > 2:
			# 河面这类没有落脚处的地方：丽娘悬空当镜头锚点，只拍空景。
			player.set_physics_process(false)
			player.global_position = Vector2(float(point[0]), ref_y)
			await _settle_camera()
			await _save_pair(player, "%s_%02d_%s" % [key, index, point[1]], false)
			player.set_physics_process(true)
			continue
		if not _place(player, float(point[0]), ref_y):
			print("[POSTER] %s %s：x=%s 下方没有地面，跳过" % [key, point[1], point[0]])
			continue
		await _settle_camera()
		await _save_pair(player, "%s_%02d_%s" % [key, index, point[1]])
	if key == "hallway":
		await _shoot_hallway_ghost(level, player, index)


## 花窗家丁现身 + 回头逃跑。Ghost 的 Area2D 已关监听，抓不到丽娘。
func _shoot_hallway_ghost(level: Node, player: CharacterBody2D, index: int) -> void:
	_place(player, 5950.0, player.global_position.y)
	await _settle_camera()
	var encounter: Node = level.get_node_or_null(^"WindowEncounter")
	if encounter == null:
		return
	encounter.call("play")
	await _seconds(1.6)
	await _save_single("hallway_%02d_家丁现身" % (index + 1))
	# 现身对白要翻页才会结束。
	var dialogue: Node = level.get_node_or_null(^"DialogueBox")
	for _i: int in 600:
		if not bool(encounter.call("is_playing")):
			break
		if dialogue != null and bool(dialogue.call("is_showing")):
			dialogue.call("advance")
		await _frames(3)
	_place(player, 5650.0, player.global_position.y)
	level.call("start_window_chase", true)
	await _seconds(0.8)
	await _save_single("hallway_%02d_追逐一" % (index + 2))
	await _seconds(1.2)
	await _save_single("hallway_%02d_追逐二" % (index + 3))


func _shoot_shadow_play() -> void:
	var manifest: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string(ShadowPlayCollageLevel.MANIFEST_PATH))
	for stage: int in range(1, 11):
		var level: Node = (load(SHADOW_SCENE) as PackedScene).instantiate()
		level.set(&"starting_stage", stage)
		add_child(level)
		await _seconds(1.5)
		var board := level.call("get_board") as CollageBoard
		if board != null:
			await _finish_placement(level, board, manifest)
		await _seconds(2.5)
		var corner := level.call("get_paper_corner") as CanvasItem
		if corner != null:
			corner.visible = false
		var shot := "shadow_%02d_第%d幕" % [stage, stage]
		_hide_ui()
		await _frames(2)
		_save(await _grab(), shot + "_A")
		var caption := level.get_node_or_null(^"CaptionLayer") as CanvasLayer
		if caption != null:
			caption.visible = false
		await _frames(2)
		_save(await _grab(), shot + "_B")
		level.queue_free()
		await _frames(5)


## 和 test_interior_02 一样把素材栏的皮影摆上台；能吸附的去落点，自由摆放的回原画位置。
func _finish_placement(level: Node, board: CollageBoard, manifest: Dictionary) -> void:
	var pieces_info: Dictionary = manifest.get("pieces", {})
	# 原画位置可能落在素材书那一条里（free_area 之外），先放进可摆区域，开演后再挪回原位。
	var originals: Dictionary = {}
	var area: Rect2 = board.free_area.grow(-4.0)
	for piece: CollagePiece in board.get_pieces():
		if piece.is_placed():
			continue
		var target := Vector2(300.0, 300.0)
		var info: Dictionary = pieces_info.get(String(piece.piece_id), {})
		if not info.is_empty():
			var r: Array = info["rect"]
			target = Rect2(r[0], r[1], r[2], r[3]).get_center()
			if piece.free_place:
				originals[piece] = target
				target = target.clamp(area.position, area.end)
		for child: Node in board.get_children():
			var slot := child as CollageSlot
			if slot != null and slot.can_accept(piece):
				target = slot.position
				break
		var grab := _grab_point(piece)
		if board.pick_at(grab):
			board.drag_to(board.to_global(target) - (piece.global_position - grab))
			board.release()
		await _frames(2)
	if board.is_ready_to_finish():
		level.call("press_start_seal")
	await _frames(4)
	for piece: CollagePiece in originals:
		piece.position = originals[piece]
		piece.home_position = originals[piece]


func _grab_point(piece: CollagePiece) -> Vector2:
	for gy: int in range(1, 20):
		for gx: int in range(1, 20):
			var point: Vector2 = piece.to_global(-piece.hit_size * 0.5 + piece.hit_size * Vector2(gx, gy) / 20.0)
			if piece.contains_global_point(point):
				return point
	return piece.global_position


func _shoot_plain(scene_path: String, key: String, at_frames: Array) -> void:
	var node: Node = (load(scene_path) as PackedScene).instantiate()
	add_child(node)
	var elapsed: int = 0
	var index: int = 0
	for target: int in at_frames:
		await _frames(target - elapsed)
		elapsed = target
		index += 1
		_save(await _grab(), "%s_%02d" % [key, index])


# --- 摆位与镜头 ---------------------------------------------------------------------

## 从参考高度上方往下打射线找地面，避开从天而降的隐形墙顶。
func _place(player: CharacterBody2D, x: float, ref_y: float) -> bool:
	var query := PhysicsRayQueryParameters2D.create(Vector2(x, ref_y - 300.0), Vector2(x, ref_y + 1500.0),
			player.collision_mask, [player.get_rid()])
	var hit := player.get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	player.global_position = Vector2(x, (hit.position as Vector2).y - 1.0)
	player.velocity = Vector2.ZERO
	return true


func _settle_camera() -> void:
	for _i: int in 45:
		await get_tree().physics_frame
	var cam := get_viewport().get_camera_2d()
	if cam != null:
		cam.reset_smoothing()
	await _frames(20)


func _neutralize(level: Node) -> void:
	for node: Node in _descendants(level):
		if node is Area2D:
			(node as Area2D).set_deferred(&"monitoring", false)
	var director := level.get_node_or_null(^"StoryDirector")
	if director != null:
		director.process_mode = Node.PROCESS_MODE_DISABLED
	var cam := get_viewport().get_camera_2d()
	if cam != null and cam.has_method(&"set_left_gate"):
		cam.call("set_left_gate", -1)
		cam.call("set_right_gate", -1)


# --- 截图 -------------------------------------------------------------------------

func _save_pair(player: CharacterBody2D, shot: String, with_player: bool = true) -> void:
	_hide_ui()
	await _frames(2)
	if with_player:
		_save(await _grab(), shot + "_A")
	var visuals: Array[CanvasItem] = []
	for path: NodePath in [^"PlayerVisual", ^"Visual"]:
		var item := player.get_node_or_null(path) as CanvasItem
		if item != null and item.visible:
			item.visible = false
			visuals.append(item)
	await _frames(2)
	_save(await _grab(), shot + "_B")
	for item: CanvasItem in visuals:
		item.visible = true


func _save_single(shot: String) -> void:
	_hide_ui()
	await _frames(2)
	_save(await _grab(), shot)


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save(image: Image, shot: String) -> void:
	var path := "%s/%s.png" % [_out, shot]
	var err := image.save_png(path)
	print("[POSTER] %s (%dx%d, err=%d)" % [path, image.get_width(), image.get_height(), err])


func _hide_ui() -> void:
	for node: Node in _descendants(get_tree().root):
		var layer := node as CanvasLayer
		if layer != null and _is_ui_layer(layer):
			layer.visible = false


func _is_ui_layer(layer: CanvasLayer) -> bool:
	if layer is ParallaxBackground or layer is FrameBars:
		return false
	if UI_LAYER_NAMES.has(String(layer.name)):
		return true
	if layer.scene_file_path.begins_with("res://scenes/ui/"):
		return true
	var script := layer.get_script() as Script
	return script != null and script.resource_path.begins_with("res://scripts/ui/")


func _report_layers() -> void:
	for node: Node in _descendants(get_tree().root):
		var layer := node as CanvasLayer
		if layer != null:
			print("[POSTER] layer %s -> %s" % [layer.get_path(), "藏" if _is_ui_layer(layer) else "留"])


func _descendants(root: Node) -> Array[Node]:
	var result: Array[Node] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		result.append(node)
		stack.append_array(node.get_children())
	return result


func _frames(count: int) -> void:
	for _i: int in maxi(count, 0):
		await get_tree().process_frame


func _seconds(duration: float) -> void:
	await get_tree().create_timer(duration).timeout


func _parse_args() -> Dictionary:
	var result: Dictionary = {}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var parts := arg.substr(2).split("=", true, 1)
			result[parts[0]] = parts[1]
	return result
