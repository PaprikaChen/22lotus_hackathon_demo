extends Node
## Interior_02 十幕皮影戏自动回归；输出 `[TEST:interior_02] PASS/FAIL`。
## 关卡已换成拼贴版（ShadowPlayCollageLevel）：每幕先摆皮影再开演，这里用
## `_finish_placement()` 把每幕摆完，只验舞台本身；摆放 / 幕后的细节归
## `test_shadow_play_collage`。
##
## 覆盖自动出口、十幕资源映射、旧幕引用清理、层级、人物切换、dad、boat、
## 禁用额外能力，以及第十幕居中锁定。

const LEVEL_PATH: String = "res://scenes/levels/interior_02.tscn"

var _pass_count: int = 0
var _fail_count: int = 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
		print("[TEST:interior_02] PASS  %s" % label)
	else:
		_fail_count += 1
		print("[TEST:interior_02] FAIL  %s" % label)


## 把当前幕素材栏里的皮影全摆上台：能吸附的拖到落点，其余放在台上空处；
## 多块的幕再点"开演"印。
func _finish_placement(level: Node) -> void:
	var board: CollageBoard = level.call("get_board") as CollageBoard
	if board == null or board.is_finished():
		return
	var x: float = 300.0
	for piece: CollagePiece in board.get_pieces():
		if piece.is_placed():
			continue
		var target: Vector2 = Vector2(x, 300.0)
		x += 160.0
		for child: Node in board.get_children():
			var slot: CollageSlot = child as CollageSlot
			if slot != null and slot.can_accept(piece):
				target = slot.position
				break
		var grab: Vector2 = _grab_point(piece)
		if board.pick_at(grab):
			board.drag_to(board.to_global(target) - (piece.global_position - grab))
			board.release()
	if board.is_ready_to_finish():
		level.call("press_start_seal")
	for _frame: int in 4:
		await get_tree().physics_frame


func _grab_point(piece: CollagePiece) -> Vector2:
	for gy: int in range(1, 20):
		for gx: int in range(1, 20):
			var point: Vector2 = piece.to_global(-piece.hit_size * 0.5 + piece.hit_size * Vector2(gx, gy) / 20.0)
			if piece.contains_global_point(point):
				return point
	return piece.global_position


## 清单里第 number 幕的固定布景路径。
func _scenery_paths(number: int) -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ShadowPlayConfig.MANIFEST_PATH))
	var acts: Dictionary = (parsed as Dictionary).get("acts", {}) if parsed is Dictionary else {}
	return (acts.get(str(number), {}) as Dictionary).get("layers", []).map(
		func(entry: Dictionary) -> String: return String(entry["path"]))


## 第 2 幕：一路走上桥再下坡，脚始终贴着 PSD 动线、不被卡住也不悬空。
func _check_slope(level: Interior02Level, player: Player, data: Dictionary) -> void:
	var start: Vector2 = player.global_position
	var top_y: float = start.y
	var worst: float = 0.0
	Input.action_press("move_right")
	for _frame: int in 480:
		await get_tree().physics_frame
		if player.global_position.x > 1200.0:
			break
		top_y = minf(top_y, player.global_position.y)
		worst = maxf(worst, absf(player.global_position.y - level._get_ground_y(data, player.global_position.x)))
	Input.action_release("move_right")
	_check(player.global_position.x > 1200.0, "第 2 幕能走过整座桥（到 x=%.0f）" % player.global_position.x)
	_check(start.y - top_y > 80.0 and worst < 6.0,
		"第 2 幕上坡 %.0f 像素、脚贴着坡面（最大偏差 %.1f）" % [start.y - top_y, worst])


