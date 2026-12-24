extends Node
## 调试工具：录游廊墙影的逐帧画面，用来肉眼核对影子的结构（自动断言看不出脖子错位）。
## 无头模式不渲染，必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/helpers/capture_hallway_shadow.tscn \
##       -- --mode=run --x=420 --dir=move_right --out=C:/tmp/cap
##   Godot --path D:/22lotus res://tests/helpers/capture_hallway_shadow.tscn \
##       -- --mode=kill --out=C:/tmp/cap
##
##   …… -- --mode=fragment --out=C:/tmp/cap
##
## run：把丽娘放到墙前按住方向跑，每 --step 帧存一张（共 --count 张）。
## kill：直接触发匾额终击，按真实时间每 --interval 秒存一张，直到演出结束。
## fragment：跳过追逐，直接走到匾额下捡金光碎片，存画中画、收下时、收下后各一张。
## 帧先存在内存里，演出放完再统一写盘，避免写 PNG 拖慢真实时间轴。

const LEVEL := "res://scenes/levels/hallway_chase.tscn"

var _level: Node
var _args: Dictionary


func _ready() -> void:
	_args = _parse_args()
	StoryFlagManager.clear_flag(&"hallway_chase.ghost_defeated")
	StoryFlagManager.clear_flag(&"hallway_chase.dream_fragment_taken")
	_level = (load(LEVEL) as PackedScene).instantiate()
	# 跳过开场试跳和匾额教学，直接自由跑。
	_level.set(&"jump_tutorial_enabled", false)
	_level.set(&"dream_gap_tutorial_enabled", false)
	add_child(_level)
	for i in 6:
		await get_tree().process_frame
	var body: Node2D = _level.get_node("Player")
	var dialogue := _level.get_node("DialogueBox")
	dialogue.hide_box()
	dialogue.clear_subtitle()
	body.clear_input_locks()
	var out: String = _args.get("out", "user://hallway_shadow")
	DirAccess.make_dir_recursive_absolute(out)
	var shots: Array[Image] = []
	if _args.get("mode", "run") == "kill":
		shots = await _record_kill()
	elif _args.get("mode", "run") == "fragment":
		shots = await _record_fragment(body)
	else:
		shots = await _record_run(body)
	for i in shots.size():
		shots[i].save_png("%s/%s_%03d.png" % [out, _args.get("mode", "run"), i])
	print("[CAPTURE] %d frames -> %s" % [shots.size(), out])
	get_tree().quit(0)


func _record_run(body: Node2D) -> Array[Image]:
	if _args.has("x"):
		var x := float(_args["x"])
		body.global_position = Vector2(x, _level.get_floor_y_at(x) - 2.0)
	var hold := StringName(_args.get("dir", "move_right"))
	Input.action_press(hold)
	var step := int(_args.get("step", "4"))
	var count := int(_args.get("count", "12"))
	var warm := int(_args.get("warm", "20"))
	var shots: Array[Image] = []
	for i in warm + step * count:
		await get_tree().process_frame
		if i >= warm and (i - warm) % step == 0:
			await RenderingServer.frame_post_draw
			shots.append(get_viewport().get_texture().get_image())
			var sprite: AnimatedSprite2D = body.get_node("PlayerVisual/Sprite")
			print("[CAPTURE] x=%.0f y=%.0f %s:%d" % [body.global_position.x,
				body.global_position.y, sprite.animation, sprite.frame])
	Input.action_release(hold)
	return shots


func _record_kill() -> Array[Image]:
	var ghost: Node2D = _level.get_node("Ghost")
	var trap_a: Node = _level.get_node("TrapA")
	ghost.set(&"_state", ghost.GhostState.CHASING)
	ghost.set(&"_hp", 1)
	ghost.show()
	_level._on_trap_ghost_hit(ghost, trap_a)
	var interval := float(_args.get("interval", "0.1"))
	var limit := float(_args.get("seconds", "6.0"))
	var start := Time.get_ticks_msec()
	var next := 0.0
	var shots: Array[Image] = []
	while true:
		await RenderingServer.frame_post_draw
		var t := (Time.get_ticks_msec() - start) / 1000.0
		if t >= next:
			shots.append(get_viewport().get_texture().get_image())
			next += interval
		if t > limit or (t > 1.0 and not _level.is_ghost_hurt_scene_active()):
			break
	return shots


func _record_fragment(body: Node2D) -> Array[Image]:
	var shots: Array[Image] = []
	_level.set(&"_phase", _level.Phase.GHOST_DEAD)
	_level.get_node("Ghost").hide()
	_level._dismiss_traps()
	var exit: Node2D = _level.get_node("Background/DreamExit")
	var frag: Vector2 = _level.get_node("TrapA/PlaqueVisual").get_glow_piece_ground_point()
	exit.place(Vector2(frag.x, _level.get_floor_y_at(frag.x)))
	body.global_position = Vector2(frag.x - 160.0, _level.get_floor_y_at(frag.x - 160.0) - 2.0)
	while not exit.is_armed():
		await get_tree().process_frame
	shots.append(await _grab(0.3))
	body.global_position = Vector2(frag.x, _level.get_floor_y_at(frag.x) - 2.0)
	var view: CanvasLayer = _level.get_node("LastFragmentView")
	while not view.is_open():
		await get_tree().process_frame
	shots.append(await _grab(0.8))
	view.request_collect()
	shots.append(await _grab(0.08))
	shots.append(await _grab(0.8))
	return shots


func _grab(delay: float) -> Image:
	await get_tree().create_timer(delay, true, false, true).timeout
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _parse_args() -> Dictionary:
	var out: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--") or not arg.contains("="):
			continue
		var parts := arg.substr(2).split("=", true, 1)
		out[parts[0]] = parts[1]
	return out
