extends Node2D
## 香炉回忆 v2 试验关的冒烟测试（`[TEST:incense_v2]` 行）。
##
## 覆盖：
##   · 高饱和地图按 0.5 倍铺满游戏区，固定机位在画面中心
##   · 丽娘落在出生点并站稳，左右墙挡住
##   · 走到三扇花窗下分别成为交互目标
##   · 点窗 → 丽娘立刻换背影 liniang_back.png（倒影跟着换；拿掉背影图时保持原样）、提示藏起 →
##     镜头拉近那扇窗（不出地图）→ 渐入纯白 → 窥视回忆打开、玩家被锁
##   · 前景洞比后面的场景晃得多（视差），两层都在晃
##   · 人物骨骼在各自幅度内摆动，叶子骨骼不自动算长度（不报 Bone2D 警告）；木马回忆里木马也挂骨骼前后轻摇
##   · 按 E（上升沿）请求离开 → 渐白 → 回忆收起、镜头 / 背影 / 提示 / 幕布颜色复位、
##     玩家解锁、可再次进入
##   · 地上的云用补齐后的贴图，左右漂 + 上下浮，且不超出各自幅度
##   · 小鱼一直在游、不出水面范围；丽娘站着不动不惊鱼，走近时附近的鱼受惊、
##     朝远离她的方向游
##   · 鱼激起的水纹：受惊的鱼按概率当场荡开一圈（大），平时每条鱼隔一阵点一圈（小）；
##     用描边笔触 + 水纹 shader，播完收回对象池，池满不再生成
##   · 丽娘的水中倒影：同步动画 / 帧 / 朝向，按水面线 y=483 镜像，画在水面之上、
##     丽娘之下，采样范围夹在当前帧里
##   · 箱子碎片：三扇都看过 → 鱼群聚到一点绕圈 → 丽娘站着不惊、走近才惊（整群朝远离
##     她的方向散开，荡开一圈大水纹）→ 木板从水下浮上来、浮稳后可调查 → 鼠标点木板弹出盖子的
##     画中画 → 收下（Flag、梦奁推进一阶）→ 下黑边一句 → 白幕淡出离场（写完成 / 回程 Flag）
##   · 已经拿过这块：三扇看完不聚鱼，直接淡出离场
##
## headless 自动跑并退出（退出码 = 失败数）。

const LEVEL := "res://scenes/levels/courtyard_03_incense_memory_v2.tscn"
const WATER_LINE_Y := 483.0
const GRADE_SHADER := "res://assets/shaders/sprite_scene_grade.gdshader"
const CLOUDS_LAYOUT := "res://assets/art/sprites/ambient/incense_memory/clouds_full_layout.json"
const MID_CLOUD_WHOLE := "res://assets/art/sprites/ambient/incense_memory/mid_cloud_whole.png"
const MID_CLOUD_LAYOUT := "res://assets/art/sprites/ambient/incense_memory/mid_cloud_whole_layout.json"
## PSD 画布宽（MapFront 缩放 0.5 后正好铺满 1472 游戏区）。
const CANVAS_W := 2944.0
const CLOUDS: Array[String] = [
	"MapFront/MidCloud", "MapFront/Clouds/Cloud06", "MapFront/Clouds/Cloud04",
	"MapFront/Clouds/Cloud03", "MapFront/Clouds/Cloud02", "MapFront/Clouds/Cloud01",
]
const WINDOWS := {
	&"IncenseBurnerWindow": "PeepIncenseBurner",
	&"WoodenHorseWindow": "PeepWoodenHorse",
	&"PrayerClothWindow": "PeepPrayerCloth",
}

const FLAG_FRAGMENT := &"courtyard_03.box_fragment_taken"
const FLAG_FINISHED := &"courtyard_03.incense_memory_finished"
const FLAG_RETURN := &"courtyard_03.incense_memory_return_pending"
const TRUNK := &"travel_trunk_fragment"

