extends Node
## 皮影拼贴白盒（`tests/collage_whitebox/`）+ CollageBoard / RatchetWall 自动回归；
## 输出 `[TEST:collage] PASS/FAIL`，headless 跑完自动退出。
##
## 覆盖：素材栏升起与玩家锁、远处松手回栏、吸附到最近合法落点、不兼容落点拒收、
## 已摆零件可再拿起换位、全部摆好才开演、摆法/变体汇报、走过零件触发演出、
## 预放锁定零件拿不起、灰衣换装、第五幕起不能往左 + 回头提示只出一次、
## 窗让戏幕加深、空素材栏的终幕直接开演、出口换幕。

const ROOM_PATH: String = "res://tests/collage_whitebox/collage_whitebox.tscn"

var _pass_count: int = 0
var _fail_count: int = 0
var _room: CollageWhitebox = null
var _player: Player = null


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()
	else:
		var room: Node = (load(ROOM_PATH) as PackedScene).instantiate()
		add_child(room)


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
		print("[TEST:collage] PASS  %s" % label)
	else:
		_fail_count += 1
		print("[TEST:collage] FAIL  %s" % label)


func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().physics_frame


func _drag(board: CollageBoard, piece_id: StringName, target: Vector2) -> CollageSlot:
	var piece: CollagePiece = board.get_piece(piece_id)
	if piece == null or not board.pick_at(piece.global_position):
		return null
	board.drag_to(target)
	return board.release()


func _slot_pos(board: CollageBoard, slot_id: StringName) -> Vector2:
	return board.get_slot(slot_id).global_position


