class_name ScreenShake
extends Node
## 相机震屏组件：挂在 Camera2D 下，shake() 即用。
##
## 只写父相机的 `offset`，不碰 position——与关卡脚本的相机跟随/贴边钳制
## 互不打架（跟随逻辑写 position，这里写 offset，两者天然叠加）。
## 用**真实 delta**衰减：震屏是 UI 级反馈，不吃 DreamGap 减速。
## 同时来多次 shake 取较强者（strength 与剩余时长都取 max），不做叠加队列。

## 衰减曲线指数：1 = 线性收敛，越大结尾收得越快。
@export_range(0.5, 4.0, 0.1) var falloff: float = 1.6

var _strength: float = 0.0
var _duration: float = 0.0
var _time_left: float = 0.0

@onready var _camera: Camera2D = get_parent() as Camera2D


func _ready() -> void:
	set_process(false)


## 请求一次震屏。strength_px 为最大偏移像素，duration 为总时长（秒）。
func shake(strength_px: float, duration: float) -> void:
	if _camera == null or strength_px <= 0.0 or duration <= 0.0:
		return
	_strength = maxf(_strength, strength_px)
	_duration = maxf(_duration, duration)
	_time_left = maxf(_time_left, duration)
	set_process(true)


func _process(delta: float) -> void:
	_time_left -= delta
	if _time_left <= 0.0:
		stop()
		return
	var t := _time_left / maxf(_duration, 0.001)
	var amp := _strength * pow(t, falloff)
	_camera.offset = Vector2(
		randf_range(-amp, amp), randf_range(-amp, amp))


## 立即停止并归零偏移。
func stop() -> void:
	_strength = 0.0
	_duration = 0.0
	_time_left = 0.0
	if _camera != null:
		_camera.offset = Vector2.ZERO
	set_process(false)
