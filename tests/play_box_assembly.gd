extends Node2D
## 手动试玩：直接打开 3D 拼箱。拼完 1.5 秒后重开一局，Esc 退出。

const BoxAssemblyUI := preload("res://scripts/ui/box_assembly_ui.gd")

var _ui: CanvasLayer


func _ready() -> void:
	_ui = BoxAssemblyUI.new()
	add_child(_ui)
	_ui.assembled.connect(_on_assembled)
	_ui.open()


func _on_assembled() -> void:
	print("[play_box] 拼好了")
	await get_tree().create_timer(1.5).timeout
	_ui.open()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and key.physical_keycode == KEY_ESCAPE:
		get_tree().quit()
