extends Node2D
## 家丁 boss 骨骼试看房（不进正式关卡）。boss 从右往左爬，爬出左边就回到右边。
## 手动：Shift 神之力（看变慢），E 开关自动睁闭眼（关掉 = 都睁着），空格暂停 / 继续。

const FLOOR_Y: float = 560.0
const WRAP_LEFT: float = -500.0
const WRAP_RIGHT: float = 1700.0

@onready var _boss: Node2D = $JiadingBoss


func _process(_delta: float) -> void:
	if _boss.position.x < WRAP_LEFT:
		_boss.position.x = WRAP_RIGHT


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact"):
		_boss.blink_enabled = not _boss.blink_enabled
	elif event.is_action_pressed(&"jump"):
		_boss.playing = not _boss.playing
	elif event.is_action_pressed(&"slow_time"):
		WorldTimeManager.request_slow_time()
