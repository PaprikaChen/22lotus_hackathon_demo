extends Node
## 手动试玩：直接跳到 courtyard_01 香炉左边（野猫、西墙翻墙已过），香炉还没看过。
## 按 E 看香炉 → 空格 → 香灰里有东西 + 选项 → 翻出来看看 → 纸条。

const C01 := "res://scenes/levels/courtyard_01.tscn"
const START_X := 4300.0


func _ready() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.clear_flag(&"courtyard_01.incense_note_read")
	StoryFlagManager.clear_flag(&"courtyard_01.inspected.incense_burner")
	StoryFlagManager.set_flag(&"courtyard_01.cat_encountered")
	StoryFlagManager.set_flag(&"courtyard_01.wall_attempt_finished")
	StoryFlagManager.set_flag(&"courtyard_01.scare.statue_willow")
	StoryFlagManager.set_flag(&"courtyard_01.window_encountered")
	MemoryManager.reset()
	MemoryManager.unlock_memory(&"travel_trunk_fragment")
	_jump.call_deferred()


func _jump() -> void:
	# 本节点就是当前场景，换场景时会被释放；挪人交给挂在 root 下的小节点。
	var mover := Mover.new()
	get_tree().root.add_child(mover)
	get_tree().change_scene_to_file(C01)


class Mover extends Node:
	var _frames := 0

	func _process(_delta: float) -> void:
		var scene := get_tree().current_scene
		if scene == null or scene.scene_file_path != C01:
			return
		_frames += 1
		if _frames < 3:
			return
		var p := scene.get_node_or_null(^"Player") as Node2D
		if p != null:
			p.global_position.x = START_X
		print("[play_c01_incense] 已放到香炉左边")
		queue_free()
