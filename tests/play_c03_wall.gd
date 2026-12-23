extends Node
## 手动试玩：直接跳到 courtyard_03 回程墙下（香炉回忆已看完、三块碎片已齐、箱子还没拼）。
## 运行本场景 → 自动切进 c03，把丽娘放到墙下左边一点。走到箱子处按 E。
## 拼好、站上去之后会一路演到昏倒，并真的切到 hallway_chase。
## 加 `-- --assembled`：箱子已经拼好，走过去按 E 直接站上去（试站上箱子之后的那段）。

const C03 := "res://scenes/levels/courtyard_03.tscn"
const START_X := 6750.0


func _ready() -> void:
	WorldTimeManager.reset_state()
	for flag: StringName in [&"courtyard_03.box_assembled", &"courtyard_03.wall_attempt_finished",
			&"courtyard_03.incense_memory_return_pending"]:
		StoryFlagManager.clear_flag(flag)
	StoryFlagManager.set_flag(&"courtyard_03.lanterns_changed")
	StoryFlagManager.set_flag(&"courtyard_03.incense_memory_finished")
	MemoryManager.reset()
	MemoryManager.unlock_memory(&"travel_trunk_fragment")
	MemoryManager.advance_memory(&"travel_trunk_fragment")
	MemoryManager.advance_memory(&"travel_trunk_fragment")
	if OS.get_cmdline_user_args().has("--assembled"):
		StoryFlagManager.set_flag(&"courtyard_03.box_assembled")
	_jump.call_deferred()


func _jump() -> void:
	# 本节点就是当前场景，换场景时会被释放；挪人交给挂在 root 下的小节点。
	var mover := Mover.new()
	get_tree().root.add_child(mover)
	get_tree().change_scene_to_file(C03)


class Mover extends Node:
	var _frames := 0

	func _process(_delta: float) -> void:
		var scene := get_tree().current_scene
		if scene == null or scene.scene_file_path != C03:
			return
		_frames += 1
		if _frames < 3:
			return
		var p := scene.get_node_or_null(^"Player") as Node2D
		if p != null:
			p.global_position = Vector2(START_X, 559.0)
		print("[play_c03_wall] 已放到墙下")
		queue_free()
