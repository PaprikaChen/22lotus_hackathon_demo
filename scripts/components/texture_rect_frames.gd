extends TextureRect
## UI 里的环境动效：在几张整幅贴图间按固定帧率切换（菜单背景的烟雾等）。
## 和 strip_animation.gd 同一套规则，只是用在 Control 布局里（跟着
## TextureRect 的拉伸方式走，和底图对齐）。纯表现，不参与交互。
## 不挂全局类名：新 class_name 对 headless 运行不可见（见 AGENTS.md）。

@export var frames: Array[Texture2D] = []
@export_range(0.1, 30.0, 0.05, "suffix:fps") var fps: float = 1.0
## 来回播：1 2 3 2 1 2 3…，而不是 1 2 3 1 2 3。
@export var ping_pong: bool = false

var _elapsed: float = 0.0


func _ready() -> void:
	if not frames.is_empty():
		texture = frames[0]


func _process(delta: float) -> void:
	var count: int = frames.size()
	if count <= 1:
		return
	_elapsed += delta * fps
	var step: int = int(_elapsed)
	var index: int
	if ping_pong:
		var period: int = 2 * (count - 1)
		var k: int = step % period
		index = k if k < count else period - k
	else:
		index = step % count
	if texture != frames[index]:
		texture = frames[index]