var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	WorldTimeManager.reset_state()
	for flag: StringName in [FLAG_FRAGMENT, FLAG_FINISHED, FLAG_RETURN]:
		StoryFlagManager.clear_flag(flag)
	MemoryManager.reset()
	MemoryManager.unlock_memory(TRUNK)
	MemoryManager.advance_memory(TRUNK)  # c01、c02 两块已经拿到
	var level: Node = (load(LEVEL) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(4)
	var player: CharacterBody2D = level.get_node("Player")
	var director: Node = level.get_node("StoryDirector")
	var peep: CanvasLayer = level.get_node("MemoryPeepView")
	var fade: ScreenFade = level.get_node("Fade") as ScreenFade

	_test_layout(level)
	_test_liniang_grade(level, player, director)
	# 开场黑幕亮起后才解锁。
	await _wait_until(func() -> bool: return not player.is_input_locked(), 3.0)
	_check(not player.is_input_locked(), "开场：黑幕亮起后玩家解锁")
	_check(fade != null and not fade.is_opaque(), "开场：黑幕已经亮起")
	_check(player.is_on_floor(), "出生：丽娘站在地面上")
	_check(absf(player.global_position.y - 483.0) < 2.0, "出生：脚底在 y≈483（站位图脚线）")
	var bgm: LevelBgm = level.get_node("Bgm") as LevelBgm
	_check(bgm != null and not bgm.playing and not bool(director.call(&"is_bgm_started")),
		"配乐：进关时不响（等点开第一扇窗）")
	# 引路：进关时鱼群就围到第一扇（香炉）窗下面绕圈，和木板同一深度。
	var guide_school: Node2D = level.get_node("MapBack/Fish")
	var burner_x: float = (level.get_node("Props/IncenseBurnerWindow") as Node2D).global_position.x
	var board_y: float = (level.get_node("Props/FishFragment") as Node2D).global_position.y
	var guide_point: Vector2 = guide_school.to_global(guide_school.call(&"get_gather_point"))
	_check(bool(guide_school.call(&"is_gathering")) and absf(guide_point.x - burner_x) < 0.5
		and absf(guide_point.y - board_y) < 0.5,
		"引路：进关时鱼群围到第一扇（香炉）窗下（%s）" % guide_point)
	await _wait_until(func() -> bool: return bool(guide_school.call(&"is_gathered")), 7.0)
	_check(bool(guide_school.call(&"is_gathered")), "引路：鱼都游到了香炉窗下的圈上")
	# 下面几项测平时自由游动 / 受惊 / 水纹：先把鱼放开，测完窗之前再围回去。
	guide_school.call(&"release")
	_check(not bool(guide_school.call(&"is_gathering")), "引路：release() 让鱼不受惊地散开照常游")

	await _test_walls(player)
	await _test_clouds(level)
	await _test_fish(level, player)
	await _test_ripples(level)
	await _test_step_ripples(level, player)
	await _test_reflection(level, player)
	# 关卡自带丽娘背影；第一扇窗临时拿掉它，验证没有背影图时的兜底，后两扇用正式背影。
	var shipped_back: Texture2D = director.get(&"back_pose_texture")
	_check(shipped_back != null and shipped_back.resource_path.ends_with("liniang_back.png")
		and shipped_back.get_size() == Vector2(512.0, 512.0),
		"背影：关卡挂上了 512×512 的丽娘背影 liniang_back.png")
	var school: Node2D = level.get_node("MapBack/Fish")
	director.call(&"refresh_fish_guide")
	await _test_window_order_start(level, player, director)
	var first := true
	var viewed := 0
	for window_name: StringName in WINDOWS:
		director.set(&"back_pose_texture", null if first else shipped_back)
		if first:
			_check(not bgm.playing, "配乐：走动、看鱼、碰墙这些都不会让配乐开始")
		await _test_window(level, player, director, peep, window_name, WINDOWS[window_name])
		if first:
			_check(bgm.playing and bool(director.call(&"is_bgm_started")),
				"配乐：点开第一扇窗后开始渐入")
		first = false
		viewed += 1
		var next: Interactable = director.call(&"get_next_window")
		_check(int(director.call(&"get_story_step")) == viewed
			and (next == null or next.name == WINDOWS.keys()[viewed]),
			"顺序：看完 %s，下一扇轮到 %s" % [window_name, next.name if next != null else "（没有了）"])
		if viewed < WINDOWS.size():
			# 鱼群整圈游到下一扇窗下（一路往那边、不回头），木板还不出现。
			var target_x: float = next.global_position.x
			var gp0: float = school.to_global(school.call(&"get_gather_point")).x
			var monotone := true
			var prev_gx := gp0
			var gt := 0.0
			while not bool(school.call(&"is_gathered")) and gt < 9.0:
				await get_tree().process_frame
				gt += get_process_delta_time()
				var gx: float = school.to_global(school.call(&"get_gather_point")).x
				if absf(gx - target_x) > absf(prev_gx - target_x) + 0.01:
					monotone = false
				prev_gx = gx
			var reached: float = school.to_global(school.call(&"get_gather_point")).x
			_check(bool(school.call(&"is_gathered")) and absf(reached - target_x) < 0.5 and monotone,
				"引路：看完 %s，鱼群一路游到下一扇 %s 窗下绕圈（%.0f → %.0f，用了 %.1f 秒）"
				% [window_name, next.name, gp0, reached, gt])
			_check(int((level.get_node("Props/FishFragment")).call(&"get_state")) == 0,
				"碎片：才看完 %d 扇，木板还不出现" % viewed)
		# 同一扇再看一遍不算新的一扇。
		if viewed == 1:
			(level.get_node("Props/%s" % window_name) as Interactable).interact(player)
			await _wait_until(func() -> bool: return peep.is_open(), 5.0)
			await _wait_until(func() -> bool: return peep._view_time >= peep.min_view_seconds, 2.0)
			peep.request_dismiss()
			await _wait_until(func() -> bool: return not director.is_playing(), 5.0)
			var still_x: float = school.to_global(school.call(&"get_gather_point")).x
			_check(int(director.call(&"get_seen_window_count")) == 1
				and absf(still_x - (director.call(&"get_next_window") as Node2D).global_position.x) < 0.5,
				"碎片：同一扇看两遍还是只算一扇，鱼群还在下一扇窗下")
			var narration: CanvasLayer = level.get_node("NarrationOverlay")
			_check(not bool(level.get_node("MemoryLines").call(&"is_playing")) and not narration.is_showing()
				and int(director.call(&"get_story_step")) == 1,
				"顺序：再看看过的窗只看画（不放对白、旁白，不推进顺序）")
	await _test_fish_fragment(level, player, director)
	level.queue_free()
	await _wait_frames(2)
	await _test_fragment_already_taken()

	print("[TEST:incense_v2] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _test_layout(level: Node) -> void:
	var back: Node2D = level.get_node("MapBack")
	var bg: Sprite2D = level.get_node("MapBack/Background")
	var world_size := bg.texture.get_size() * back.scale
	_check(world_size.is_equal_approx(Vector2(1472.0, 648.0)), "地图：铺满 1472×648 游戏区（实际 %s）" % world_size)
	var camera: Camera2D = level.get_node("Camera2D")
	_check(camera.position.is_equal_approx(Vector2(736.0, 324.0)), "镜头：固定在画面中心")
	var overlay: Sprite2D = level.get_node("MapFront/OverlayFilter")
	_check(overlay.material is ShaderMaterial, "地图：覆盖滤镜挂了叠加 shader")
	var player_index: int = level.get_node("Player").get_index()
	_check(back.get_index() < player_index and level.get_node("MapFront").get_index() > player_index,
		"地图：前景层画在丽娘之上、背景层在之下")
	_check(not level.has_node("MapBack/IncenseMemoryPose") and not level.has_node("MapFront/IncenseMemoryPose"),
		"地图：PSD 里的丽娘站位图没有摆进场景（由玩家代替）")


## 丽娘入景调色：只在这一关给玩家 Sprite 和背影套同一份调色材质，抬黑、提亮；
## 倒影读原画，做同样的提亮和抬黑。
func _test_liniang_grade(level: Node, player: CharacterBody2D, director: Node) -> void:
	var grade := director.get(&"liniang_material") as ShaderMaterial
	_check(grade != null and grade.shader != null and grade.shader.resource_path == GRADE_SHADER,
		"调色：Director 挂了丽娘入景调色材质（sprite_scene_grade）")
	if grade == null:
		return
	var sprite := player.get_node("PlayerVisual/Sprite") as CanvasItem
	var back := level.get_node("LiniangBackPose") as CanvasItem
	_check(sprite.material == grade, "调色：玩家 Sprite 套上了调色")
	_check(back.material == grade, "调色：背影也套上了同一份调色")
	var ink := grade.get_shader_parameter(&"ink_color") as Color
	var gamma := float(grade.get_shader_parameter(&"gamma"))
	_check(ink.get_luminance() > 0.03 and ink.get_luminance() < 0.2,
		"调色：纯黑只轻轻抬起一点、仍是深色（亮度 %.3f）" % ink.get_luminance())
	_check(gamma < 1.0, "调色：中间调提亮（gamma %.2f）" % gamma)
	var player_scene := (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	_check((player_scene.get_node("PlayerVisual/Sprite") as CanvasItem).material == null,
		"调色：玩家场景本身没改（别的关卡还是原画）")
	player_scene.free()
	var refl := (level.get_node("MapBack/PlayerReflection") as CanvasItem).material as ShaderMaterial
	var refl_ink: Variant = refl.get_shader_parameter(&"ink_lift_color")
	var refl_gamma: Variant = refl.get_shader_parameter(&"source_gamma")
	_check(refl_ink is Color and (refl_ink as Color).is_equal_approx(ink)
		and refl_gamma != null and is_equal_approx(float(refl_gamma), gamma),
		"调色：倒影做了和丽娘一样的抬黑 / 提亮，不会比人还黑")


func _test_walls(player: CharacterBody2D) -> void:
	player.global_position = Vector2(200.0, 483.0)
	Input.action_press(&"move_left")
	await _wait_seconds(1.2)
	Input.action_release(&"move_left")
	_check(player.global_position.x > 40.0, "边界：左墙挡住（x=%.0f）" % player.global_position.x)
	player.global_position = Vector2(1300.0, 483.0)
	Input.action_press(&"move_right")
	await _wait_seconds(1.2)
	Input.action_release(&"move_right")
	_check(player.global_position.x < 1432.0, "边界：右墙挡住（x=%.0f）" % player.global_position.x)
	await _wait_frames(4)


func _test_clouds(level: Node) -> void:
	var clouds: Array[Node2D] = []
	var seeds: Array[Vector2] = []
	var materials: Array[Material] = []
	for path in CLOUDS:
		var cloud := level.get_node_or_null(path) as Sprite2D
		_check(cloud != null, "云：%s 存在" % path)
		if cloud == null:
			return
		var mat := cloud.material as ShaderMaterial
		_check(mat != null, "云：%s 挂了翻涌 shader" % cloud.name)
		if mat != null:
			_check(not materials.has(mat), "云：%s 用自己的一份材质（不和别的云共用）" % cloud.name)
			materials.append(mat)
			var seed: Variant = mat.get_shader_parameter(&"noise_seed")
			_check(seed is Vector2 and not seeds.has(seed), "云：%s 有自己的翻涌种子 %s" % [cloud.name, seed])
			if seed is Vector2:
				seeds.append(seed)
			for p: StringName in [&"edge_breath", &"opacity_breath", &"warp_pixels"]:
				_check(_shader_value(mat, p) > 0.0, "云：%s 开了 %s（边缘涨缩 / 浓淡呼吸 / 扭动）" % [cloud.name, p])
		if cloud.name == &"MidCloud":
			await _test_mid_cloud_scroll(cloud)
			continue
		clouds.append(cloud)
		_check(cloud.texture.resource_path.ends_with("_full.png"), "云：%s 用补齐后的贴图" % cloud.name)
		_check(cloud.has_method(&"get_base_position") and float(cloud.get(&"drift_amplitude")) > 0.0,
			"云：%s 挂了漂浮组件并开了左右漂移" % cloud.name)
	var full_layout := {}
	var layout_text := FileAccess.get_file_as_string(CLOUDS_LAYOUT)
	var parsed: Variant = JSON.parse_string(layout_text)
	_check(parsed is Dictionary, "云：补齐记录 clouds_full_layout.json 可读")
	if parsed is Dictionary:
		for e: Dictionary in (parsed as Dictionary).get("entries", []):
			full_layout[e["file"]] = e
	var max_dx: Array[float] = []
	var max_dy: Array[float] = []
	max_dx.resize(clouds.size())
	max_dy.resize(clouds.size())
	max_dx.fill(0.0)
	max_dy.fill(0.0)
	var t := 0.0
	while t < 2.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		for i in clouds.size():
			var d: Vector2 = clouds[i].position - (clouds[i].call(&"get_base_position") as Vector2)
			max_dx[i] = maxf(max_dx[i], absf(d.x))
			max_dy[i] = maxf(max_dy[i], absf(d.y))
	for i in clouds.size():
		var c := clouds[i]
		var drift: float = c.get(&"drift_amplitude")
		var amp: float = c.get(&"amplitude")
		_check(max_dx[i] > 0.5 or max_dy[i] > 0.5, "云：%s 在动（横 %.1f / 竖 %.1f 画布 px）" % [c.name, max_dx[i], max_dy[i]])
		_check(max_dx[i] <= drift + 0.01 and max_dy[i] <= amp + 0.01, "云：%s 不超出漂移幅度" % c.name)
		# 补齐的边要比漂移幅度宽，漂到头也露不出原来的切口。
		var entry: Dictionary = full_layout.get(c.texture.resource_path, {})
		var ext: Dictionary = entry.get("extended_px", {})
		var covered := not entry.is_empty()
		for side: String in entry.get("cut_edges", []):
			var need := drift if side == "left" or side == "right" else amp
			if float(ext.get(side, 0.0)) < need:
				covered = false
		_check(covered, "云：%s 补齐的边比漂移幅度宽，看不到切口" % c.name)


## 中景云补成了一整朵，一直往左飘：飘出左边画面后从右边画面外接着进来。
func _test_mid_cloud_scroll(mid: Sprite2D) -> void:
	_check(mid.texture.resource_path == MID_CLOUD_WHOLE, "中景云：用补全成一整朵的贴图 mid_cloud_whole.png")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MID_CLOUD_LAYOUT))
	_check(parsed is Dictionary, "中景云：补全记录 mid_cloud_whole_layout.json 可读")
	if parsed is Dictionary:
		var layout := parsed as Dictionary
		var size: Array = layout.get("size", [])
		var canvas_pos: Array = layout.get("canvas_pos", [])
		_check(size.size() == 2 and mid.texture.get_size() == Vector2(float(size[0]), float(size[1])),
			"中景云：贴图尺寸和补全记录一致")
		var authored: Variant = _authored_property(LEVEL, "MapFront/MidCloud", &"position")
		_check(canvas_pos.size() == 2 and authored is Vector2
			and (authored as Vector2).is_equal_approx(Vector2(float(canvas_pos[0]), float(canvas_pos[1]))),
			"中景云：开场摆在原图位置（补出来的云头先藏在左边画面外）")
	_check(not mid.centered and mid.scale == Vector2.ONE, "中景云：左上角对齐、自身不缩放（坐标就是画布 px）")
	var speed: float = mid.get(&"scroll_speed")
	var wrap: Vector2 = mid.get(&"scroll_wrap")
	var tex_w := mid.texture.get_size().x
	_check(speed < 0.0, "中景云：往左平移（%.0f 画布 px/s）" % speed)
	_check(float(mid.get(&"drift_amplitude")) == 0.0, "中景云：不再左右来回漂，只往左走")
	_check(wrap.x + tex_w <= 0.0, "中景云：飘到左端时整朵已经出了画面（右边缘 %.0f）" % (wrap.x + tex_w))
	_check(wrap.y >= CANVAS_W, "中景云：从右边进来时整朵还在画面外（左边缘 %.0f）" % wrap.y)

	var start: Vector2 = mid.call(&"get_base_position")
	var t := 0.0
	var max_dx := 0.0
	var max_dy := 0.0
	while t < 1.5:
		await get_tree().process_frame
		t += get_process_delta_time()
		var d: Vector2 = mid.position - (mid.call(&"get_base_position") as Vector2)
		max_dx = maxf(max_dx, absf(d.x))
		max_dy = maxf(max_dy, absf(d.y))
	var moved: float = (mid.call(&"get_base_position") as Vector2).x - start.x
	_check(moved < speed * t * 0.8 and moved > speed * t * 1.2,
		"中景云：%.1f 秒里往左走了 %.0f 画布 px" % [t, -moved])
	_check(max_dx < 0.01 and max_dy <= float(mid.get(&"amplitude")) + 0.01 and max_dy > 0.1,
		"中景云：平移之外只轻轻上下浮（竖 %.1f）" % max_dy)

	# 直接挪到左端，再过一会儿就该从右边画面外接着进来，然后继续往左。
	mid.call(&"set_base_position", Vector2(wrap.x + 2.0, start.y))
	await _wait_seconds(0.25)
	var wrapped: Vector2 = mid.call(&"get_base_position")
	_check(wrapped.x > wrap.y + speed * 0.5 and wrapped.x <= wrap.y,
		"中景云：飘出左边后从右边接着进来（x=%.0f）" % wrapped.x)
	_check(mid.position.x >= CANVAS_W, "中景云：刚回到右边时还在画面外，看不到跳变")
	await _wait_seconds(0.25)
	_check((mid.call(&"get_base_position") as Vector2).x < wrapped.x, "中景云：回到右边后继续往左走")
	mid.call(&"set_base_position", start)


## shader 参数：材质上设了就用材质的值，没设就从 shader 源码里读默认值
## （无头跑时渲染服务器是空壳，问不到默认值）。
func _shader_value(mat: ShaderMaterial, param: StringName) -> float:
	var v: Variant = mat.get_shader_parameter(param)
	if v != null:
		return float(v)
	if mat.shader == null:
		return 0.0
	var re := RegEx.create_from_string("uniform\\s+float\\s+%s\\b[^=;]*=\\s*([-0-9.]+)" % param)
	var m := re.search(mat.shader.code)
	return float(m.get_string(1)) if m != null else 0.0


## 场景文件里给某个节点写的属性值（不受运行后移动影响）。
func _authored_property(scene_path: String, node_path: String, prop: StringName) -> Variant:
	var state := (load(scene_path) as PackedScene).get_state()
	for i in state.get_node_count():
		if not String(state.get_node_path(i)).ends_with(node_path):
			continue
		for j in state.get_node_property_count(i):
			if state.get_node_property_name(i, j) == prop:
				return state.get_node_property_value(i, j)
	return null

func _test_fish(level: Node, player: CharacterBody2D) -> void:
	var school: Node2D = level.get_node("MapBack/Fish")
	_check(school.has_method(&"get_fish_nodes"), "鱼：鱼群挂了游动组件")
	if not school.has_method(&"get_fish_nodes"):
		return
	var fish: Array[Node2D] = school.call(&"get_fish_nodes")
	_check(fish.size() == 5, "鱼：五条鱼都归鱼群管（%d）" % fish.size())
	var all_centered := true
	for f in fish:
		if not (f as Sprite2D).centered or not f.has_meta(&"art_heading_deg"):
			all_centered = false
	_check(all_centered, "鱼：贴图居中、标了画面朝向")
	var swim_rect: Rect2 = school.get(&"swim_rect")

	# 丽娘站着不动：鱼照常游，谁也不受惊；位置一直在水面范围里。
	var startled: Array[Node2D] = []
	var startle_player_x: Array[float] = []
	var startle_dy: Array[float] = []
	var on_startle := func(f: Node2D) -> void:
		startled.append(f)
		startle_player_x.append(player.global_position.x)
		startle_dy.append(f.global_position.y - player.global_position.y)
	school.connect(&"fish_startled", on_startle)
	player.global_position = Vector2(fish[0].global_position.x, WATER_LINE_Y)
	player.velocity = Vector2.ZERO
	var start: Array[Vector2] = []
	for f in fish:
		start.append(f.position)
	var inside := true
	var t := 0.0
	while t < 2.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		for f in fish:
			if not swim_rect.grow(0.5).has_point(f.position):
				inside = false
	var moved := 0
	for i in fish.size():
		if fish[i].position.distance_to(start[i]) > 5.0:
			moved += 1
	_check(moved == fish.size(), "鱼：每条都在游（%d/%d）" % [moved, fish.size()])
	_check(inside, "鱼：没游出水面范围")
	_check(startled.is_empty(), "鱼：丽娘站着不动时不惊鱼（%d 次）" % startled.size())

	# 丽娘从左边走过来：离她很近的鱼受惊，朝远离她的方向游。
	# 先把这条鱼挪到池子中段、贴近水面的地方，保证它在受惊深度以内，
	# 也免得受惊的鱼一头撞上左右池边被弹回来（那样朝向就不算数了）。
	fish[0].position = Vector2(swim_rect.get_center().x, swim_rect.position.y + 6.0)
	var from_x := clampf(fish[0].global_position.x - 260.0, 80.0, 1300.0)
	player.global_position = Vector2(from_x, WATER_LINE_Y)
	await _wait_frames(2)
	Input.action_press(&"move_right")
	await _wait_until(func() -> bool: return not startled.is_empty(), 2.5)
	Input.action_release(&"move_right")
	_check(not startled.is_empty(), "鱼：丽娘走近时有鱼受惊")
	if not startled.is_empty():
		var f0: Node2D = startled[0]
		_check(bool(school.call(&"is_startled", f0)), "鱼：受惊状态持续一会儿")
		await _wait_seconds(0.25)
		var heading: float = school.call(&"get_heading", f0)
		var away_sign := signf(f0.global_position.x - startle_player_x[0])
		if away_sign == 0.0:
			away_sign = 1.0
		_check(signf(cos(heading)) == away_sign,
			"鱼：受惊的鱼朝远离丽娘的方向游（朝向 %.0f°，丽娘在%s边）"
			% [rad_to_deg(heading), "左" if away_sign > 0.0 else "右"])
		await _wait_seconds(0.3)
		_check(signf(f0.scale.x) == away_sign, "鱼：受惊后贴图跟着翻面（scale.x=%.2f）" % f0.scale.x)
	await _wait_seconds(0.4)

	# 深水里的鱼：丽娘正好从它头顶走过也不受惊；只有贴近水面的才会。
	var depth: float = school.get(&"startle_depth")
	var radius: float = school.get(&"startle_radius")
	var deep: Node2D = fish[1]
	deep.position = Vector2(swim_rect.get_center().x, swim_rect.end.y - 4.0)
	startled.clear()
	startle_player_x.clear()
	player.global_position = Vector2(deep.global_position.x - 220.0, WATER_LINE_Y)
	player.velocity = Vector2.ZERO
	await _wait_frames(2)
	var min_dx := INF
	var min_deep_dy := INF
	Input.action_press(&"move_right")
	t = 0.0
	while player.global_position.x < deep.global_position.x + 60.0 and t < 3.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		min_dx = minf(min_dx, absf(deep.global_position.x - player.global_position.x))
		min_deep_dy = minf(min_deep_dy, deep.global_position.y - player.global_position.y)
	Input.action_release(&"move_right")
	_check(min_dx <= radius and min_deep_dy > depth,
		"鱼：丽娘从深水鱼正上方走过（最近左右 %.0f px，最浅也在水下 %.0f px）" % [min_dx, min_deep_dy])
	_check(not startled.has(deep), "鱼：深水里的鱼不受惊")
	var max_dy := -INF
	for dy in startle_dy:
		max_dy = maxf(max_dy, absf(dy))
	_check(not startle_dy.is_empty() and max_dy <= depth + 0.5,
		"鱼：受惊的鱼都贴近水面（%d 次，最深 %.0f px，上限 %.0f）" % [startle_dy.size(), max_dy, depth])
	school.disconnect(&"fish_startled", on_startle)
	await _wait_frames(4)


func _test_ripples(level: Node) -> void:
	var ripples: Node2D = level.get_node_or_null("MapBack/Ripples")
	_check(ripples != null and ripples.has_method(&"spawn_ripple"), "水纹：关卡里有水纹生成器")
	if ripples == null:
		return
	var back: Node = level.get_node("MapBack")
	_check(ripples.get_index() > back.get_node("PlayerReflection").get_index()
		and ripples.get_index() < back.get_node("FarWall").get_index(),
		"水纹：画在水面、鱼和倒影之上，远处墙面之下")
	var brush: Texture2D = ripples.get(&"brush_texture")
	_check(brush != null and brush.resource_path.ends_with("ripple_brush.png"), "水纹：用描边截下来的笔触")
	var pool_ok := ripples.get_child_count() == int(ripples.get(&"max_ripples")) + int(ripples.get(&"step_max"))
	for child in ripples.get_children():
		var mat := (child as CanvasItem).material as ShaderMaterial
		if mat == null or not mat.shader.resource_path.ends_with("water_ripple.gdshader") \
				or mat.get_shader_parameter(&"brush") != brush:
			pool_ok = false
	_check(pool_ok, "水纹：对象池里每圈都挂了水纹 shader 和笔触")

	var spawned: Array = []
	var on_spawn := func(sprite: Sprite2D, startled: bool) -> void:
		spawned.append([sprite, startled, sprite.position])
	ripples.connect(&"ripple_spawned", on_spawn)
	var school: Node2D = level.get_node("MapBack/Fish")
	var fish: Node2D = (school.call(&"get_fish_nodes") as Array)[1]

	# 受惊出不出水纹是随机的：概率 0 一圈不出，0.5 大约一半，1 每次都出。
	var chance: float = ripples.get(&"startle_chance")
	_check(chance > 0.0 and chance < 1.0, "水纹：受惊时按概率出水纹（startle_chance=%.2f）" % chance)
	ripples.set(&"ambient_interval", Vector2.ZERO)
	await _wait_until(func() -> bool: return (ripples.call(&"get_active_ripples") as Array).is_empty(), 4.0)
	ripples.set(&"startle_chance", 0.0)
	for f: Node2D in school.call(&"get_fish_nodes"):
		school.emit_signal(&"fish_startled", f)
	_check(spawned.is_empty(), "水纹：概率 0 时受惊不出水纹")
	ripples.set(&"startle_chance", 0.5)
	var hits := 0
	for i in 400:
		if bool(ripples.call(&"roll_startle_ripple")):
			hits += 1
	_check(hits > 140 and hits < 260, "水纹：概率 0.5 时大约一半出（400 次出 %d 次）" % hits)
	# 下面验证水纹本身，固定成每次都出。
	ripples.set(&"startle_chance", 1.0)

	# 受惊：鱼所在处立刻荡开一圈大的，进度往前走，播完收回。
	await _wait_until(func() -> bool: return (ripples.call(&"get_active_ripples") as Array).is_empty(), 4.0)
	school.emit_signal(&"fish_startled", fish)
	_check(spawned.size() == 1 and bool(spawned[0][1]), "水纹：鱼受惊时荡开一圈水纹")
	# 一群鱼一起受惊：各自荡开，但画面上同时最多 max_ripples 圈。
	var cap: int = ripples.get(&"max_ripples")
	for f: Node2D in school.call(&"get_fish_nodes"):
		school.emit_signal(&"fish_startled", f)
	var active_now := (ripples.call(&"get_active_ripples") as Array).size()
	_check(cap == 3 and active_now == cap and spawned.size() == cap,
		"水纹：一群鱼一起受惊同时有好几圈，但不超过 %d 圈（现在 %d）" % [cap, active_now])
	if not spawned.is_empty():
		var sprite: Sprite2D = spawned[0][0]
		var at: Vector2 = spawned[0][2]
		_check(at.distance_to(ripples.to_local(fish.global_position)) < 1.0, "水纹：出现在受惊的鱼那里")
		var mat := sprite.material as ShaderMaterial
		_check(is_equal_approx(float(mat.get_shader_parameter(&"end_radius")), float(ripples.get(&"startle_radius"))),
			"水纹：受惊用大圈")
		await _wait_seconds(0.5)
		var p1: float = ripples.call(&"get_progress", sprite)
		await _wait_seconds(0.5)
		var p2: float = ripples.call(&"get_progress", sprite)
		_check(p1 > 0.0 and p2 > p1 and absf(float(mat.get_shader_parameter(&"progress")) - p2) < 0.05,
			"水纹：一圈圈往外扩（进度 %.2f → %.2f）" % [p1, p2])
		await _wait_seconds(float(ripples.get(&"startle_seconds")))
		_check(not sprite.visible and float(ripples.call(&"get_progress", sprite)) < 0.0, "水纹：播完收回对象池")

	# 平时：每条鱼隔一阵点一圈小的；和受惊的一起算，画面上也不超过上限。
	spawned.clear()
	ripples.set(&"ambient_interval", Vector2(0.2, 0.4))
	var most := 0
	var tt := 0.0
	while tt < 1.2:
		await get_tree().process_frame
		tt += get_process_delta_time()
		most = maxi(most, (ripples.call(&"get_active_ripples") as Array).size())
	var ambient := 0
	for e: Array in spawned:
		if not bool(e[1]):
			ambient += 1
	_check(ambient >= 2, "水纹：平时鱼也会点出小水纹（1.2 秒 %d 圈）" % ambient)
	_check(most <= cap, "水纹：平时的小水纹也算在上限里（最多同时 %d 圈）" % most)
	ripples.set(&"ambient_interval", Vector2.ZERO)
	await _wait_seconds(float(ripples.get(&"ambient_seconds")) + 0.2)

	# 满了：平时的不再出；鱼受惊时顶掉最早的一圈小水纹。
	var made := 0
	for i in cap + 5:
		if ripples.call(&"spawn_ripple", Vector2(1000.0 + i * 20.0, 1100.0), false) != null:
			made += 1
	_check(made == cap, "水纹：满 %d 圈后平时的小水纹不再出（这次生成 %d）" % [cap, made])
	spawned.clear()
	school.emit_signal(&"fish_startled", fish)
	var after := (ripples.call(&"get_active_ripples") as Array).size()
	_check(spawned.size() == 1 and bool(spawned[0][1]) and after == cap
		and int(ripples.call(&"get_active_startle_count")) == 1,
		"水纹：满了时鱼受惊顶掉一圈小水纹，总数仍是 %d" % cap)
	ripples.disconnect(&"ripple_spawned", on_spawn)
	ripples.set(&"ambient_interval", Vector2(5.0, 12.0))
	ripples.set(&"startle_chance", chance)


func _test_step_ripples(level: Node, player: CharacterBody2D) -> void:
	var ripples: Node2D = level.get_node_or_null("MapBack/Ripples")
	_check(ripples != null and ripples.has_method(&"spawn_step_ripple"), "脚步水纹：水纹生成器能出脚下水纹")
	if ripples == null or not ripples.has_method(&"spawn_step_ripple"):
		return
	_check(ripples.get_node_or_null(ripples.get(&"player_path")) == player, "脚步水纹：水纹生成器接上了丽娘")
	var chance: float = ripples.get(&"step_chance")
	var startle_chance: float = ripples.get(&"startle_chance")
	var cap: int = ripples.get(&"max_ripples")
	var step_cap: int = ripples.get(&"step_max")
	_check(is_equal_approx(chance, 1.0), "脚步水纹：每一步都出（step_chance=%.2f）" % chance)
	_check(step_cap >= 3, "脚步水纹：身后能跟一小串（最多 %d 圈）" % step_cap)
	_check(float(ripples.get(&"step_line_px")) < float(ripples.get(&"line_px"))
		and float(ripples.get(&"step_alpha_scale")) < 1.0
		and float(ripples.get(&"step_radius")) < float(ripples.get(&"ambient_radius")),
		"脚步水纹：比鱼的水纹细、淡、小（%.0f px / 浓淡 ×%.2f / 半径 %.0f）"
		% [float(ripples.get(&"step_line_px")), float(ripples.get(&"step_alpha_scale")),
			float(ripples.get(&"step_radius"))])

	var steps: Array = []
	var on_step := func(sprite: Sprite2D) -> void:
		steps.append([sprite, ripples.to_global(sprite.position), player.global_position])
	ripples.connect(&"step_ripple_spawned", on_step)
	ripples.set(&"ambient_interval", Vector2.ZERO)
	ripples.set(&"startle_chance", 0.0)
	await _wait_until(func() -> bool: return (ripples.call(&"get_active_ripples") as Array).is_empty(), 4.0)

	# 概率 0：走一段一圈不出（留给以后想改回随机时用）。
	ripples.set(&"step_chance", 0.0)
	player.global_position = Vector2(200.0, WATER_LINE_Y)
	await _wait_frames(2)
	await _walk_right(player, ripples, 1.0)
	_check(steps.is_empty(), "脚步水纹：概率 0 时走路不出")

	# 每步必出：走 2 秒脚下一圈接一圈，身后跟着一小串，但不超过 step_max。
	ripples.set(&"step_chance", chance)
	player.global_position = Vector2(200.0, WATER_LINE_Y)
	await _wait_frames(2)
	var most_steps := await _walk_right(player, ripples, 2.0)
	var stride := float(ripples.get(&"step_distance"))
	_check(steps.size() >= 4, "脚步水纹：走起来一步一圈（2 秒 %d 圈，步距约 %.0f px）" % [steps.size(), stride])
	_check(most_steps >= 3 and most_steps <= step_cap,
		"脚步水纹：身后同时有一小串（最多同时 %d 圈，上限 %d）" % [most_steps, step_cap])
	var spacing_ok := true
	for i in range(1, steps.size()):
		var gap := absf((steps[i][1] as Vector2).x - (steps[i - 1][1] as Vector2).x)
		if gap < stride * 0.85 - 2.0 * float(ripples.get(&"step_jitter")) - 1.0:
			spacing_ok = false
	_check(spacing_ok, "脚步水纹：一圈和一圈隔开一步，不挤在一起")
	if not steps.is_empty():
		var sprite: Sprite2D = steps[0][0]
		var at: Vector2 = steps[0][1]
		var feet: Vector2 = steps[0][2]
		_check(absf(at.y - feet.y) < 1.0 and absf(at.x - feet.x) <= float(ripples.get(&"step_jitter")) + 0.5,
			"脚步水纹：出在丽娘脚下（偏 %.1f, %.1f）" % [at.x - feet.x, at.y - feet.y])
		var mat := sprite.material as ShaderMaterial
		_check(is_equal_approx(float(mat.get_shader_parameter(&"line_px")), float(ripples.get(&"step_line_px")))
			and is_equal_approx(float(mat.get_shader_parameter(&"ink_alpha")),
				float(ripples.get(&"ink_alpha")) * float(ripples.get(&"step_alpha_scale")))
			and is_equal_approx(float(mat.get_shader_parameter(&"end_radius")), float(ripples.get(&"step_radius"))),
			"脚步水纹：用细笔、淡墨、小圈")
	# 站着不动：串慢慢散完，再站一会儿也不出新的。
	await _wait_seconds(float(ripples.get(&"step_seconds")) + 0.2)
	_check(int(ripples.call(&"get_active_step_count")) == 0, "脚步水纹：停下后那一小串自己散掉")
	steps.clear()
	await _wait_seconds(1.0)
	_check(steps.is_empty(), "脚步水纹：站着不动不出")

	# 名额：脚步水纹另算，不占鱼的 max_ripples；脚步满了顶掉最早那圈。
	for i in step_cap + 2:
		ripples.call(&"spawn_step_ripple", Vector2(600.0 + i * 120.0, 966.0))
	_check(int(ripples.call(&"get_active_step_count")) == step_cap,
		"脚步水纹：满 %d 圈后新的一圈顶掉最早那圈" % step_cap)
	var fish_made := 0
	for i in cap + 2:
		if ripples.call(&"spawn_ripple", Vector2(1200.0 + i * 60.0, 1100.0), false) != null:
			fish_made += 1
	_check(fish_made == cap and int(ripples.call(&"get_active_fish_count")) == cap,
		"脚步水纹：不占鱼的水纹名额（鱼的照样能出 %d 圈）" % fish_made)

	ripples.disconnect(&"step_ripple_spawned", on_step)
	ripples.set(&"startle_chance", startle_chance)
	await _wait_seconds(float(ripples.get(&"ambient_seconds")) + 0.2)
	ripples.set(&"ambient_interval", Vector2(5.0, 12.0))


## 按住右走 seconds 秒再松开、等丽娘停稳；返回这期间同时最多几圈脚下水纹。
func _walk_right(player: CharacterBody2D, ripples: Node, seconds: float) -> int:
	var most := 0
	var t := 0.0
	Input.action_press(&"move_right")
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()
		most = maxi(most, int(ripples.call(&"get_active_step_count")))
	Input.action_release(&"move_right")
	await _wait_until(func() -> bool: return absf(player.velocity.x) < 1.0, 1.0)
	return most


func _test_reflection(level: Node, player: CharacterBody2D) -> void:
	var refl := level.get_node_or_null("MapBack/PlayerReflection") as AnimatedSprite2D
	_check(refl != null, "倒影：关卡里有丽娘的倒影节点")
	if refl == null:
		return
	var src: AnimatedSprite2D = player.get_node("PlayerVisual/Sprite")
	_check(refl.call(&"get_source") == src, "倒影：映的是丽娘的 Sprite")
	_check(refl.material is ShaderMaterial, "倒影：挂了倒影 shader")
	var back: Node = level.get_node("MapBack")
	_check(refl.get_index() > back.get_node("Fish").get_index()
		and refl.get_index() < back.get_node("FarWall").get_index(),
		"倒影：画在水面和鱼之上、远处墙面之下")

	# 走动中、转身后、站定后都要和本体同步。
	for step: StringName in [&"move_left", &"move_right", &""]:
		player.global_position = Vector2(736.0, WATER_LINE_Y)
		if step != &"":
			Input.action_press(step)
		await _wait_seconds(0.35)
		await _after_process()
		var label := ("走动 %s" % step) if step != &"" else "站定"
		_check(refl.visible, "倒影：%s 时可见" % label)
		_check(refl.animation == src.animation and refl.frame == src.frame,
			"倒影：%s 时动画和帧同步（%s/%d vs %s/%d）" % [label, refl.animation, refl.frame, src.animation, src.frame])
		_check(refl.flip_h == src.flip_h, "倒影：%s 时朝向同步" % label)
		var mirrored: Transform2D = refl.call(&"get_mirrored_transform")
		var src_pos := src.global_position
		var mirror_y: float = refl.call(&"get_mirror_line_y")
		_check(absf(mirrored.origin.y - (2.0 * mirror_y - src_pos.y)) < 0.01
			and absf(mirrored.origin.x - src_pos.x) < 0.01,
			"倒影：%s 时沿镜面线 y=%.1f 镜像" % [label, mirror_y])
		_check_hem_contact(refl, src, label)
		var off := refl.global_position - mirrored.origin
		_check(off.length() < 0.01, "倒影：%s 时整体不漂，脚边不脱开（%.2f, %.2f）" % [label, off.x, off.y])
		_check(refl.global_transform.determinant() < 0.0, "倒影：%s 时上下翻转" % label)
		if step != &"":
			Input.action_release(step)
	var region: Vector4 = (refl.material as ShaderMaterial).get_shader_parameter(&"region_uv")
	_check(region.z - region.x < 0.999, "倒影：shader 采样夹在当前帧的图集范围里（%s）" % region)
	var mat := refl.material as ShaderMaterial
	_check(bool(mat.get_shader_parameter(&"use_profile"))
		and mat.get_shader_parameter(&"contact_profile") is Texture2D,
		"倒影：裙边曲线交给了 shader 逐列贴脚")

	# 人离开水面（比如跳起来）时退回按水面线镜像，不再贴脚。
	var floating := AnimatedSprite2D.new()
	floating.sprite_frames = src.sprite_frames
	floating.animation = src.animation
	floating.offset = src.offset
	floating.scale = src.scale
	level.add_child(floating)
	floating.global_position = Vector2(736.0, WATER_LINE_Y - 80.0)
	refl.call(&"set_source", floating)
	_check(absf(float(refl.call(&"get_mirror_line_y")) - WATER_LINE_Y) < 0.01
		and (refl.call(&"get_contact_info") as Dictionary).is_empty()
		and not bool(mat.get_shader_parameter(&"use_profile")),
		"倒影：人离水面远时按水面线 y=%.0f 镜像" % WATER_LINE_Y)
	refl.call(&"set_source", src)
	floating.queue_free()
	await _wait_frames(4)


## 裙边每一列都和倒影接上：倒影里这一列的起点 = 本体这一列最低的不透明像素下边缘。
func _check_hem_contact(refl: Node, src: AnimatedSprite2D, label: String) -> void:
	var info: Dictionary = refl.call(&"get_contact_info")
	_check(not info.is_empty(), "倒影：%s 时贴着丽娘的下沿（找到了裙边）" % label)
	if info.is_empty():
		return
	var tex := src.sprite_frames.get_frame_texture(src.animation, src.frame) as AtlasTexture
	var img := tex.atlas.get_image()
	if img.is_compressed():
		img.decompress()
	var region := Rect2i(tex.region)
	var shifts: PackedFloat32Array = info["shifts"]
	var top: float = info["top_row"]
	var mirror_y: float = refl.call(&"get_mirror_line_y")
	var texel := absf(src.global_transform.get_scale().y)
	var worst := 0.0
	var tested := 0
	var bottom_row := int(info["bottom_row"])
	for c in range(0, region.size.x, 8):
		var b := -1
		for y in range(region.size.y - 1, -1, -1):
			if img.get_pixel(region.position.x + c, region.position.y + y).a >= 0.5:
				b = y
				break
		# 只比贴着水面、两边平缓的裙边列（手、裙子侧面那种竖直边不算）。
		if b < bottom_row - 30 or c < 8 or c > region.size.x - 9:
			continue
		var bl := -1
		var br := -1
		for y in range(region.size.y - 1, -1, -1):
			if bl < 0 and img.get_pixel(region.position.x + c - 8, region.position.y + y).a >= 0.5:
				bl = y
			if br < 0 and img.get_pixel(region.position.x + c + 8, region.position.y + y).a >= 0.5:
				br = y
		if absi(bl - b) > 12 or absi(br - b) > 12:
			continue
		var hem_y := src.to_global(Vector2(0.0, float(b + 1) + src.offset.y - region.size.y * 0.5)).y
		var refl_start := mirror_y + shifts[c] * texel
		worst = maxf(worst, absf(refl_start - hem_y))
		tested += 1
	_check(tested >= 6 and worst <= 1.6,
		"倒影：%s 时每列裙边都和倒影接上（比了 %d 列，最大差 %.2f px）" % [label, tested, worst])


func _test_window(level: Node, player: CharacterBody2D, director: Node, peep: CanvasLayer,
		window_name: StringName, root_name: String) -> void:
	var window: Interactable = level.get_node("Props/%s" % window_name) as Interactable
	var detector: InteractionDetector = player.get_node("InteractionDetector") as InteractionDetector
	player.global_position = Vector2(window.global_position.x + 30.0, 483.0)
	await _wait_frames(6)
	_check(detector.get_current_target() == window, "%s：站在窗下成为交互目标" % window_name)

	var camera: Camera2D = level.get_node("Camera2D")
	var home_pos := camera.position
	var home_zoom := camera.zoom
	var fade: ScreenFade = level.get_node("Fade") as ScreenFade
	var home_fade_color := fade.color
	var prompt: CanvasItem = level.get_node("UI/InteractionPrompt")
	var sprite: AnimatedSprite2D = player.get_node("PlayerVisual/Sprite")
	var back_pose: AnimatedSprite2D = level.get_node("LiniangBackPose")
	var reflection: Node = level.get_node("MapBack/PlayerReflection")
	var has_art: bool = director.get(&"back_pose_texture") != null

	window.interact(player)
	await get_tree().process_frame
	_check(prompt.modulate.a == 0.0, "%s：点窗后交互提示藏起" % window_name)
	if has_art:
		_check(bool(director.call(&"is_back_pose_shown")) and back_pose.visible and not sprite.visible,
			"%s：丽娘立刻换成背影" % window_name)
		_check(back_pose.global_position.distance_to(sprite.global_position) < 0.5
			and back_pose.offset == sprite.offset and back_pose.scale.is_equal_approx(sprite.global_scale.abs()),
			"%s：背影站在丽娘原位、尺寸和玩家帧一致" % window_name)
		_check(reflection.call(&"get_source") == back_pose, "%s：倒影跟着换成背影" % window_name)
	else:
		_check(sprite.visible and not back_pose.visible and not bool(director.call(&"is_back_pose_shown")),
			"%s：没给背影图时保持原造型，转场照常" % window_name)

	# 拉近 + 渐白：一路采样直到回忆打开。
	var zoom_target: float = director.get(&"zoom_target")
	var focus: Vector2 = director.call(&"get_window_focus", window, zoom_target)
	var max_zoom := 0.0
	var zoom_when_white_starts := 0.0
	var inside_map := true
	var t := 0.0
	while not peep.is_open() and t < 5.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		max_zoom = maxf(max_zoom, camera.zoom.x)
		if zoom_when_white_starts == 0.0 and fade.get_node("FadeRect").color.a > 0.02:
			zoom_when_white_starts = camera.zoom.x
		var half := Vector2(736.0, 324.0) / camera.zoom.x
		if camera.position.x - half.x < -0.5 or camera.position.x + half.x > 1472.5 \
				or camera.position.y - half.y < -0.5 or camera.position.y + half.y > 648.5:
			inside_map = false
	_check(max_zoom >= zoom_target * 0.98, "%s：镜头拉近（最大缩放 %.2f）" % [window_name, max_zoom])
	_check(zoom_when_white_starts > 1.3, "%s：先拉近、再开始泛白（泛白时缩放 %.2f）" % [window_name, zoom_when_white_starts])
	_check(inside_map, "%s：拉近时画面不出地图" % window_name)
	var window_dir := (focus - home_pos)
	var moved_dir := (camera.position - home_pos)
	_check(window_dir.length() < 1.0 or moved_dir.dot(window_dir) > 0.0,
		"%s：镜头朝那扇窗推（对准 %s）" % [window_name, focus])
	# 回忆一打开就开始从白里亮起，这里晚看了一帧，所以只要求白幕还几乎是满的。
	var white_alpha: float = (fade.get_node("FadeRect") as ColorRect).color.a
	_check(peep.is_open() and fade.color.is_equal_approx(Color.WHITE) and white_alpha > 0.9,
		"%s：全屏纯白时才换上回忆（白幕 %.2f）" % [window_name, white_alpha])
	_check(peep.is_open(), "%s：回忆打开" % window_name)
	if not peep.is_open():
		return
	var content: Node2D = peep.get_content()
	_check(content.name == root_name, "%s：打开的是 %s（实际 %s）" % [window_name, root_name, content.name])
	_check(player.is_input_locked(), "%s：看回忆时玩家被锁" % window_name)
	var scene_layer: Node2D = peep.get_scene_layer()
	var fg_layer: Node2D = peep.get_foreground_layer()
	_check(scene_layer != null and fg_layer != null, "%s：前景洞和后面场景是分开的两层" % window_name)
	if scene_layer == null or fg_layer == null:
		return

	# 采样 1.5 秒的晃动幅度和骨骼转角。
	var canvas_size: Vector2 = peep.source_canvas_size
	var overscan: float = peep.overscan
	var base: Vector2 = canvas_size * 0.5 * (1.0 - overscan)
	var bones: Array[Bone2D] = []
	_collect_bones(content, bones)
	_check(bones.size() >= 5, "%s：人物装了骨骼（%d 根）" % [window_name, bones.size()])
	var max_scene := 0.0
	var max_fg := 0.0
	var max_bone_delta: Array[float] = []
	max_bone_delta.resize(bones.size())
	max_bone_delta.fill(0.0)
	var within := true
	t = 0.0
	while t < 1.5:
		await get_tree().process_frame
		t += get_process_delta_time()
		max_scene = maxf(max_scene, (scene_layer.position - base).length())
		max_fg = maxf(max_fg, (fg_layer.position - base).length())
		for i in bones.size():
			var b := bones[i]
			var d := absf(b.rotation - b.get_rest_rotation())
			max_bone_delta[i] = maxf(max_bone_delta[i], d)
			if d > deg_to_rad(b.sway_degrees) + 0.0001:
				within = false
	_check(max_scene > 0.2 and max_fg > 0.2, "%s：两层都在晃（场景 %.2f / 前景 %.2f 画布 px）" % [window_name, max_scene, max_fg])
	_check(max_fg > max_scene * 2.0, "%s：前景晃得比后面多（视差）" % window_name)
	var moving := 0
	for d in max_bone_delta:
		if d > 0.0005:
			moving += 1
	_check(moving == bones.size(), "%s：每根骨骼都在动（%d/%d）" % [window_name, moving, bones.size()])
	_check(within, "%s：骨骼转角不超过各自幅度" % window_name)
	if window_name == &"WoodenHorseWindow":
		# 木马绕摇板着地处（画布底边）前后轻摇，贴图挂在这根骨骼下面。
		var horse_bone := content.get_node_or_null("Scene/Skeleton2D/WoodenHorseBone") as Bone2D
		var horse_i := bones.find(horse_bone)
		_check(horse_bone != null and horse_bone.get_node_or_null("WoodenHorse") is Sprite2D
			and horse_i >= 0 and max_bone_delta[horse_i] > 0.0005,
			"%s：木马跟着骨骼前后轻摇" % window_name)
	var autocalc := false
	for b in bones:
		if b.get_autocalculate_length_and_angle():
			autocalc = true
	_check(not autocalc, "%s：骨骼长度/角度手填，不自动推算" % window_name)
	# 「按 E 返回」要画在回忆里所有图层之上（同一画布层里按 z_index 排）。
	var hint: CanvasItem = peep.get_node("Hint")
	var top_z := _max_effective_z(content, 0)
	_check(hint.z_index > top_z, "%s：「按 E 返回」画在所有回忆图层之上（%d > %d）" % [window_name, hint.z_index, top_z])

	await _test_window_lines(level, director, peep, window_name)

	# 按 E 的上升沿请求离开。
	await _wait_until(func() -> bool: return peep._view_time >= peep.min_view_seconds, 2.0)
	Input.action_press(&"interact")
	await _wait_frames(3)
	Input.action_release(&"interact")
	_check(peep.is_dismiss_requested(), "%s：按 E 请求离开" % window_name)
	await _test_window_narration(level, director, window_name)
	await _wait_until(func() -> bool: return not director.is_playing(), 3.0)
	_check(not peep.is_open() and not peep.visible, "%s：回忆收起" % window_name)
	_check(not player.is_input_locked(), "%s：离开后玩家解锁" % window_name)
	await _wait_frames(4)
	_check(window.can_interact(player), "%s：可以再次察看" % window_name)
	_check(camera.zoom == home_zoom and camera.position == home_pos, "%s：回来后镜头复位" % window_name)
	_check(sprite.visible and not back_pose.visible and reflection.call(&"get_source") == sprite,
		"%s：回来后丽娘、倒影换回原造型" % window_name)
	_check(prompt.modulate.a == 1.0, "%s：回来后交互提示恢复" % window_name)
	_check(fade.color.is_equal_approx(home_fade_color) and not fade.is_opaque(),
		"%s：幕布颜色复原、画面亮着" % window_name)


## 进关时的开放顺序：只有香炉那扇能调查、轻轻发亮；木马、岁安绦淡在墙里、走近没有提示。
func _test_window_order_start(level: Node, player: CharacterBody2D, director: Node) -> void:
	var detector: InteractionDetector = player.get_node("InteractionDetector") as InteractionDetector
	_check(int(director.call(&"get_story_step")) == 0
		and director.call(&"get_next_window") == level.get_node("Props/IncenseBurnerWindow"),
		"顺序：进关时先轮到香炉那扇")
	var arts := {
		&"IncenseBurnerWindow": level.get_node("MapBack/WindowIncenseBurner"),
		&"WoodenHorseWindow": level.get_node("MapBack/WindowWoodenHorse"),
		&"PrayerClothWindow": level.get_node("MapBack/WindowPrayerCloth"),
	}
	var locked_alpha: float = director.get(&"locked_window_alpha")
	for name: StringName in [&"WoodenHorseWindow", &"PrayerClothWindow"]:
		var w: Interactable = level.get_node("Props/%s" % name)
		player.global_position = Vector2(w.global_position.x + 30.0, WATER_LINE_Y)
		player.velocity = Vector2.ZERO
		await _wait_frames(6)
		_check(detector.get_current_target() != w and not w.monitorable,
			"顺序：%s 还没轮到，走近没有提示" % name)
		_check(is_equal_approx((arts[name] as CanvasItem).modulate.a, locked_alpha),
			"顺序：%s 淡在墙里（不透明度 %.2f）" % [name, (arts[name] as CanvasItem).modulate.a])
		_check(_window_grey(level, arts[name]) == Vector2.ONE, "顺序：%s 没轮到时是灰的" % name)
	var burner_art: CanvasItem = arts[&"IncenseBurnerWindow"]
	_check(_window_grey(level, burner_art) == Vector2.ZERO, "顺序：轮到的香炉窗是原色")
	var max_glow := 0.0
	var t := 0.0
	while t < float(director.get(&"active_window_glow_seconds")):
		await get_tree().process_frame
		t += get_process_delta_time()
		max_glow = maxf(max_glow, burner_art.modulate.r)
	_check(burner_art.modulate.a == 1.0 and max_glow > 1.05,
		"顺序：轮到的香炉窗照常显示、轻轻发亮（最亮 %.2f）" % max_glow)


## 花窗的灰度：x = 窗画去色程度，y = 窗洞灰底的不透明度。
func _window_grey(level: Node, art: CanvasItem) -> Vector2:
	var pane: CanvasItem = level.get_node("MapBack/%s" % String(art.name).replace("Window", "WindowGreyPane"))
	return Vector2(float((art.material as ShaderMaterial).get_shader_parameter(&"grey")), pane.modulate.a)


## 回忆画面里的对白：放的时候不能离开、不出提示；只显示字幕，不播放人声；按 E 是跳下一句；
## 画面跟着台词动；放完才出「按 E 返回」。
func _test_window_lines(level: Node, director: Node, peep: CanvasLayer, window_name: StringName) -> void:
	var lines: Node = level.get_node("MemoryLines")
	var dialogue: Node = level.get_node("DialogueBox")
	var voice: AudioStreamPlayer = level.get_node("YoungLiniangVoice")
	var step: int = WINDOWS.keys().find(window_name)
	var expected: Array = director.call(&"_lines_for", step)
	_check(expected.size() >= 3, "%s：有对白（%d 句）" % [window_name, expected.size()])
	_check(not bool(peep.call(&"is_dismiss_enabled")) and float(peep.call(&"get_hint_alpha")) == 0.0,
		"%s：放对白时不能离开、不出「按 E 返回」" % window_name)
	await _wait_until(func() -> bool: return int(lines.call(&"get_current_index")) == 0, 4.0)
	var first: Dictionary = expected[0]
	var first_page: String = "“%s”" % String(first.text).split("\n\n")[0]
	_check(bool(dialogue.call(&"is_subtitle_active")) and dialogue.call(&"get_current_text") == first_page,
		"%s：第一句字幕出在下黑边、对白带引号（%s）" % [window_name, first_page])
	_check(not voice.playing and voice.stream == null
		and expected.all(func(line: Dictionary) -> bool: return not line.has("voice")),
		"%s：整段对白仅显示字幕，未绑定配音" % window_name)
	# 放对白时按 E：跳到下一句，不离开。
	await _wait_seconds(0.5)
	Input.action_press(&"interact")
	await _wait_frames(3)
	Input.action_release(&"interact")
	await _wait_until(func() -> bool: return int(lines.call(&"get_current_index")) >= 1, 1.5)
	_check(int(lines.call(&"get_current_index")) >= 1 and not peep.is_dismiss_requested(),
		"%s：放对白时按 E 是跳下一句、不离开" % window_name)
	var content: Node = peep.get_content()
	if window_name == &"WoodenHorseWindow":
		var bone: Node = content.get_node("Scene/Skeleton2D/WoodenHorseBone")
		var rest_deg: float = bone.get(&"sway_degrees")
		await _wait_seconds(1.0)
		_check(int(lines.call(&"get_current_index")) == 1 and float(bone.get(&"sway_degrees")) > rest_deg + 0.5,
			"%s：说到“陪我骑马”时木马摇得大一点（%.1f°）" % [window_name, float(bone.get(&"sway_degrees"))])
		# 画外旁白那句不加引号，紧接着的对白照样加。
		var narr_index := -1
		for i in expected.size():
			if String((expected[i] as Dictionary).get("speaker", "")).is_empty():
				narr_index = i
				break
		_check(narr_index > 0 and narr_index < expected.size() - 1, "%s：中间有一句画外旁白" % window_name)
		var nt := 0.0
		while int(lines.call(&"get_current_index")) < narr_index and nt < 10.0:
			lines.call(&"advance")
			await get_tree().process_frame
			nt += get_process_delta_time()
		var narr_text: String = String((expected[narr_index] as Dictionary).text)
		_check(dialogue.call(&"get_current_text") == narr_text,
			"%s：旁白不加引号（%s）" % [window_name, dialogue.call(&"get_current_text")])
		await _wait_seconds(0.5)
		lines.call(&"advance")
		await _wait_until(func() -> bool: return int(lines.call(&"get_current_index")) == narr_index + 1, 2.0)
		var after_text := "“%s”" % String((expected[narr_index + 1] as Dictionary).text).split("\n\n")[0]
		_check(dialogue.call(&"get_current_text") == after_text,
			"%s：旁白后的对白照样带引号（%s）" % [window_name, dialogue.call(&"get_current_text")])
	elif window_name == &"PrayerClothWindow":
		var strip: Node = content.get_node("Scene/Skeleton2D/ClothStrip02Bone")
		await _wait_seconds(0.6)
		_check(int(lines.call(&"get_current_index")) == 1 and float(strip.get(&"sway_degrees")) > 3.0,
			"%s：说完“不来了”布条被风吹起（%.1f°）" % [window_name, float(strip.get(&"sway_degrees"))])
	lines.call(&"skip_all")
	await _wait_until(func() -> bool: return not bool(lines.call(&"is_playing")), 3.0)
	_check(not bool(lines.call(&"is_playing")) and not bool(dialogue.call(&"is_subtitle_active")),
		"%s：对白放完、字幕收起" % window_name)
	await _wait_seconds(0.8)
	_check(bool(peep.call(&"is_dismiss_enabled")) and float(peep.call(&"get_hint_alpha")) > 0.3,
		"%s：对白放完才出现「按 E 返回」" % window_name)


## 离开回忆：渐白后白幕上出旁白（白接白），推进完白幕淡出；第一扇回来后成年丽娘说一句。
func _test_window_narration(level: Node, director: Node, window_name: StringName) -> void:
	var narration: CanvasLayer = level.get_node("NarrationOverlay")
	var fade: ScreenFade = level.get_node("Fade") as ScreenFade
	var dialogue: Node = level.get_node("DialogueBox")
	var step: int = WINDOWS.keys().find(window_name)
	var text: String = director.NARRATIONS[step]
	var pages := NarrationOverlay.split_pages(text)
	await _wait_until(func() -> bool: return narration.get_current_text() != "", 4.0)
	_check(narration.get_current_text() == pages[0] and not fade.is_opaque()
		and (fade.get_node("FadeRect") as ColorRect).color.a == 0.0,
		"%s：离开时白幕上出旁白（%s）" % [window_name, pages[0]])
	var seen: Array[String] = []
	var t := 0.0
	while narration.is_showing() and t < 10.0:
		var cur: String = narration.get_current_text()
		if cur != "" and (seen.is_empty() or seen.back() != cur):
			seen.append(cur)
		narration.advance()  # 换页淡入时不收，下一帧再推
		await get_tree().process_frame
		t += get_process_delta_time()
	_check(seen == Array(pages) and not narration.is_showing(),
		"%s：旁白 %d 页按顺序放完、白幕淡出（看到 %d 页）" % [window_name, pages.size(), seen.size()])
	if step == 0:
		await _wait_until(func() -> bool: return bool(dialogue.call(&"is_showing")), 2.0)
		_check(dialogue.call(&"get_current_text") == director.ADULT_ECHO_TEXT,
			"%s：回来后成年丽娘说“%s”" % [window_name, director.ADULT_ECHO_TEXT])
		dialogue.call(&"advance")
	else:
		await _wait_frames(4)
		_check(not bool(dialogue.call(&"is_showing")), "%s：只有第一扇回来后说那句" % window_name)


## 三扇看完之后：聚鱼 → 走近惊散 → 木板浮现 → 画中画收下 → 一句提示 → 淡出离场。
func _test_fish_fragment(level: Node, player: CharacterBody2D, director: Node) -> void:
	var reveal: Node2D = level.get_node("Props/FishFragment")
	var school: Node2D = level.get_node("MapBack/Fish")
	var ripples: Node2D = level.get_node("MapBack/Ripples")
	var dialogue: Node = level.get_node("DialogueBox")
	var fade: ScreenFade = level.get_node("Fade") as ScreenFade
	var pickup: Area2D = reveal.call(&"get_pickup")
	var visual: Sprite2D = pickup.get_node("Visual")
	var detector: InteractionDetector = player.get_node("InteractionDetector") as InteractionDetector
	var center := reveal.global_position
	var radius: float = reveal.get(&"approach_radius")

	_check(int(director.call(&"get_seen_window_count")) == 3, "碎片：三扇花窗都看过")
	var leftmost: Node2D = null
	for window_name: StringName in WINDOWS:
		var w: Node2D = level.get_node("Props/%s" % window_name)
		if leftmost == null or w.global_position.x < leftmost.global_position.x:
			leftmost = w
	_check(leftmost.name == &"WoodenHorseWindow" and absf(center.x - leftmost.global_position.x) < 0.5
		and center.y > WATER_LINE_Y, "碎片：木板固定在最左边那扇（木马）花窗正下方的水里")
	_check(int(pickup.get(&"interact_priority")) > int(leftmost.get(&"interact_priority")),
		"碎片：木板和花窗重叠时先提示木板")
	_check(bool(school.call(&"is_gathering")) and bool(reveal.call(&"is_leading")),
		"碎片：三扇看完后鱼群开始领路")
	var lead_start: Vector2 = school.to_global(school.call(&"get_gather_point"))
	var last_window_x: float = (level.get_node("Props/%s" % WINDOWS.keys()[WINDOWS.size() - 1]) as Node2D).global_position.x
	_check(absf(lead_start.x - last_window_x) < 1.0,
		"碎片：鱼群从最后看的那扇窗下出发（圆心 x=%.0f，窗 x=%.0f）" % [lead_start.x, last_window_x])
	# 领路：一会儿之后整圈往木板那边游（丽娘站着不动也会游过去），到了才算聚好。
	var prev_x := lead_start.x
	var toward := true
	var moved_away := false
	var gathered_at_feet := false
	var lt := 0.0
	while bool(reveal.call(&"is_leading")) and lt < 18.0:
		await get_tree().process_frame
		lt += get_process_delta_time()
		var gx: float = school.to_global(school.call(&"get_gather_point")).x
		if absf(gx - center.x) > absf(prev_x - center.x) + 0.01:
			toward = false
		if not moved_away and bool(school.call(&"is_gathered")):
			gathered_at_feet = true
		if absf(gx - lead_start.x) > 5.0:
			moved_away = true
		prev_x = gx
	_check(gathered_at_feet, "碎片：鱼先在窗下聚齐、绕一会儿才出发领路")
	_check(moved_away and toward and not bool(reveal.call(&"is_leading")),
		"碎片：鱼群领着往木板那边游（用了 %.1f 秒）" % lt)
	_check(school.to_global(school.call(&"get_gather_point")).distance_to(center) < 0.5,
		"碎片：鱼最后聚在木板要浮出来的地方（%s）" % center)
	_check(not pickup.visible and not pickup.monitorable, "碎片：聚鱼时木板还没出现、不能调查")
	_check((pickup.get("inset_texture") as Texture2D).resource_path.ends_with("inset_03.png")
		and (pickup.get("ground_texture") as Texture2D).resource_path.ends_with("wall_wood_04.png"),
		"碎片：水里那块用墙边木头 4，画中画是盖子（画中画 3）")
	var outside := absf(player.global_position.x - center.x) > radius
	_check(outside, "碎片：看完最后一扇时丽娘在圈外（离圆心 %.0f px）" % absf(player.global_position.x - center.x))

	# 鱼全游到圈上，绕着圆心转。
	await _wait_until(func() -> bool: return bool(school.call(&"is_gathered")), 8.0)
	_check(bool(school.call(&"is_gathered")), "碎片：所有鱼都游到了圈上")
	var gather_r: Vector2 = school.get(&"gather_radius")
	var fish: Array[Node2D] = school.call(&"get_fish_nodes")
	var start_pos: Array[Vector2] = []
	for f in fish:
		start_pos.append(f.position)
	var on_ring := true
	var t := 0.0
	while t < 1.2:
		await get_tree().process_frame
		t += get_process_delta_time()
		var c: Vector2 = school.call(&"get_gather_point")
		for f in fish:
			var d := f.position - c
			if absf(d.x) > gather_r.x + 70.0 or absf(d.y) > gather_r.y + 50.0:
				on_ring = false
	var moved := 0
	for i in fish.size():
		if fish[i].position.distance_to(start_pos[i]) > 10.0:
			moved += 1
	_check(on_ring, "碎片：鱼一直绕在圆心附近（横 ±%.0f / 竖 ±%.0f 以内）" % [gather_r.x + 70.0, gather_r.y + 50.0])
	_check(moved == fish.size(), "碎片：鱼在绕圈游，不是停着（%d/%d）" % [moved, fish.size()])

	# 站在圈边不动：不惊。
	player.global_position = Vector2(center.x + radius * 0.6, WATER_LINE_Y)
	player.velocity = Vector2.ZERO
	await _wait_seconds(0.6)
	_check(bool(school.call(&"is_gathering")) and not pickup.visible, "碎片：丽娘站着不动不惊鱼")

	# 从右边走过来：进了 approach_radius 才惊，整群朝远离她的方向散开，荡开一圈大水纹。
	var big_ripples: Array[Vector2] = []
	var on_ripple := func(sprite: Sprite2D, startled: bool) -> void:
		if startled:
			big_ripples.append(ripples.to_global(sprite.position))
	ripples.connect(&"ripple_spawned", on_ripple)
	var scatter_x: Array[float] = []
	var on_scatter := func() -> void: scatter_x.append(player.global_position.x)
	reveal.connect(&"scattered", on_scatter)
	player.global_position = Vector2(center.x + radius + 200.0, WATER_LINE_Y)
	await _wait_frames(2)
	Input.action_press(&"move_left")
	await _wait_until(func() -> bool: return not scatter_x.is_empty(), 3.0)
	Input.action_release(&"move_left")
	_check(not scatter_x.is_empty(), "碎片：丽娘走近时鱼群受惊")
	if scatter_x.is_empty():
		ripples.disconnect(&"ripple_spawned", on_ripple)
		return
	_check(absf(scatter_x[0] - center.x) <= radius + 1.0 and absf(scatter_x[0] - center.x) > radius * 0.6,
		"碎片：走进 %.0f px 以内才惊（惊时离圆心 %.0f px）" % [radius, absf(scatter_x[0] - center.x)])
	_check(not bool(school.call(&"is_gathering")), "碎片：受惊后不再聚着")
	var startled_all := fish.all(func(f: Node2D) -> bool: return bool(school.call(&"is_startled", f)))
	_check(startled_all, "碎片：整群一起受惊")
	await _wait_seconds(0.3)
	var away := 0
	for f in fish:
		if signf(cos(float(school.call(&"get_heading", f)))) == signf(f.global_position.x - scatter_x[0]):
			away += 1
	_check(away == fish.size(), "碎片：整群朝远离丽娘的方向冲（%d/%d）" % [away, fish.size()])
	_check(big_ripples.any(func(p: Vector2) -> bool: return p.distance_to(center) < 1.0),
		"碎片：圆心荡开一圈大水纹")
	ripples.disconnect(&"ripple_spawned", on_ripple)

	# 木板从水下慢慢浮上来：越来越实、越来越高；浮稳后才能调查。
	await _wait_until(func() -> bool: return pickup.visible, 2.0)
	_check(pickup.visible and not pickup.monitorable, "碎片：鱼散开后木板开始浮现（还不能调查）")
	var a0 := visual.modulate.a
	var y0 := visual.global_position.y
	await _wait_seconds(0.8)
	_check(visual.modulate.a > a0 + 0.1 and visual.global_position.y < y0 - 1.0,
		"碎片：木板越浮越实、越浮越高（透明度 %.2f→%.2f，y %.1f→%.1f）"
		% [a0, visual.modulate.a, y0, visual.global_position.y])
	# 丽娘在木板浮上来时就站在旁边：浮稳后不用走开再回来，提示直接出现。
	player.global_position = Vector2(center.x + 90.0, WATER_LINE_Y)
	player.velocity = Vector2.ZERO
	await _wait_until(func() -> bool: return bool(reveal.call(&"is_ready_to_collect")), 4.0)
	await _wait_frames(4)
	_check(bool(reveal.call(&"is_ready_to_collect")) and pickup.monitorable, "碎片：浮稳后可以调查")
	_check(bool(dialogue.call(&"is_subtitle_active"))
		and dialogue.call(&"get_current_text") == director.FRAGMENT_FOUND_TEXT,
		"碎片：浮稳时下黑边一句心声（%s）" % director.FRAGMENT_FOUND_TEXT)
	_check(detector.get_current_target() == pickup, "碎片：站在旁边等它浮稳，提示直接出现（不用走开再回来）")
	_check(visual.modulate.is_equal_approx(Color.WHITE), "碎片：浮上来后是原色")
	var h := visual.texture.get_size().y * visual.scale.y
	var board_center := visual.global_position + Vector2(0.0, -h * 0.5)
	var bob: float = reveal.get(&"bob_amplitude")
	_check(absf(board_center.x - center.x) < 0.5 and absf(board_center.y - center.y) <= bob + 0.5,
		"碎片：木板浮在圆心的水面上（中心 %s）" % board_center)
	var b1 := visual.position.y
	await _wait_seconds(0.7)
	_check(absf(visual.position.y - b1) > 0.05, "碎片：浮稳后在水上轻轻漂")

	# 鼠标点击：点在木板旁边的空水面不算；离得远（提示没对着它）点中木板也不算。
	var view: CanvasLayer = pickup.call(&"get_inset_view")
	var board_screen := visual.get_global_transform_with_canvas() * visual.get_rect().get_center()
	_click(board_screen + Vector2(0.0, 120.0))
	await _wait_frames(2)
	_check(not bool(view.call(&"is_open")), "碎片：点木板旁边的水面不弹画中画")
	player.global_position = Vector2(center.x + 400.0, WATER_LINE_Y)
	player.velocity = Vector2.ZERO
	await _wait_frames(6)
	_check(detector.get_current_target() != pickup, "碎片：走远后提示不对着木板")
	board_screen = visual.get_global_transform_with_canvas() * visual.get_rect().get_center()
	_click(board_screen)
	await _wait_frames(2)
	_check(not bool(view.call(&"is_open")) and not player.is_input_locked(),
		"碎片：离得远时点中木板也不弹画中画")

	# 走到木板前：成为交互目标 → 鼠标点木板弹出盖子的画中画 → 再按一下收下。
	player.global_position = Vector2(center.x + 20.0, WATER_LINE_Y)
	player.velocity = Vector2.ZERO
	await _wait_frames(6)
	_check(detector.get_current_target() == pickup, "碎片：站在木板前成为交互目标")
	var completed: Array[bool] = [false]
	level.connect(&"level_completed", func() -> void: completed[0] = true)
	board_screen = visual.get_global_transform_with_canvas() * visual.get_rect().get_center()
	_click(board_screen)
	await _wait_frames(4)
	_check(bool(view.call(&"is_open")), "碎片：鼠标点木板弹出画中画")
	_check(not StoryFlagManager.has_flag(FLAG_FRAGMENT), "碎片：打开它的那一下不会顺手收下")
	_check(player.is_input_locked(), "碎片：看画中画时锁着")
	_check(not StoryFlagManager.has_flag(FLAG_FRAGMENT), "碎片：只看画中画还没收下")
	view.call(&"request_collect")
	var taken_text: String = director.FRAGMENT_TAKEN_TEXT
	var taken_shown := func() -> bool:
		return bool(dialogue.call(&"is_subtitle_active")) \
			and dialogue.call(&"get_current_text") == taken_text
	await _wait_until(taken_shown, 2.0)
	_check(bool(dialogue.call(&"is_subtitle_active"))
		and dialogue.call(&"get_current_text") == director.FRAGMENT_TAKEN_TEXT,
		"碎片：画中画收起后下黑边显示一句“%s”" % director.FRAGMENT_TAKEN_TEXT)
	_check(not bool(view.call(&"is_open")) and not pickup.visible, "碎片：画中画和木板都收起")
	# 丽娘还站在木马花窗的范围里：目标可能落回花窗，但提示得藏着，不能冒出窗上的眼睛。
	var prompt: CanvasItem = level.get_node("UI/InteractionPrompt") as CanvasItem
	_check(detector.get_current_target() != pickup and is_zero_approx(prompt.modulate.a),
		"碎片：收下后交互提示跟着消失（目标 %s，提示透明度 %.2f）"
		% [detector.get_current_target(), prompt.modulate.a])
	_check(StoryFlagManager.has_flag(FLAG_FRAGMENT), "碎片：记下第三块（Flag）")
	_check(MemoryManager.get_current_stage(TRUNK) == 2, "碎片：梦奁【箱子碎片】推进到第三块")
	_check(player.is_input_locked(), "碎片：收下后不再还操作，等着离场")
	_check(not bool(director.call(&"is_leaving")), "碎片：那句话放着时还没开始淡出")

	# 一句话放完自动淡出：纯白、写完成 / 回程 Flag、交给关卡回主庭院。
	await _wait_until(func() -> bool: return completed[0], float(director.get(&"taken_text_seconds"))
		+ float(director.get(&"leave_fade_seconds")) + 2.0)
	_check(bool(director.call(&"is_leaving")), "碎片：自动开始淡出离场")
	_check(completed[0], "碎片：淡出后交给关卡回主庭院")
	_check(fade.is_opaque() and fade.color.is_equal_approx(Color.WHITE), "碎片：离场时整屏纯白")
	_check(StoryFlagManager.has_flag(FLAG_FINISHED) and StoryFlagManager.has_flag(FLAG_RETURN),
		"碎片：写下回忆完成 / 回程 Flag")
	_check(player.is_input_locked(), "碎片：离场时玩家锁着")
	_check(is_zero_approx(prompt.modulate.a), "碎片：离场时交互提示一直藏着")


## 已经拿过这块（比如读档回来）：三扇看完不再聚鱼，直接淡出离场。
func _test_fragment_already_taken() -> void:
	for flag: StringName in [FLAG_FINISHED, FLAG_RETURN]:
		StoryFlagManager.clear_flag(flag)
	StoryFlagManager.set_flag(FLAG_FRAGMENT)
	var stage := MemoryManager.get_current_stage(TRUNK)
	var level: Node = (load(LEVEL) as PackedScene).instantiate()
	add_child(level)
	await _wait_frames(4)
	var director: Node = level.get_node("StoryDirector")
	var school: Node2D = level.get_node("MapBack/Fish")
	var reveal: Node2D = level.get_node("Props/FishFragment")
	var completed: Array[bool] = [false]
	level.connect(&"level_completed", func() -> void: completed[0] = true)
	director.call(&"_start_finale")
	await _wait_until(func() -> bool: return completed[0], float(director.get(&"leave_fade_seconds")) + 2.0)
	var guide_x: float = school.to_global(school.call(&"get_gather_point")).x
	var burner_x: float = (level.get_node("Props/IncenseBurnerWindow") as Node2D).global_position.x
	_check(int(reveal.call(&"get_state")) == 0 and absf(guide_x - burner_x) < 0.5,
		"已拿过：鱼群不去木板那里（还在引路的窗下）、木板不出现")
	_check(completed[0] and StoryFlagManager.has_flag(FLAG_FINISHED), "已拿过：直接淡出离场")
	_check(MemoryManager.get_current_stage(TRUNK) == stage, "已拿过：梦奁不重复推进")
	level.queue_free()
	await _wait_frames(2)


## 子树里 CanvasItem 的最高实际 z（相对 z 逐级累加）。
func _max_effective_z(node: Node, parent_z: int) -> int:
	var best := parent_z
	for child in node.get_children():
		var z := parent_z
		var item := child as CanvasItem
		if item != null:
			z = (parent_z + item.z_index) if item.z_as_relative else item.z_index
			best = maxi(best, z)
		best = maxi(best, _max_effective_z(child, z))
	return best


func _collect_bones(node: Node, out: Array[Bone2D]) -> void:
	for child in node.get_children():
		if child is Bone2D:
			out.append(child)
		_collect_bones(child, out)


## 在视口坐标 `viewport_pos` 点一下鼠标左键（按下 + 松开），走完整的 GUI / unhandled 输入流程。
func _click(viewport_pos: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = viewport_pos
	down.global_position = viewport_pos
	get_viewport().push_input(down, true)
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	get_viewport().push_input(up, true)


func _wait_until(cond: Callable, timeout: float) -> void:
	var t := 0.0
	while not cond.call() and t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()


## 等到这一帧所有节点的 _process 都跑完（0 秒计时器在节点处理之后才结算），
## 这时倒影刚抄完本体，比较才不受物理帧先后影响。
func _after_process() -> void:
	await get_tree().process_frame
	await get_tree().create_timer(0.0).timeout


func _wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _wait_frames(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		_pass_count += 1
		print("[TEST:incense_v2] PASS  ", label)
	else:
		_fail_count += 1
		print("[TEST:incense_v2] FAIL  ", label)
