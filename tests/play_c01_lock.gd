extends Node
## 手动试玩：直接跳到 courtyard_01 尾部旋锁门口（野猫、西墙翻墙已过，木板已收）。
## 试转错提示：第 1 次出念头；第 2 次后关掉锁界面，门口依次发光；第 4 次跳过按钮亮一次。
## 解开会真的切到 courtyard_02，丽娘在那边开头说三句关于锁的话。

const C01 := "res://scenes/levels/courtyard_01.tscn"
const START_X := 8500.0


func _ready() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.clear_flag(InnerGateLockConfig.FLAG_DOOR_UNLOCKED)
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
		print("[play_c01_lock] 已放到旋锁门口")
		queue_free()