func _run_self_test() -> void:
	print("[TEST:interior_02] --- start ---")
	var packed: PackedScene = load(LEVEL_PATH) as PackedScene
	var level: Interior02Level = packed.instantiate() as Interior02Level
	level.fade_duration = 0.0
	level.set("board_timing_scale", 0.0)
	add_child(level)
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _finish_placement(level)

	var player: Player = level.get_node("Player") as Player
	var exit_trigger: Area2D = level.get_node("ExitTrigger") as Area2D
	var puppet: ShadowPuppetActor = level.get_node("Player/PuppetVisual") as ShadowPuppetActor
	var middle: Sprite2D = level.get_node("StageVisual/Middle") as Sprite2D
	var front: Sprite2D = level.get_node("StageVisual/Front") as Sprite2D
	var boat: Sprite2D = level.get_node("Player/Boat") as Sprite2D
	var dream_gap: Node = level.get_node("Player/DreamGapAbility")
	var detector: Area2D = level.get_node("Player/InteractionDetector") as Area2D
	var caption: Label = level.get_node("CaptionLayer/Caption") as Label
	var finale: Node = level.get_node("FinaleLayer")
	finale.set("title_hold_duration", 0.0)
	finale.set("credit_hold_duration", 0.0)
	finale.set("text_fade_duration", 0.0)
	_check(is_equal_approx(level.finale_delay, 5.0), "第 10 幕停 5 秒后自动出标题")
	level.finale_delay = 1.0
	level.finale_exit_fade = 0.1

	_check(ShadowPlayConfig.get_stage_count() == 10, "集中配置恰好有 10 幕")
	_check(level.get_current_stage_number() == 1, "从第 1 幕开始")
	_check(not player.jump_enabled, "本关禁跳")
	_check(dream_gap.process_mode == Node.PROCESS_MODE_DISABLED, "本关禁用 DreamGap")
	_check(detector.process_mode == Node.PROCESS_MODE_DISABLED and not detector.monitoring,
		"本关禁用交互检测")
	_check(middle.z_index < player.z_index and player.z_index < front.z_index,
		"middle < Player < front")
	_check(boat.z_index < puppet.z_index, "boat 位于 Player 脚下层")
	_check(level.is_boat_visible(), "第 1 幕显示 boat")
	_check(not level.is_dad_visible(), "第 1 幕不显示 dad")
	_check(level.get_player_texture_path().ends_with("mom1.png"), "第 1 幕使用 mom1")
	_check(is_equal_approx(absf((puppet.get_node("Sprite") as Sprite2D).scale.x),
		(level.get_node("StageVisual") as Node2D).scale.x), "妈妈和布景同一比例（= PSD 里的大小）")
	_check(caption.text == "姑娘只身千里，岂不惧乎？" and caption.visible,
		"第 1 幕摆完开演后右上字幕正确")

	# 用真实 Area2D 触发第 1→2 幕，后续再用公共换幕入口快速遍历。
	player.global_position = exit_trigger.global_position
	for _frame: int in 10:
		await get_tree().physics_frame
		if level.get_current_stage_number() == 2:
			break
	while level.is_transitioning():
		await get_tree().process_frame
	await _finish_placement(level)
	_check(level.get_current_stage_number() == 2,
		"进入右侧出口自动且只切到第 2 幕（实际 %d）" % level.get_current_stage_number())
	_check(not level.is_boat_visible(), "离开第 1 幕后 boat 已清理")
	await _check_slope(level, player, ShadowPlayConfig.get_stage(1))

	for target_stage: int in range(2, ShadowPlayConfig.get_stage_count()):
		if level.get_current_stage_number() != target_stage + 1:
			await level.advance_stage()
			await get_tree().process_frame
			await get_tree().physics_frame
			await _finish_placement(level)
		var number: int = level.get_current_stage_number()
		var data: Dictionary = ShadowPlayConfig.get_stage(number - 1)
		var expected_player: String = String(data.get("player_texture", ""))
		var loaded: PackedStringArray = level.get_loaded_stage_texture_paths()
		_check(level.get_player_texture_path() == expected_player,
			"第 %d 幕 Player 素材正确" % number)
		_check(level.is_dad_visible() == (number >= 4 and number <= 7),
			"第 %d 幕 dad 显示规则正确" % number)
		_check(caption.text == String(data.get("caption", "")),
			"第 %d 幕字幕随配置切换" % number)
		if not caption.text.is_empty():
			_check(caption.size.is_equal_approx(data["caption_size"])
				and caption.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y,
				"第 %d 幕字幕框没被撑大、完整在屏幕里（%s）" % [number, caption.get_global_rect()])
		# 第 3 幕全部布景都要玩家摆，所以固定布景可以是空的。
		var scenery: Array = _scenery_paths(number)
		_check((number == 3 or not scenery.is_empty())
			and scenery.all(func(path: String) -> bool: return loaded.has(path)),
			"第 %d 幕固定布景全部加载" % number)
		_check(_scenery_paths(number - 1).all(func(path: String) -> bool:
			return scenery.has(path) or not loaded.has(path)),
			"第 %d 幕不再引用上一幕布景" % number)
		_check(absf(player.global_position.y - level._get_ground_y(data, player.global_position.x)) < 2.0,
			"第 %d 幕妈妈站在地面上" % number)
		if number == 4:
			var dad_actor: Node2D = level.get_node("DadPivot/PuppetVisual") as Node2D
			Input.action_press("move_left")
			for _frame: int in 6:
				await get_tree().physics_frame
			Input.action_release("move_left")
			_check(player.get_facing() < 0 and dad_actor.scale.x > 0.0, "Player 向左转身时 dad 仍朝右")
			_check(absf(dad_actor.rotation) > 0.0001 or absf(dad_actor.position.y) > 0.1,
				"Player 移动时 dad 同步摇晃")
			Input.action_press("move_right")
			for _frame: int in 6:
				await get_tree().physics_frame
			Input.action_release("move_right")
			_check(dad_actor.scale.x > 0.0, "Player 向右转身时 dad 朝右")

	_check(level.get_current_stage_number() == 10, "可连续推进到第 10 幕")
	_check(level.get_player_texture_path().ends_with("mom2_small.png"), "第 10 幕使用 mom2_small")
	var final_data: Dictionary = ShadowPlayConfig.get_stage(9)
	var final_spawn := Vector2(
		float(final_data.get("spawn_x", 0.0)),
		float(final_data.get("ground_y", 0.0)))
	_check(player.global_position.distance_to(final_spawn) < 1.0,
		"第 10 幕出生在画面中央")
	_check(not level.is_exit_enabled(), "第 10 幕没有下一幕出口")
	_check(player.get_input_lock_sources().has(Interior02Level.FINALE_LOCK),
		"第 10 幕用独立来源锁住 Player")
	var final_position: Vector2 = player.global_position
	Input.action_press("move_right")
	for _frame: int in 8:
		await get_tree().physics_frame
	Input.action_release("move_right")
	_check(player.global_position.distance_to(final_position) < 0.1,
		"第 10 幕按移动键也完全不动")

	# 第十幕什么都不按：章节标题 → 三条名单 → 谢谢体验。测试把时长压短。
	_check(not bool(finale.call("is_running")) and not bool(finale.call("is_complete")), "时间没到不出标题")
	for _frame: int in 180:
		if bool(finale.call("is_complete")):
			break
		await get_tree().physics_frame
	_check(bool(finale.call("is_complete")), "第 10 幕不按任何键也会自动放完终幕名单")
	_check(String(finale.call("get_visible_text")) == "谢谢体验！",
		"名单结束后显示“谢谢体验！”")
	var menu_button: Button = finale.call("get_menu_button") as Button
	_check(menu_button != null and menu_button.visible and menu_button.has_focus(), "结束后出现“回到主菜单”按钮")

	# 真的切一次场景：先把关卡变成当前场景，切走时只释放它，测试节点留着看结果。
	remove_child(level)
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	menu_button.pressed.emit()
	for _frame: int in 120:
		await get_tree().physics_frame
		var current: Node = get_tree().current_scene
		if current != null and current.scene_file_path == Interior02Level.MAIN_MENU_PATH:
			break
	_check(get_tree().current_scene != null
		and get_tree().current_scene.scene_file_path == Interior02Level.MAIN_MENU_PATH
		and not is_instance_valid(level) and not get_tree().paused, "点了按钮回到主菜单，关卡已释放")

	print("[TEST:interior_02] --- done: %d passed, %d failed ---"
		% [_pass_count, _fail_count])
	get_tree().quit(_fail_count)
