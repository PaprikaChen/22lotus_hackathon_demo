extends Node2D
## 三重旋锁的**肉眼检查**房：开局就把锁界面打开，用来看背板亮格、层次、
## 居中和大小（断言判断不了这些）。逻辑回归在 tests/test_courtyard_01.gd。
##
##   Godot --path D:/22lotus --resolution 1616x1008 \
##       res://tests/helpers/capture_scene.tscn \
##       -- --scene=res://tests/test_rotary_lock_view.tscn --out=user://lock.png

const LOCK_SCENE := "res://scenes/ui/rotary_lock.tscn"


func _ready() -> void:
	var lock := (load(LOCK_SCENE) as PackedScene).instantiate() as RotaryLockUI
	add_child(lock)
	# 走真正的拖拽路径，背板才会亮：瓶 4 格已落位，花正转到 3 格半。
	# 命令行加 `--settled` 看三层都落位、亮光退掉之后的样子（配 --frames=120）。
	lock.open()
	# `--play`：不摆样子，从起点开始给人上手试；开锁或收手后自动重新打开。
	if OS.get_cmdline_user_args().has("--play"):
		lock.closed.connect(func() -> void:
			await get_tree().create_timer(0.8).timeout
			lock.set_solved(false)
			lock.open())
		return
	_drag(lock, Vector2(20, 0), 4.0)
	if OS.get_cmdline_user_args().has("--settled"):
		await get_tree().create_timer(0.2).timeout
		_drag(lock, Vector2(300, 0), 5.0)
		await get_tree().create_timer(0.2).timeout
		_drag(lock, Vector2(160, 0), 2.0)
	else:
		# 等窗口焦点稳定再拖：失焦会取消拖拽。
		await get_tree().create_timer(0.6).timeout
		_drag(lock, Vector2(300, 0), 3.45, false)


func _drag(lock: RotaryLockUI, from: Vector2, cells: float, release: bool = true) -> void:
	var center := lock.get_node(lock.lock_center_path) as Control
	var arm := from * center.scale
	lock._try_begin_drag(center.global_position + arm)
	for i in range(1, 25):
		var angle := -deg_to_rad(InnerGateLockConfig.DETENT_DEGREES * cells * i / 24.0)
		lock._dragging_ring.update_drag(center.global_position + arm.rotated(angle))
	if release:
		lock._end_drag(false)
