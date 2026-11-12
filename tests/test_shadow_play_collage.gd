extends Node
## interior_02 拼贴测试副本（`tests/shadow_play_collage/`）的 headless 回归；
## 输出 `[TEST:shadow_collage] PASS/FAIL`，跑完自动退出。开窗运行 = 直接玩副本。
##
## 覆盖：每幕素材栏零件数、自由摆放 / 落进素材栏区回栏、船吸附后船照常出现、
## 全部摆好才解锁、鱼靠近才跳、切过零件的幕换底图、月洞门吸附、
## 第五幕红衣 → 拖灰衣换 mom2 + 不能往左 + 幕后爸爸的手与那句话、窗幕先显示上一幕 front、
## 放窗后换成本幕 front、第十幕无可摆放直接开演。

const SCENE_PATH: String = "res://tests/shadow_play_collage/shadow_play_collage.tscn"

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
	_check(_level.is_bgm_paused(), "到幕后背景音乐暂停（不是停止）")
	_check(corner.visible and corner.left_side, "幕后左上角有折角可翻回")
	_level.press_paper_corner()
	await _process_frames(2)
	_check(_level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.FRONT and not backstage.visible
		and not _player.is_input_locked(), "再点折角翻回台前、解锁")
	_check(not _level.is_bgm_paused() and bgm.playing, "回到台前背景音乐接着放")


func _test_act2_3() -> void:
	await _next_act()
	_check(_level.get_current_stage_number() == 2 and _tray_count() == 3, "第二幕：云 + 两块山石待摆")
	var paths: PackedStringArray = _level.get_loaded_stage_texture_paths()
	_check(paths.has("res://tests/shadow_play_collage/art/act02_middle.png"), "第二幕 middle 换成去掉云的底图")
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
	_check(_level.get_current_stage_number() == 3 and _tray_count() == 8, "第三幕：8 块（含爸爸）全部自由摆")
	_check(_level.get_board().get_piece(&"a3_dad") != null, "第三幕爸爸是可摆零件")
	var x: float = 150.0
	for piece: CollagePiece in _level.get_board().get_pieces():
		_drag(piece.piece_id, Vector2(x, 400))
		x += 200.0
	await _frames(1)
	_level.press_start_seal()
	await _frames(1)
	_check(_level.is_playing(), "第三幕点开演后开演")


func _test_act4_gate() -> void:
	await _next_act()
	_check(_level.get_current_stage_number() == 4 and _tray_count() == 1, "第四幕只摆月洞门")
	_check(_level.get_loaded_stage_texture_paths().has("res://tests/shadow_play_collage/art/act04_front.png"),
		"第四幕 front 换成去掉月洞门的底图")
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
	_drag(&"a5_dress", _slot_canvas("Slot_a5_dress") + Vector2(20, 30))
	await _frames(1)
	_check(_level.get_player_texture_path() == ShadowPlayConfig.MOM2_PATH, "灰衣穿上 → 换成灰衣妈妈")
	_check(_level.is_playing(), "第五幕穿好开演")
	_check(caption.visible == not caption.text.is_empty(), "第五幕开演后字幕按需出现")

	_check(not _level.get_paper_corner().visible, "第五幕定格演出前台前没有折角")
	_check(not _level.is_dad_leading(), "定格前爸爸在妈妈左后方")
	_player.global_position.x += 40.0
	await _frames(3)
	ratchet.reset_progress()
	var start_x: float = _player.global_position.x
	Input.action_press(&"move_left")
	await _frames(25)
	Input.action_release(&"move_left")
	_check(_player.global_position.x >= start_x - 4.0, "按左走不回去")
	var backstage: ShadowBackstage = _level.get_backstage()
	_check(_level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.BACK and backstage.is_open(),
		"第一次按左 → 黑幕后到了幕后")
	_check(backstage.get_dad_frame() == 2 and backstage.get_dad_hand().visible, "三帧定格演完，爸爸的手按在妈妈手上")
	_check(not backstage.is_swaying(), "爸爸的手按上后妈妈的手不动了")
	_check(backstage.get_dad_hands().size() == 2 and backstage.get_dad_hands().all(
		func(h: Node2D) -> bool: return h.visible) and backstage.get_vignette_alpha() > 0.5,
		"爸爸两只手都盖上来、四周压暗")
	_check(_level.is_bgm_paused(), "定格演出时背景音乐暂停")
	_check(backstage.get_line_text() == "“戏文里，没有回头这一折。”" and _level.is_hint_shown(),
		"定格演完，幕后幕布上出现爸爸的话（带引号）")
	_check(_level.get_paper_corner().visible, "定格演完出现折角可翻回")
	_level.press_paper_corner()
	await _process_frames(2)
	_check(_level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.FRONT and not _player.is_input_locked(),
		"翻回台前、解锁")
	_check(not _level.is_bgm_paused(), "定格后回到台前背景音乐接着放")
	_check(backstage.get_line_text().is_empty(), "翻回台前后那句话收起")
	_check(not _level.get_paper_corner().visible, "定格演过之后台前不再有折角")
	await _frames(2)
	_check(_level.is_dad_leading(), "定格之后爸爸换到妈妈右前方，带着她走")
	Input.action_press(&"move_left")
	await _frames(5)
	await _process_frames(2)
	var dad: Node2D = _level.get_node("DadPivot/PuppetVisual") as Node2D
	_check(_player.get_facing() < 0 and _level.is_dad_visible() and dad.scale.x > 0.0,
		"不能往左后按左：妈妈转身，爸爸不跟着转身")
	Input.action_release(&"move_left")
	await _frames(2)
	_check(_level.get_backstage_state() == ShadowPlayCollageLevel.Backstage.FRONT, "再按左不再进幕后")


func _test_windows_and_final() -> void:
	for act: int in range(6, 10):
		await _next_act()
		var previous_front: String = String(ShadowPlayConfig.get_stage(act - 2).get("front", ""))
		_check(_level.get_loaded_stage_texture_paths().has(previous_front),
			"第%d幕开场显示上一幕的 front" % act)
		_check(_tray_count() == 1, "第%d幕只摆一扇窗" % act)
		_drag(&"window", Vector2(1000, 520))
		await _frames(1)
		_check(_level.get_board().get_piece(&"window").is_placed() and _level.is_playing(),
			"第%d幕窗吸附到中心并开演" % act)
		_check(not _level.get_paper_corner().visible, "第%d幕开演后没有折角" % act)
		if _level.is_dad_visible():
			await _frames(2)
			_check(_level.is_dad_leading(), "第%d幕爸爸仍在妈妈右前方" % act)
	await _next_act()
	_check(not _level.get_paper_corner().visible, "终幕没有折角")
	_check(_level.get_current_stage_number() == 10, "到第十幕")
	_check(_level.get_board().is_finished() and _level.is_playing(), "第十幕无可摆放，直接开演")
	_check(_level.get_mom_rod_count() == 0, "终幕妈妈没有操纵杆")
