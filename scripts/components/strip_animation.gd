extends Sprite2D
## 环境动效：横条精灵图（`hframes` 帧横排）按固定帧率循环。纯表现，不参与交互。
##
## 跟着世界时间走（梦隙减速时一起变慢），和关卡里其他会动的东西一致。
## `loop_from_frame` > 0：先从第 0 帧播一遍，之后只在 [loop_from_frame, 末帧]
## 循环（例：香炉烟先升起再循环飘）。
## 不挂全局类名：新 class_name 对 headless 运行不可见（见 AGENTS.md）。

@export_range(0.1, 30.0, 0.1, "suffix:fps") var fps: float = 5.0
@export_range(0, 64) var loop_from_frame: int = 0
@export var playing: bool = true:
	set(value):
		playing = value
		visible = value or not hide_when_stopped
## 停着时隐藏（例：香炉没点时不冒烟）。
@export var hide_when_stopped: bool = false
## 来回播：1 2 3 2 1 2 3…，而不是 1 2 3 1 2 3（摆动类动效用）。
@export var ping_pong: bool = false

var _elapsed: float = 0.0


func _ready() -> void:
	visible = playing or not hide_when_stopped


## 从第 0 帧重新开始播（含 loop_from_frame 之前的起始段）。
func restart() -> void:
	_elapsed = 0.0
	frame = 0
	playing = true


func _process(delta: float) -> void:
	if not playing or hframes <= 1:
		return
	_elapsed += WorldTimeManager.get_scaled_delta(delta) * fps
	var step: int = int(_elapsed)
	var last: int = hframes - 1
	var loop_start: int = clampi(loop_from_frame, 0, last)
	var span: int = last - loop_start + 1
	if step <= last:
		frame = step
	elif ping_pong and span > 1:
		# 末帧之后先往回走：…3 2 1 2 3 2 1…（末帧和首帧不重复停留）
		var period: int = 2 * (span - 1)
		var k: int = (step - last) % period
		frame = last - k if k <= span - 1 else loop_start + (k - (span - 1))
	else:
		frame = loop_start + (step - loop_start) % span
