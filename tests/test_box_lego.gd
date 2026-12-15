extends Node2D
## 拼箱子 · 乐高式原型的冒烟测试（`[TEST:box_lego]` 行）。
##
## 覆盖：开场三块散放、都转错了方向 → 拿起跟随、悬空 → 盖子先放到位不吸附、冒“没处搭” →
## 右侧板方向不对放到位不吸附 → 转正后大致放近就吸附、卡入动画后装上 → 装好的不能再拿 →
## 左侧板离太远不吸附、靠近吸附 → 盖子吸附锁死 → 只发一次 `assembled`、界面收起 →
## 鼠标拖到很远也不出拼装区、Esc 放回原处、auto_solve。
##
## headless 自动跑并退出（退出码 = 失败数）。

const BoxLegoUI := preload("res://scripts/ui/box_lego_ui.gd")

var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	var ui: CanvasLayer = BoxLegoUI.new()
	ui.finish_hold = 0.2
	ui.allow_flip = false
	add_child(ui)
	var done: Array[int] = [0]
	ui.assembled.connect(func() -> void: done[0] += 1)
	ui.open()
	await _wait_frames(3)
	var pz: Node3D = ui.get_puzzle()
	_check(ui.is_open() and pz != null, "界面打开、3D 世界建好")
	var all_wrong := true
	for id: StringName in [&"left", &"right", &"lid"]:
		all_wrong = all_wrong and pz.get_piece_state(id) == 0 and not pz.get_piece_basis(id).is_equal_approx(Basis())
	_check(all_wrong, "开场三块散放、都转错了方向")

	# 盖子先来：方向转对、放到位，但两边没立，不吸附
	_check(pz.pick(&"lid") and pz.get_held() == &"lid", "左键拿起盖子")
	pz.rotate_held(2)
	pz.hover_at(pz.target_center(&"lid"))
	_check(not pz.is_snap_ready(), "两边没立：盖子不吸附、没有轮廓")
	_check(pz.place() == "placed" and pz.get_piece_state(&"lid") == 0, "放下：落在原地，不罚")
	_check(ui.get_thought_text() == ui.thought_unsupported, "冒“没处搭”的心声")
	pz.pick(&"lid")
	pz.hover_at(Vector2i(-12, 20))
	pz.place()

	# 两块侧板长得一样：左侧板拿到右边的装配位上，怎么转都吸不上
	pz.pick(&"left")
	var any_snap := false
	for i in 4:
		pz.rotate_held(1)
		pz.hover_at(pz.target_center(&"right"))
		any_snap = any_snap or pz.is_snap_ready()
	_check(not any_snap, "左侧板放到右边：四个方向都不吸附")
	pz.cancel()

	# 右侧板：方向不对不吸附；转正后大致放近就吸附
	pz.pick(&"right")
	pz.hover_at(pz.target_center(&"right"))
	_check(not pz.is_snap_ready(), "右侧板方向不对：不吸附")
	pz.rotate_held(2)
	pz.hover_at(pz.target_center(&"right") + Vector2i(2, -2))
	_check(pz.is_snap_ready(), "转正、差两格：出现吸附轮廓")
	_check(pz.place() == "snapped", "松手：吸附")
	_check(await _until(func() -> bool: return pz.get_piece_state(&"right") == 1, 120), "卡入动画后装上")
	_check(not pz.pick(&"right"), "装好的木块不能再拿")

	# 左侧板：离太远不吸附，靠近吸附
	pz.pick(&"left")
	pz.rotate_held(-1)
	pz.hover_at(pz.target_center(&"left") + Vector2i(0, 9))
	_check(not pz.is_snap_ready(), "离装配位太远：不吸附")
	pz.hover_at(pz.target_center(&"left") + Vector2i(-1, 3))
	_check(pz.is_snap_ready() and pz.place() == "snapped", "靠近：吸附")
	_check(await _until(func() -> bool: return pz.get_piece_state(&"left") == 1, 120), "左侧板装上")

	# 盖子
	pz.pick(&"lid")
	pz.hover_at(pz.target_center(&"lid") + Vector2i(3, 0))
	_check(pz.is_snap_ready() and pz.place() == "snapped", "盖子吸附")
	_check(await _until(func() -> bool: return pz.is_complete(), 120), "三块装齐")
	_check(ui.get_thought_text() == "", "装齐后不再冒山鸟那句心声")
	_check(await _until(func() -> bool: return done[0] > 0, 600), "发 assembled")
	await _wait_frames(30)
	_check(done[0] == 1 and not ui.is_open(), "assembled 只发一次、界面收起")

	# 重开：拖到很远不出界、Esc 放回、auto_solve
	ui.open()
	await _wait_frames(3)
	pz = ui.get_puzzle()
	var home: Vector3i = pz.get_offset(&"left")
	pz.pick(&"left")
	pz.hover_at(Vector2i(500, -500))
	var b: Array = pz._bbox(pz._cells_at(&"left", pz.get_piece_basis(&"left"), pz.get_offset(&"left")))
	_check(pz._in_bounds([b[0], b[1]]), "鼠标拖到很远：木块停在拼装区边上")
	pz.cancel()
	_check(pz.get_offset(&"left") == home and pz.get_held() == &"", "Esc：放回原处")
	# 按键示意图：拿着时亮；简单版不画 W / S
	pz.pick(&"right")
	await _wait_frames(2)
	var legend: Control = ui.get_key_legend()
	_check(legend != null and legend.enabled and not legend.flip_enabled, "拿着木块：按键示意图亮起，简单版没有翻面")
	var b1: Basis = pz.get_piece_basis(&"right")
	_press(KEY_D)
	_check(not pz.get_piece_basis(&"right").is_equal_approx(b1), "按 D：转一档")
	var b2: Basis = pz.get_piece_basis(&"right")
	_press(KEY_S)
	_check(pz.get_piece_basis(&"right").is_equal_approx(b2), "简单版按 S：不翻面")
	pz.cancel()
	await _wait_frames(2)
	_check(not legend.enabled, "手里没东西：示意图变暗")
	pz.auto_solve()
	_check(pz.is_complete(), "auto_solve 能装齐")
	await _wait_frames(240)

	# 翻面版：开局躺着 / 倒着，只转竖轴摆不正，加上翻面才行
	var ui2: CanvasLayer = BoxLegoUI.new()
	ui2.finish_hold = 0.2
	add_child(ui2)
	ui2.open()
	await _wait_frames(3)
	var pf: Node3D = ui2.get_puzzle()
	pf.pick(&"left")
	var bw: Basis = pf.get_piece_basis(&"left")
	_press(KEY_W)
	_check(not pf.get_piece_basis(&"left").is_equal_approx(bw), "翻面版：按 W 翻一面")
	pf.cancel()
	var all_need_flip := true
	for id: StringName in [&"left", &"right", &"lid"]:
		pf.pick(id)
		var yaw_only := false
		for i in 4:
			pf.rotate_held(1)
			yaw_only = yaw_only or pf._snap_shift(id) != null
		pf.cancel()
		all_need_flip = all_need_flip and not yaw_only
	_check(all_need_flip, "翻面版：三块都得翻面才摆得正")
	for id: StringName in [&"right", &"left", &"lid"]:
		pf.pick(id)
		var found := _search_orientation(pf, id)
		pf.hover_at(pf.target_center(id))
		_check(found and pf.is_snap_ready() and pf.place() == "snapped", "翻面版：%s 转 + 翻后吸附" % id)
		await _until(func() -> bool: return pf.get_piece_state(id) == 1, 120)
	_check(await _until(func() -> bool: return pf.is_complete(), 120), "翻面版：三块装齐")

	print("[TEST:box_lego] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


## 竖轴转 + 翻面组合着试，直到形状和装配位吻合（最多 64 种组合，覆盖全部 24 种朝向）。
func _search_orientation(pz: Node3D, id: StringName) -> bool:
	for a in 4:
		for b in 4:
			for c in 4:
				if pz._snap_shift(id) != null:
					return true
				pz.rotate_held(1)
			pz.flip_held(1)
		pz.rotate_held(1)
		pz.flip_held(1)
		pz.rotate_held(1)
	return pz._snap_shift(id) != null


func _press(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func _wait_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		_pass_count += 1
		print("[TEST:box_lego] PASS  %s" % label)
	else:
		_fail_count += 1
		print("[TEST:box_lego] FAIL  %s" % label)
