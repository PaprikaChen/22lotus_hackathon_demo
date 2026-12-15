extends Node2D
## courtyard_03 3D 拼箱子（榫卯，固定镜头 + 选中拖动版）的冒烟测试（`[TEST:box_assembly]` 行）。
##
## 覆盖：开场散放、都不在位 → 盖子先装搭不住 → 右侧板倒着往下插撞上（撞点有格子）→
## 翻正后悬在榫眼上方松手，落进去装上 → 左侧板从上面 / 后面装撞上，第三次冒心声 → 从前面滑进装上 →
## 盖子转反了撞上 → 转正锁死 → 装齐后发 `assembled`、界面收起 → 重开后拖动挡住、转动、auto_solve。
##
## headless 自动跑并退出（退出码 = 失败数）。

const BoxAssemblyUI := preload("res://scripts/ui/box_assembly_ui.gd")
const FLIP_X := Basis(Vector3(1, 0, 0), PI)

var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	var ui: CanvasLayer = BoxAssemblyUI.new()
	ui.finish_hold = 0.2
	add_child(ui)
	var done: Array[bool] = [false]
	ui.assembled.connect(func() -> void: done[0] = true)
	ui.open()
	await _wait_frames(3)
	var pz: Node3D = ui.get_puzzle()
	_check(ui.is_open() and pz != null, "界面打开、3D 世界建好")
	var none_seated := true
	for id: StringName in [&"left", &"right", &"lid"]:
		none_seated = none_seated and pz.get_piece_state(id) == 0 and not pz.get_piece_basis(id).is_equal_approx(Basis())
	_check(none_seated, "开场三块都散放在桌上、都歪着")

	# 盖子先装：两边都没立，搭不住
	_check(pz.select(&"lid"), "选中盖子")
	pz.debug_place(&"lid", Basis(), Vector3i(0, 12, 0))
	_move_until_done(pz, Vector3i.DOWN, 12)
	_check(pz.get_offset(&"lid") == Vector3i.ZERO and pz.get_piece_state(&"lid") == 0,
		"盖子落到位但没装上")
	_check(ui.get_thought_text() == ui.thought_unsupported, "冒“没处搭”的心声")
	pz.release()
	_check(pz.get_piece_state(&"lid") == 0, "松手：盖子还是散的")
	pz.select(&"lid")
	pz.debug_place(&"lid", Basis(), Vector3i(18, 0, 0))
	pz.release()

	# 右侧板倒着往下插
	var hits: Array = []
	pz.clashed.connect(func(_id: StringName, cells: Array) -> void: hits.append_array(cells))
	pz.select(&"right")
	pz.debug_place(&"right", FLIP_X, Vector3i(0, 12, 0))
	_check(_move_until_done(pz, Vector3i.DOWN, 20) == "clash" and not hits.is_empty(),
		"倒着往下插：撞上，撞点有格子")
	# 翻正，悬在榫眼正上方，松手落进去
	pz.debug_place(&"right", Basis(), Vector3i(0, 5, 0))
	pz.release()
	_check(pz.get_piece_state(&"right") == 1, "翻正后悬在上方松手：落进榫眼装上")

	# 左侧板：燕尾榫不能从上面、后面装
	pz.select(&"left")
	pz.debug_place(&"left", Basis(), Vector3i(0, 12, 0))
	_check(_move_until_done(pz, Vector3i.DOWN, 20) == "clash", "燕尾榫从上面往下装：撞上")
	pz.debug_place(&"left", Basis(), Vector3i(0, 0, -10))
	_check(_move_until_done(pz, Vector3i(0, 0, 1), 20) == "clash", "从后面装：撞上后板")
	_check(ui.get_thought_text() == ui.thought_clash, "撞到第三次冒“换个方向”的心声")
	pz.debug_place(&"left", Basis(), Vector3i(0, 0, 14))
	_check(_move_until_done(pz, Vector3i(0, 0, -1), 20) == "seated", "从前面滑进燕尾槽：装上")
	_check(pz.get_selected() == &"", "装上后自动取消选中")

	# 盖子：转反了短榫对不上侧板的卯眼
	pz.select(&"lid")
	pz.debug_place(&"lid", Basis(Vector3.UP, PI), Vector3i(0, 12, 0))
	_check(_move_until_done(pz, Vector3i.DOWN, 20) == "clash", "盖子转反了往下盖：撞上侧板")
	pz.debug_place(&"lid", Basis(), Vector3i(0, 12, 0))
	_check(_move_until_done(pz, Vector3i.DOWN, 20) == "seated", "盖子转正盖下去：锁死")
	_check(pz.is_complete(), "三块装齐")
	_check(ui.get_thought_text() == ui.thought_complete, "装齐后冒山鸟那句心声")
	_check(await _until(func() -> bool: return done[0], 600), "锁死演出后发 assembled")
	_check(not ui.is_open() and not ui.visible, "界面收起")

	# 重开：拖动挡住、转动、auto_solve
	ui.open()
	await _wait_frames(3)
	pz = ui.get_puzzle()
	pz.select(&"right")
	var start: Vector3i = pz.get_offset(&"right")
	var r: String = pz.slide_toward(start + Vector3i(30, 0, 0))
	_check(r == "clash" and pz.get_offset(&"right").x > start.x, "往箱子那边拖：走几格后撞上底板停住")
	pz.select(&"left")
	var b0: Basis = pz.get_piece_basis(&"left")
	_check(pz.rotate_selected(Vector3i.UP, 1) and not pz.get_piece_basis(&"left").is_equal_approx(b0),
		"选中后转动：只转这一块")
	await _wait_frames(2)
	var ball: Control = ui.get_rotate_ball()
	_check(ball != null and ball.enabled, "选中木块时旋转球亮起")
	var b1: Basis = pz.get_piece_basis(&"left")
	ball.stepped.emit(true, 1)
	_check(not pz.get_piece_basis(&"left").is_equal_approx(b1), "点旋转球的箭头：转 90°")
	var b2: Basis = pz.get_piece_basis(&"left")
	ball.released.emit(false, (PI * 0.5) / ui.ROTATE_RADIANS_PER_PIXEL)
	_check(not pz.get_piece_basis(&"left").is_equal_approx(b2), "在球上拖够 90° 松手：吸附转动")
	pz.release()
	await _wait_frames(2)
	_check(not ball.enabled, "没选中木块时旋转球变暗")
	pz.auto_solve()
	_check(pz.is_complete(), "auto_solve 能装齐")

	print("[TEST:box_assembly] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _move_until_done(pz: Node3D, dir: Vector3i, max_steps: int) -> String:
	var last := "idle"
	for i in max_steps:
		last = pz.move_selected(dir)
		if last != "moved":
			return last
	return last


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
		print("[TEST:box_assembly] PASS  %s" % label)
	else:
		_fail_count += 1
		print("[TEST:box_assembly] FAIL  %s" % label)