func _run_self_test() -> void:
	print("[TEST:collage] --- start ---")
	_room = (load(ROOM_PATH) as PackedScene).instantiate() as CollageWhitebox
	_room.fade_duration = 0.0
	_room.board_timing_scale = 0.0
	add_child(_room)
	_player = _room.get_node("Player") as Player
	await _frames(3)

	await _test_free_act()
	await _test_exit_and_half_act()
	await _test_locked_dad()
	await _test_dress_and_left_lock()
	await _test_windows()
	await _test_empty_final_act()

	print("[TEST:collage] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _test_free_act() -> void:
	var board: CollageBoard = _room.get_board()
	_check(_room.get_act_index() == 0, "开场是第一幕")
	_check(board.is_active(), "第一幕进入摆放阶段")
	_check(_player.get_input_lock_sources().has(CollageWhitebox.PLACEMENT_LOCK), "摆放期间玩家被锁")
	_check(not _room.is_playing(), "摆好前不开演")
	var tray: Node2D = board.get_node("Tray") as Node2D
	_check(tray.position == board.tray_shown_position, "素材栏升起")

	var far: CollageSlot = _drag(board, &"fish", Vector2(30, 30))
	var fish: CollagePiece = board.get_piece(&"fish")
	_check(far == null and fish.get_parent() == tray and fish.position == fish.home_position,
		"远处松手 → 回素材栏原位")
	_check(is_equal_approx(fish.scale.x, fish.tray_scale), "回栏后恢复素材栏缩放")

	var wrong: CollageSlot = _drag(board, &"boat", _slot_pos(board, &"fish_mid"))
	_check(wrong == null and not board.get_piece(&"boat").is_placed(), "不兼容落点拒收（船放不进鱼位）")

	var mid: CollageSlot = _drag(board, &"fish", _slot_pos(board, &"fish_mid") + Vector2(40, -30))
	_check(mid != null and mid.slot_id == &"fish_mid", "靠近落点 → 吸附到 fish_mid")
	_check(fish.global_position.is_equal_approx(_slot_pos(board, &"fish_mid")), "吸附后原点对齐落点")
	_check(is_equal_approx(fish.scale.x, 1.0), "摆上戏台恢复原大小")

	var moved: CollageSlot = _drag(board, &"fish", _slot_pos(board, &"fish_left"))
	_check(moved != null and moved.slot_id == &"fish_left" and board.get_slot(&"fish_mid").occupant == null,
		"已摆零件可再拿起换位，旧落点腾空")

	_drag(board, &"boat", _slot_pos(board, &"boat_far"))
	_check(board.is_active() and not _room.is_playing(), "还差一块时仍在摆放")
	_drag(board, &"mountain", _slot_pos(board, &"mountain_right"))
	await _frames(1)
	_check(board.is_finished() and _room.is_playing(), "全部摆好 → 开演")
	_check(not _player.get_input_lock_sources().has(CollageWhitebox.PLACEMENT_LOCK), "开演后解锁玩家")
	_check(tray.position == board.tray_hidden_position, "开演时素材栏收起")
	var placements: Dictionary = board.get_placements()
	_check(placements.get(&"fish") == &"fish_left" and placements.get(&"boat") == &"boat_far",
		"摆法汇报 piece→slot")
	_check(board.get_variant(&"mountain") == &"mountain_right", "变体可查")

	_check(not _room.get_reacted_pieces().has(&"fish"), "玩家没走到之前鱼不动")
	_player.global_position.x = fish.global_position.x + 10.0
	await _frames(2)
	_check(_room.get_reacted_pieces().has(&"fish") and not _room.get_reacted_pieces().has(&"boat"),
		"走过鱼 → 鱼演出；船在更远处还没轮到")


func _test_exit_and_half_act() -> void:
	_player.global_position.x = _room.exit_x + 5.0
	await _frames(3)
	_check(_room.get_act_index() == 1, "走到出口 → 换到下一幕")
	var board: CollageBoard = _room.get_board()
	_check(board.is_active(), "第二幕进入摆放")
	var mountain: CollagePiece = board.get_piece(&"mountain")
	_check(mountain.locked and mountain.is_placed(), "预放零件开场就在落点上")
	var free_count: int = 0
	for piece: CollagePiece in board.get_pieces():
		if not piece.is_placed():
			free_count += 1
	_check(free_count == 2, "第二幕一半预放、一半待摆（2 块）")
	var ratchet: RatchetWall = _room.get_node("RatchetWall") as RatchetWall
	_check(not ratchet.armed, "第五幕之前没有棘轮墙")


func _test_locked_dad() -> void:
	_room.start_act(2)
	await _frames(1)
	var board: CollageBoard = _room.get_board()
	var dad: CollagePiece = board.get_piece(&"dad")
	var touched: Array = []
	board.locked_piece_touched.connect(func(piece: CollagePiece) -> void: touched.append(piece.piece_id))
	_check(not board.pick_at(dad.global_position), "爸爸拿不起来")
	_check(touched == [&"dad"], "碰锁定零件发 locked_piece_touched")
	_check(dad.global_position.is_equal_approx(_slot_pos(board, &"dad_fixed")), "爸爸留在原位")


func _test_dress_and_left_lock() -> void:
	_room.start_act(3)
	await _frames(1)
	var board: CollageBoard = _room.get_board()
	_check(not _room.is_mom_grey(), "第五幕开场还是红衣")
	var ratchet: RatchetWall = _room.get_node("RatchetWall") as RatchetWall
	_check(ratchet.armed, "第五幕起棘轮墙武装")
	var slot: CollageSlot = _drag(board, CollageWhitebox.DRESS_ID, _player.global_position + Vector2(0, -60))
	await _frames(1)
	_check(slot != null and slot.slot_id == &"on_mom", "灰衣拖到人物身上吸附")
	_check(_room.is_mom_grey(), "换成灰衣 + 怀孕")
	_check(not board.get_piece(CollageWhitebox.DRESS_ID).visible, "衣服零件穿上后隐藏")
	_check(_room.is_playing(), "唯一一块摆好即开演")

	_player.global_position.x = 600.0
	await _frames(3)
	ratchet.reset_progress()
	await _frames(2)
	var start_x: float = _player.global_position.x
	Input.action_press(&"move_left")
	await _frames(30)
	_check(_player.global_position.x >= start_x - 4.0, "按左走不回去（%.1f → %.1f）" % [start_x, _player.global_position.x])
	_check(ratchet.get_attempt_count() == 1 and _room.is_hint_shown(), "第一次按左 → 出回头提示")
	var hint: Label = _room.get_node("Hud/Hint") as Label
	_check(hint.text == CollageWhitebox.BACKTRACK_HINT, "提示文案是「戏文里，没有回头这一折。」")
	Input.action_release(&"move_left")
	await _frames(2)
	Input.action_press(&"move_left")
	await _frames(2)
	Input.action_release(&"move_left")
	_check(ratchet.get_attempt_count() == 2, "再按左计第二次（以后接幕后的手）")

	Input.action_press(&"move_right")
	await _frames(20)
	Input.action_release(&"move_right")
	_check(_player.global_position.x > start_x + 10.0, "往右照常能走")


func _test_windows() -> void:
	_room.start_act(4)
	await _frames(1)
	var board: CollageBoard = _room.get_board()
	_check(_room.is_mom_grey(), "第六幕人物仍是灰衣")
	_check(_room.get_frame_depth() == 0, "第六幕放窗前 0 层框")
	var slot: CollageSlot = _drag(board, CollageWhitebox.WINDOW_ID, _slot_pos(board, &"window_slot") + Vector2(80, 40))
	await _frames(1)
	_check(slot != null and _room.get_frame_depth() == 1 and _room.is_playing(), "放下窗 → 多一层框并开演")
	_room.start_act(5)
	await _frames(1)
	_check(_room.get_frame_depth() == 1, "第七幕带着上一幕的窗开场")
	_drag(_room.get_board(), CollageWhitebox.WINDOW_ID, _slot_pos(_room.get_board(), &"window_slot"))
	_check(_room.get_frame_depth() == 2, "第七幕再加一层")


func _test_empty_final_act() -> void:
	_room.start_act(6)
	await _frames(2)
	var board: CollageBoard = _room.get_board()
	_check(board.is_finished() and not board.is_active(), "终幕素材栏为空，不进摆放")
	_check((board.get_node("Tray") as Node2D).position == board.tray_hidden_position, "终幕素材栏不升起")
	_check(_room.is_playing(), "终幕直接开演")
	_player.global_position.x = _room.exit_x + 20.0
	await _frames(3)
	_check(_room.get_act_index() == 6, "终幕没有出口")
