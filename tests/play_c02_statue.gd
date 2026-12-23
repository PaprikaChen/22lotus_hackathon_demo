extends Node
## 手动试玩：直接跳到 courtyard_02 药圃前（三尊石像左边一点），药圃和石像都还没看过。
## 运行本场景 → 自动切进 c02，把丽娘放到石像左边。往右走到药圃按 E → 字关掉石像睁眼 →
## 继续往前走几步，丽娘自语 → 中间石像亮起 → 走回去按 E，在画中画里用鼠标点眉心 →
## 下巴滑走 → 点纸卷 → 读药圃笔记。

const C02 := "res://scenes/levels/courtyard_02.tscn"
const START_X := 3250.0


func _ready() -> void:
	WorldTimeManager.reset_state()
	for flag: StringName in [&"courtyard_02.herb_note_found", &"courtyard_02.statues_awake",
			&"courtyard_02.statues_noticed", &"courtyard_02.inspected.flower_spot"]:
		StoryFlagManager.clear_flag(flag)
	_jump.call_deferred()


func _jump() -> void:
	# 本节点就是当前场景，换场景时会被释放；挪人交给挂在 root 下的小节点。
	var mover := Mover.new()
	get_tree().root.add_child(mover)
	get_tree().change_scene_to_file(C02)


class Mover extends Node:
	var _frames := 0

	func _process(_delta: float) -> void:
		var scene := get_tree().current_scene
		if scene == null or scene.scene_file_path != C02:
			return
		_frames += 1
		if _frames < 3:
			return
		var p := scene.get_node_or_null(^"Player") as Node2D
		if p != null:
			p.global_position = Vector2(START_X, 559.0)
		print("[play_c02_statue] 已放到药圃左边")
		queue_free()
