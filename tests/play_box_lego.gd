extends Node2D
## 手动试玩：乐高式拼箱原型。拼完 1.5 秒后重开一局；关窗口退出（Esc 留给“放回原处”）。

const BoxLegoUI := preload("res://scripts/ui/box_lego_ui.gd")

var _ui: CanvasLayer


func _ready() -> void:
	_ui = BoxLegoUI.new()
	add_child(_ui)
	_ui.assembled.connect(_on_assembled)
	_ui.open()


func _on_assembled() -> void:
	print("[play_box_lego] 拼好了")
	await get_tree().create_timer(1.5).timeout
	_ui.open()
