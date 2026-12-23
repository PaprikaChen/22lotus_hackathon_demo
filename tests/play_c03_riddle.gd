extends Node
## 手动试玩：直接跳到 courtyard_03 灯谜前（三则都没解、没借火、香炉回忆没看）。
## 运行本场景 → 自动切进 c03，丽娘站在灯下，按 E 看灯笼。
## 解完可以接着往左走：墓前借火（x5425）→ 香炉（x4435）。没有活动存档位，不写存档。

const C03 := "res://scenes/levels/courtyard_03.tscn"
const START_X := 6960.0


func _ready() -> void:
	WorldTimeManager.reset_state()
	for flag: StringName in [&"courtyard_03.riddle_1_solved", &"courtyard_03.riddle_2_solved",
			&"courtyard_03.riddle_3_solved", &"courtyard_03.lanterns_changed",
			&"courtyard_03.fire_borrowed", &"courtyard_03.incense_memory_finished",
			&"courtyard_03.incense_memory_return_pending"]:
		StoryFlagManager.clear_flag(flag)
	_jump.call_deferred()


func _jump() -> void:
	# 本节点就是当前场景，换场景时会被释放；挪人交给挂在 root 下的小节点。
	get_tree().root.add_child(Mover.new())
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
		print("[play_c03_riddle] 已放到灯谜前")
		queue_free()
