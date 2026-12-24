extends Node
## interior_02 十幕皮影戏（拼贴版，正式关卡）的 headless 回归；
## 输出 `[TEST:shadow_collage] PASS/FAIL`，跑完自动退出。开窗运行 = 直接玩 interior_02。
##
## 覆盖：每幕素材栏零件数、自由摆放 / 落进素材栏区回栏、船吸附后船照常出现、
## 全部摆好才解锁、鱼靠近才跳、切过零件的幕换底图、月洞门吸附、
## 第五幕红衣 → 拖灰衣换 mom2 + 不能往左 + 幕后爸爸的手与那句话、窗幕先显示上一幕 front、
## 放窗后换成本幕 front、第十幕无可摆放直接开演。

const OUTER_GATE: String = "res://assets/art/backgrounds/drama/acts/shared/outer_gate.png"
const SCENE_PATH: String = "res://scenes/levels/interior_02.tscn"

var _pass_count: int = 0
var _fail_count: int = 0
var _level: ShadowPlayCollageLevel = null
var _player: Player = null


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()
	else:
		add_child((load(SCENE_PATH) as PackedScene).instantiate())


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
		print("[TEST:shadow_collage] PASS  %s" % label)
	else:
		_fail_count += 1
		print("[TEST:shadow_collage] FAIL  %s" % label)


func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().physics_frame


## 零件上任意一个不透明点（逐像素点击判定下，中心可能是透明的）。
func _grab_point(piece: CollagePiece) -> Vector2:
	for gy: int in range(1, 20):
		for gx: int in range(1, 20):
			var local: Vector2 = -piece.hit_size * 0.5 + piece.hit_size * Vector2(gx, gy) / 20.0
			var point: Vector2 = piece.to_global(local)
			if piece.contains_global_point(point):
				return point
	return piece.global_position


## 把零件拖到画布坐标 `canvas_pos`（零件原点落在那里）再松手。
func _drag(piece_id: StringName, canvas_pos: Vector2) -> bool:
	var board: CollageBoard = _level.get_board()
	var piece: CollagePiece = board.get_piece(piece_id)
	if piece == null:
		return false
	var grab: Vector2 = _grab_point(piece)
	if not board.pick_at(grab):
		return false
	var offset: Vector2 = piece.global_position - grab
	board.drag_to(board.to_global(canvas_pos) - offset)
	board.release()
	return true


func _slot_canvas(slot_prefix: String) -> Vector2:
	for child: Node in _level.get_board().get_children():
		if child is CollageSlot and String(child.name).begins_with(slot_prefix):
			return (child as CollageSlot).position
	return Vector2(-9999, -9999)


func _tray_count() -> int:
	var count: int = 0
	for piece: CollagePiece in _level.get_board().get_pieces():
		if not piece.is_placed():
			count += 1
	return count


## 素材栏是一本书：每块皮影落在书给的摆放格上、缩进格子里，相角盖在皮影上面。
func _check_book_tray(board: CollageBoard) -> void:
	var book: BookTray = board.get_node_or_null(^"Tray/Book") as BookTray
	_check(book != null, "素材栏是一本书")
	if book == null:
		return
	var slots: Array[Vector2] = book.get_slot_positions()
	var size: Vector2 = book.get_slot_size()
	var ok: bool = slots.size() == _tray_count()
	for piece: CollagePiece in board.get_pieces():
		if piece.is_placed():
			continue
		var fits: bool = (piece.hit_size * piece.scale.x).x <= size.x + 0.5 \
			and (piece.hit_size * piece.scale.x).y <= size.y + 0.5
		ok = ok and slots.has(piece.position) and fits
	_check(ok, "皮影各占一个书页摆放格且不超出")
	var corners: Node2D = board.get_node_or_null(^"Tray/Corners") as Node2D
	_check(corners != null and corners.z_index > board.tray_piece_z, "纸相角压在皮影上面")


## 鱼的跳跃在 _process 里更新；headless 下一帧渲染里可能跑好几个物理帧，
## 所以这里等的是渲染帧。
func _process_frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame


