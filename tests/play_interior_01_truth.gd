extends Node
## 手动试玩：直接跳到主屋后半段（铜镜、架子、药碗都看过了，第四块木头已经在梦奁里）。
## 运行本场景 → 自动切进 interior_01，把丽娘放到屏风画像左边一点。
## 往右：看画像（E）→ 看信（E）→ 木头醒来 → Tab → 箱子来历 → 娘的独白 → 坠墙真相 → 灵堂 → 香炉 →
## 真的切到皮影戏关。
## 加 `-- --awake`：信和画像也算看过，进去站在架子旁边，木头马上就醒，直接按 Tab。
## 加 `-- --hall`：黑着快进过坠墙那段，直接看灵堂；看完回到屋里，木头是醒着的，想从头看就按 Tab。
## 没有选存档位，所以不会写进真实存档。

const LEVEL := "res://scenes/levels/interior_01.tscn"
const START_X := 3250.0
const AWAKE_X := 4780.0
const TRUNK := &"travel_trunk_fragment"


func _ready() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.reset()
	for flag: StringName in [&"interior_01.mirror_glint_seen", &"interior_01.mirror_memory_seen",
			&"interior_01.shelf_puzzle_solved", &"interior_01.medicine_memory_seen"]:
		StoryFlagManager.set_flag(flag)
	if _is_awake():
		StoryFlagManager.set_flag(&"interior_01.portrait_seen")
		StoryFlagManager.set_flag(&"interior_01.letter_read")
	MemoryManager.reset()
	MemoryManager.unlock_memory(TRUNK)
	for i in 3:
		MemoryManager.advance_memory(TRUNK)
	_jump.call_deferred()


static func _is_awake() -> bool:
	return OS.get_cmdline_user_args().has("--awake") or _is_hall()


static func _is_hall() -> bool:
	return OS.get_cmdline_user_args().has("--hall")


func _jump() -> void:
	# 本节点就是当前场景，换场景时会被释放；挪人交给挂在 root 下的小节点。
	var mover := Mover.new()
	mover.start_x = AWAKE_X if _is_awake() else START_X
	mover.to_hall = _is_hall()
	get_tree().root.add_child(mover)
	get_tree().change_scene_to_file(LEVEL)


class Mover extends Node:
	var start_x := START_X
	var to_hall := false
	var _frames := 0

	func _process(_delta: float) -> void:
		var scene := get_tree().current_scene
		if scene == null or scene.scene_file_path != LEVEL:
			return
		_frames += 1
		if _frames < 3:
			return
		var player := scene.get_node_or_null(^"Player") as Node2D
		if player != null:
			player.global_position.x = start_x
		print("[play_interior_01_truth] 已放好，木头阶段 %d，存档位 %d" % [
			MemoryManager.get_current_stage(TRUNK), SaveManager.current_slot])
		set_process(false)
		if to_hall:
			await _skip_to_hall(scene.get_node(^"Cutscenes/WallTruth"))
		queue_free()

	func _skip_to_hall(truth: Node) -> void:
		var cover := CanvasLayer.new()
		cover.layer = 94
		var black := ColorRect.new()
		black.color = Color.BLACK
		black.set_anchors_preset(Control.PRESET_FULL_RECT)
		cover.add_child(black)
		add_child(cover)
		AudioServer.set_bus_mute(0, true)
		var speed: float = truth.get(&"playback_speed")
		truth.set(&"playback_speed", 30.0)
		truth.call(&"play")
		while truth.get(&"_dim") == null:  # 压暗层是灵堂才有的
			await get_tree().process_frame
		truth.set(&"playback_speed", speed)
		var coins := (truth.get(&"_stage") as Node).get_node_or_null(^"PaperCoins")
		if coins != null:
			coins.set(&"speed_scale", speed)
		AudioServer.set_bus_mute(0, false)