func _next_act() -> void:
	await _level.advance_stage()
	await _frames(3)


func _run_self_test() -> void:
	print("[TEST:shadow_collage] --- start ---")
	await _test_lesson()
	_level = (load(SCENE_PATH) as PackedScene).instantiate() as ShadowPlayCollageLevel
	_level.fade_duration = 0.0
	_level.board_timing_scale = 0.0
	_level.backstage_timing_scale = 0.0
	add_child(_level)
	_player = _level.get_node("Player") as Player
	await _frames(3)

	await _test_act1()
	await _test_act2_3()
	await _test_act4_gate()
	await _test_act5_dress()
	await _test_windows_and_final()

	print("[TEST:shadow_collage] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


## 第一幕教学：拖动 → 船 → 鱼 → 开演 → 左右走 → 学会后消失。用单独一份关卡跑。
func _test_lesson() -> void:
	const Lesson := preload("res://scripts/ui/shadow_play/first_act_lesson.gd")
	_level = (load(SCENE_PATH) as PackedScene).instantiate() as ShadowPlayCollageLevel
	_level.fade_duration = 0.0
	_level.board_timing_scale = 0.0
	_check(is_equal_approx(_level.first_act_lesson_delay, 2.0), "教学提示默认等 2 秒")
	_level.first_act_lesson_delay = 0.4
	add_child(_level)
	await _process_frames(3)
	var lesson: Lesson = _level.get_node("LessonLayer/Lesson") as Lesson
	var player: Player = _level.get_node("Player") as Player
	var board: CollageBoard = _level.get_board()
	_check(not lesson.visible and not board.has_node("BoatGhost") and board.is_active(), "刚进来先不出提示和船影，但已经能拖")
	await get_tree().create_timer(0.6).timeout
	_check(lesson.visible and lesson.get_step() == Lesson.Step.DRAG, "第一幕开场讲怎么拖动")
	_check(board.has_node("BoatGhost"), "船该放的位置有淡影")
	_drag(&"a1_fish_1", Vector2(500, 650))
	board.pick_at(_grab_of(&"a1_boat"))
	await _process_frames(2)
	_check(lesson.get_step() == Lesson.Step.BOAT, "拿起过皮影后收成短句：把船拖到脚下")
	board.release()
	_drag(&"a1_boat", _slot_canvas("Slot_a1_boat"))
	await _process_frames(2)
	_check(lesson.get_step() == Lesson.Step.FISH and not board.has_node("BoatGhost"), "船摆好 → 提醒摆鱼、船影收走")
	_drag(&"a1_fish_2", Vector2(1300, 640))
	await _process_frames(2)
	_check(lesson.get_step() == Lesson.Step.START, "全部摆好 → 提醒点开演")
	_level.press_start_seal()
	await _process_frames(3)
	_check(lesson.get_step() == Lesson.Step.WALK and not player.is_input_locked(), "开演后讲左右行走，且能立刻走")
	Input.action_press(&"move_right")
	await _frames(20)
	await _process_frames(2)
	_check(lesson.get_step() == Lesson.Step.EXIT, "走动后收成短句：向右进入下一幕")
	await _frames(110)
	Input.action_release(&"move_right")
	await _process_frames(3)
	_check(not is_instance_valid(lesson), "走出一段后教学消失")
	remove_child(_level)
	_level.queue_free()
	_level = null
	await _process_frames(2)


func _grab_of(piece_id: StringName) -> Vector2:
	var piece: CollagePiece = _level.get_board().get_piece(piece_id)
	for gx: int in range(1, 20):
		for gy: int in range(1, 20):
			var point: Vector2 = piece.to_global(-piece.hit_size * 0.5 + piece.hit_size * Vector2(gx, gy) / 20.0)
			if piece.contains_global_point(point):
				return point
	return piece.global_position


func _test_act1() -> void:
	var board: CollageBoard = _level.get_board()
	_check(_level.get_current_stage_number() == 1 and board.is_active(), "第一幕进入摆放")
	_check(_tray_count() == 3, "第一幕素材栏：两条鱼 + 船")
	_check_book_tray(board)
	_check(_player.get_input_lock_sources().has(ShadowPlayCollageLevel.PLACEMENT_LOCK), "摆放期间锁玩家")
	_check(not _level.is_boat_visible(), "船摆好前不出现")
	var caption: Label = _level.get_node("CaptionLayer/Caption") as Label
	_check(not caption.text.is_empty() and not caption.visible, "摆放期间字幕先藏着")

	var book: BookTray = _level.get_book_tray()
	var fish_slot: int = _level._book_pieces.find(board.get_piece(&"a1_fish_1"))
	_drag(&"a1_fish_1", Vector2(700, 600))
	var fish: CollagePiece = board.get_piece(&"a1_fish_1")
	_check(fish.free_placed and fish.position.is_equal_approx(Vector2(700, 600)), "鱼可以自由摆在台上任意处")
	await _process_frames(2)
	_check(not book.is_slot_shown(fish_slot), "皮影拿出书 → 这一格的相角也不显示")
	_drag(&"a1_fish_1", Vector2(700, 900))
	_check(not fish.is_placed(), "拖进素材栏区域松手 → 回栏")
	await _process_frames(2)
	_check(book.is_slot_shown(fish_slot), "放回书里 → 相角重新出现")
	_drag(&"a1_fish_1", Vector2(500, 650))

	_drag(&"a1_boat", _slot_canvas("Slot_a1_boat") + Vector2(60, -40))
	_check(_level.is_boat_visible() and not board.get_piece(&"a1_boat").visible, "船吸附到脚下 → 船出现、零件隐藏")
	_check(not _level.is_playing(), "还有一条鱼没摆，不开演")
	_drag(&"a1_fish_2", Vector2(1300, 640))
	await _frames(1)
	var seal: StartSeal = _level.get_start_seal()
	_check(not _level.is_playing() and _player.is_input_locked() and seal.visible,
		"多块皮影全部摆好 → 不自动开演，出现开演印")
	_check(not _level.is_book_shown(), "全部摆上台 → 书消失，只留开演印")
	_drag(&"a1_fish_2", Vector2(1200, 600))
	_check(board.get_piece(&"a1_fish_2").position.is_equal_approx(Vector2(1200, 600)) and seal.visible,
		"开演前台上的皮影还能挪")
	var boat: CollagePiece = board.get_piece(&"a1_boat")
	_check(not board.pick_at(boat.global_position) or board.get_dragging() != boat, "固定落点的船吸附后不能再拿起")
	_drag(&"a1_fish_2", Vector2(1200, 900))
	_check(board.get_piece(&"a1_fish_2").position.is_equal_approx(Vector2(1200, 600))
		and not _level.is_book_shown() and seal.visible,
		"书收起后皮影拖到下方 → 回到原处，书不再出现、开演印还在")
	_drag(&"a1_fish_2", Vector2(1300, 640))
	_check(_level.press_start_seal(), "点开演印")
	await _frames(1)
	_check(_level.is_playing() and not _player.is_input_locked(), "点了开演 → 解锁开演")
	_check(caption.visible, "开演时字幕出现")
	_check(not _level.get_paper_corner().visible, "第一幕没有折角")

	var fish2: CollagePiece = board.get_piece(&"a1_fish_2")
	_player.global_position.x = fish2.global_position.x + 5000.0
	await _process_frames(3)
	_check(not _level.get_hopping_fish().has(&"a1_fish_2"), "妈妈离得远，鱼不跳")
	_player.global_position.x = fish2.global_position.x
	await _process_frames(3)
	_check(_level.get_hopping_fish().has(&"a1_fish_2"), "妈妈靠近，鱼跳起来")
	_player.global_position.x = fish2.global_position.x + 5000.0
	await _process_frames(3)
	_check(not _level.get_hopping_fish().has(&"a1_fish_2") and fish2.rotation == 0.0, "走远后鱼落回原位")
	await _test_fixed_fish()


## 布景里固定的小鱼：靠近翻动，走远把这一轮翻完后回到原位。
func _test_fixed_fish() -> void:
	var small: Sprite2D = _level.get_node("StageVisual/Middle/small_fish") as Sprite2D
	for _i: int in 600:
		if not _level.is_fixed_fish_hopping():
			break
		await get_tree().process_frame
	var home: Vector2 = small.position
	var spawn_x: float = float(ShadowPlayConfig.get_stage(0)["spawn_x"])
	_check(absf(small.global_position.x - spawn_x) <= _level.fixed_fish_wake_distance, "妈妈出场就在小鱼的翻动范围里")
	_player.global_position.x = small.global_position.x + 200.0
	var moved: float = 0.0
	for _i: int in 60:
		await get_tree().physics_frame
		moved = maxf(moved, home.distance_to(small.position))
	_check(moved > 30.0, "妈妈靠近，固定的小鱼翻动（最多 %.0f 像素）" % moved)
	_player.global_position.x = small.global_position.x + 5000.0
	for _i: int in 200:
		await get_tree().physics_frame
	_check(not _level.is_fixed_fish_hopping() and small.position.is_equal_approx(home)
		and is_zero_approx(small.rotation) and is_equal_approx(small.scale.x, 1.0), "走远后小鱼翻完停回原位")


## 第 2–4 幕：右上折角 → 翻到幕后只看妈妈的手在摇 → 左上折角翻回。
func _test_peek_backstage() -> void:
	var corner: PaperCorner = _level.get_paper_corner()
	var backstage: ShadowBackstage = _level.get_backstage()
	_check(corner.visible and not corner.left_side, "开演后右上角出现折角")
	_level.press_paper_corner()
	await _process_frames(2)
	_check(_level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.BACK and backstage.is_open(),
		"点折角翻到幕后")
	_check(backstage.is_swaying() and not backstage.get_dad_hand().visible, "幕后只有妈妈的手在摇")
	_check(_player.is_input_locked(), "幕后时妈妈不能走")
	var bgm: AudioStreamPlayer = _level.get_node("Bgm") as AudioStreamPlayer
	_check(_level.is_bgm_muffled() and bgm.playing and bgm.volume_db < bgm.get("bgm_volume_db"),
		"到幕后背景音乐接着放，但变小变闷")
	_check(corner.visible and corner.left_side, "幕后左上角有折角可翻回")
	_level.press_paper_corner()
	await _process_frames(2)
	_check(_level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.FRONT and not backstage.visible
		and not _player.is_input_locked(), "再点折角翻回台前、解锁")
	_check(not _level.is_bgm_muffled() and bgm.playing and is_equal_approx(bgm.volume_db, bgm.get("bgm_volume_db")),
		"回到台前背景音乐恢复原样")


func _test_act2_3() -> void:
	await _next_act()
	_check(_level.get_current_stage_number() == 2 and _tray_count() == 3, "第二幕：云 + 两块山石待摆")
	_check(_level.get_placement_hints() == null, "第二幕没有落点投影")
	var paths: PackedStringArray = _level.get_loaded_stage_texture_paths()
	_check(paths.has("res://assets/art/backgrounds/drama/acts/act02/bridge_path.png"), "第二幕固定布景是桥和山路")
	_check(_player.is_input_locked(), "第二幕摆放期间锁玩家")
	for piece_id: StringName in [&"a2_cloud", &"a2_rock_left", &"a2_rock_right"]:
		_drag(piece_id, Vector2(900, 300))
	await _frames(1)
	_check(not _level.is_playing(), "第二幕摆完先不开演")
	_level.press_start_seal()
	await _frames(1)
	_check(_level.is_playing(), "第二幕点开演后开演")
	await _test_peek_backstage()

	await _next_act()
	_check(_level.get_current_stage_number() == 3 and _tray_count() == 9, "第三幕：9 块（含爸爸、桥分远近两块）全部自由摆")
	_check(_level.get_board().get_piece(&"a3_dad") != null, "第三幕爸爸是可摆零件")
	await _test_act3_hints()
	var x: float = 150.0
	for piece: CollagePiece in _level.get_board().get_pieces():
		_drag(piece.piece_id, Vector2(x, 400))
		x += 200.0
	await _frames(1)
	_level.press_start_seal()
	await _frames(1)
	_check(_level.is_playing(), "第三幕点开演后开演")
	var left: int = 0
	for piece: CollagePiece in _level.get_board().get_pieces():
		left += int(_level.get_placement_hints().is_hinting(piece))
	_check(left == 0, "开演后没有投影留在台上")


## 第三幕的落点投影：每块一片、拿起时自己亮、靠近就对齐（含书后面的位置）、放别处也算。
func _test_act3_hints() -> void:
	var board: CollageBoard = _level.get_board()
	var hints: Node2D = _level.get_placement_hints()
	var matched: int = 0
	for piece: CollagePiece in board.get_pieces():
		var hint: Sprite2D = hints.get_hint(piece)
		matched += int(hint != null and hints.is_hinting(piece) and hint.position == piece.home_spot)
	_check(matched == 9, "第三幕九块皮影各有一片投影，落在原画的位置")

	var arch: CollagePiece = board.get_piece(&"a3_arch")
	var dad: CollagePiece = board.get_piece(&"a3_dad")
	_check(not board.free_area.has_point(arch.home_spot), "石拱的原位在书后面、自由区之外")
	var grab: Vector2 = _grab_point(arch)
	board.pick_at(grab)
	var offset: Vector2 = arch.global_position - grab
	_check(hints.is_highlighted(arch) and not hints.is_highlighted(dad), "拿起石拱时只有它的投影亮起来")
	await _process_frames(40)
	_check((board.get_node(^"Tray") as Node2D).modulate.a < 0.99, "拖动时书变半透明，露出后面的落点")
	board.drag_to(board.to_global(arch.home_spot + Vector2(50, -40)) - offset)
	board.release()
	_check(arch.is_placed() and arch.position == arch.home_spot, "石拱在投影附近松手会对齐过去")
	_check(not hints.is_hinting(arch), "摆好的皮影投影收走")
	_check(board._piece_at(arch.to_global(Vector2(0, 40))) != arch, "书挡着的地方抓不到后面的石拱")

	_drag(&"a3_dad", Vector2(700, 300))
	_check(dad.is_placed() and dad.position.distance_to(Vector2(700, 300)) < 1.0, "离投影远的地方照样能自由摆")
	_check(not hints.is_hinting(dad), "摆在别处的皮影投影也收走")


func _test_act4_gate() -> void:
	await _next_act()
	_check(_level.get_current_stage_number() == 4 and _tray_count() == 1, "第四幕只摆月洞门")
	var paths: PackedStringArray = _level.get_loaded_stage_texture_paths()
	_check(paths.has("res://assets/art/backgrounds/drama/acts/act04/near_garden.png") and not paths.has(OUTER_GATE),
		"第四幕近景在、月洞门还没摆上")
	_drag(&"a4_gate", Vector2(300, 150))
	_check(not _level.get_board().get_piece(&"a4_gate").is_placed(), "月洞门离原位太远 → 回栏")
	_drag(&"a4_gate", Vector2(1060, 560))
	await _frames(1)
	var gate: CollagePiece = _level.get_board().get_piece(&"a4_gate")
	_check(gate.is_placed() and gate.position.is_equal_approx(Vector2(960, 486)), "月洞门吸附回原位")
	_check(_level.is_playing() and not _level.get_start_seal().visible, "第四幕只有一块：摆上自动开演")


func _test_act5_dress() -> void:
	await _next_act()
	_check(_level.get_current_stage_number() == 5 and _tray_count() == 1, "第五幕只摆灰衣")
	_check(_level.get_player_texture_path() == ShadowPlayConfig.MOM1_PATH, "第五幕开场妈妈还是红衣")
	var caption: Label = _level.get_node("CaptionLayer/Caption") as Label
	_check(not caption.visible, "第五幕摆放期间字幕藏着")
	var ratchet: RatchetWall = _level.get_node("RatchetWall") as RatchetWall
	_check(ratchet.armed, "第五幕起不能往左")
	_check(is_equal_approx(_player.global_position.x, 560.0), "第五幕妈妈从中间偏左开始")
	var mom_canvas: Vector2 = _level.get_board().to_local(_player.global_position)
	_check(absf(_slot_canvas("Slot_a5_dress").x - mom_canvas.x) < 150.0, "灰衣落点跟着妈妈的新起点")
	_check(not _level.is_dad_leading(), "换衣前爸爸在妈妈左后方")
	_drag(&"a5_dress", _slot_canvas("Slot_a5_dress") + Vector2(20, 30))
	await _frames(1)
	_check(_level.get_player_texture_path() == ShadowPlayConfig.MOM2_PATH, "灰衣穿上 → 换成灰衣妈妈")
	_check(_level.is_playing(), "第五幕穿好开演")
	_check(caption.visible == not caption.text.is_empty(), "第五幕开演后字幕按需出现")

	_check(not _level.get_paper_corner().visible, "第五幕定格演出前台前没有折角")
	await _frames(2)
	_check(_level.is_dad_leading(), "换上灰衣后爸爸走到妈妈右前方，带着她走")
	await _test_dad_walks_over()
	_player.global_position.x += 40.0
	await _frames(3)
	ratchet.reset_progress()
	var start_x: float = _player.global_position.x
	_check(is_equal_approx(_level.cutscene_return_delay, 3.0), "定格演完停 3 秒自动回台前")
	_level.backstage_timing_scale = 0.2 # 留出时间看演完、还没翻回的那一刻
	var dad_x: float = (_level.get_node("DadPivot") as Node2D).global_position.x
	Input.action_press(&"move_left")
	await _frames(45)
	var dad_visual: Node2D = _level.get_node("DadPivot/PuppetVisual") as Node2D
	_check(is_equal_approx((_level.get_node("DadPivot") as Node2D).global_position.x, dad_x)
		and absf(dad_visual.rotation_degrees) < 0.1, "妈妈往回走时爸爸站在原地、不摇晃")
	_check(_level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.FRONT
		and _player.global_position.x < start_x - 80.0, "第一次往左：先真的往回走，还没触发")
	await _frames(25)
	Input.action_release(&"move_left")
	_check(_level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.CUTSCENE, "往左走满一秒才触发过场")
	for _i: int in 300:
		if _level.is_hint_shown():
			break
		await get_tree().physics_frame
	await _frames(18)
	var backstage: ShadowBackstage = _level.get_backstage()
	_check(_level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.CUTSCENE and backstage.is_open(),
		"第一次按左 → 黑幕后到了幕后")
	_check(backstage.get_dad_frame() == 2 and backstage.get_dad_hand().visible, "三帧定格演完，爸爸的手按在妈妈手上")
	_check(not backstage.is_swaying(), "爸爸的手按上后妈妈的手不动了")
	_check(backstage.get_dad_hands().size() == 2 and backstage.get_dad_hands().all(
		func(h: Node2D) -> bool: return h.visible) and backstage.get_vignette_alpha() > 0.5,
		"爸爸两只手都盖上来、四周压暗")
	_check(_level.is_bgm_muffled(), "定格演出时背景音乐也变小变闷")
	_check(backstage.get_line_text() == "“戏文里，没有回头这一折。”" and _level.is_hint_shown(),
		"定格演完，幕后幕布上出现爸爸的话（带引号）")
	_check(not _level.get_paper_corner().visible, "定格演出没有折角，不用玩家点")
	for _i: int in 200:
		if _level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.FRONT:
			break
		await get_tree().physics_frame
	await _frames(20)
	_level.backstage_timing_scale = 0.0
	_check(_level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.FRONT and not _player.is_input_locked(),
		"黑幕后自动回到台前、解锁")
	_check(not (_level.get_node("BackstageLayer/Blackout") as CanvasItem).visible and not backstage.visible,
		"黑幕和幕后画面都收走")
	_check(not _level.is_bgm_muffled(), "定格后回到台前背景音乐恢复原样")
	_check(backstage.get_line_text().is_empty(), "翻回台前后那句话收起")
	_check(not _level.get_paper_corner().visible, "定格演过之后台前不再有折角")
	await _frames(2)
	_check(_level.is_dad_leading() and absf((_level.get_node("DadPivot") as Node2D).global_position.x
		- _player.global_position.x - _level._dad_distance) < 1.0, "定格之后爸爸回到妈妈右前方原来的距离")
	start_x = _player.global_position.x
	Input.action_press(&"move_left")
	await _frames(25)
	await _process_frames(2)
	_check(_player.global_position.x >= start_x - 4.0, "过场之后按左走不回去")
	var dad: Node2D = _level.get_node("DadPivot/PuppetVisual") as Node2D
	_check(_player.get_facing() < 0 and _level.is_dad_visible() and dad.scale.x > 0.0,
		"不能往左后按左：妈妈转身，爸爸不跟着转身")
	Input.action_release(&"move_left")
	await _frames(2)
	_check(_level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.FRONT, "再按左不再进幕后")


## 爸爸走到前面时像走路一样左右摇晃，到位后站稳。
func _test_dad_walks_over() -> void:
	var dad: Node2D = _level.get_node("DadPivot/PuppetVisual") as Node2D
	_level._set_dad_leading(false)
	_level._set_dad_leading(true, 1.0)
	var low: float = 0.0
	var high: float = 0.0
	for _i: int in 50:
		await get_tree().physics_frame
		low = minf(low, dad.rotation_degrees)
		high = maxf(high, dad.rotation_degrees)
	_check(low < -0.5 and high > 0.5, "爸爸摇晃着走到前面（%.1f° 到 %.1f°）" % [low, high])
	for _i: int in 90:
		await get_tree().physics_frame
	_check(_level.is_dad_leading() and absf(dad.rotation_degrees) < 0.1, "走到位后站稳")


func _test_windows_and_final() -> void:
	var last_pavilion: Rect2 = Rect2()
	for act: int in range(6, 10):
		await _next_act()
		var previous_frame: String = String(_level._get_act_art(act - 2)["frame"]["path"])
		var paths: PackedStringArray = _level.get_loaded_stage_texture_paths()
		_check(paths.has(previous_frame) and paths.has(OUTER_GATE), "第%d幕开场垫着上一幕的门框、外层门在" % act)
		_check(_tray_count() == 1, "第%d幕只摆一扇窗" % act)
		if act <= 7:
			var art: Sprite2D = _level.get_node(^"StageVisual/Front/pavilion") as Sprite2D
			var pavilion: Rect2 = Rect2(art.position, art.texture.get_size() * art.scale)
			if act == 7:
				_check(absf(pavilion.size.x - last_pavilion.size.x) < 12.0
					and absf(pavilion.position.x - last_pavilion.position.x) < 12.0
					and absf(pavilion.end.y - last_pavilion.end.y) < 12.0,
					"第七幕的亭子和第六幕一样大、台基在同一处（人穿过去不顶梁）")
			last_pavilion = pavilion
		_drag(&"window", Vector2(1000, 520))
		await _frames(1)
		var window: CollagePiece = _level.get_board().get_piece(&"window")
		var home: Rect2 = Interior02Level.entry_rect(_level._get_act_art(act - 1)["frame"])
		_check(window.is_placed() and window.position.is_equal_approx(home.get_center()) and _level.is_playing(),
			"第%d幕窗吸附回原位并开演" % act)
		_check(not _level.get_loaded_stage_texture_paths().has(previous_frame), "第%d幕套上新门框后旧门框收走" % act)
		_check(not _level.get_paper_corner().visible, "第%d幕开演后没有折角" % act)
		if _level.is_dad_visible():
			await _frames(2)
			_check(_level.is_dad_leading(), "第%d幕爸爸仍在妈妈右前方" % act)
	await _next_act()
	_check(not _level.get_paper_corner().visible, "终幕没有折角")
	_check(_level.get_current_stage_number() == 10, "到第十幕")
	_check(_level.get_board().is_finished() and _level.is_playing(), "第十幕无可摆放，直接开演")
	_check(_level.get_mom_rod_count() == 0, "终幕妈妈没有操纵杆")
