extends CanvasLayer
## 神之力的“线稿世界”滤镜：开神之力时整个世界在 ramp_seconds 内渐渐褪成
## 纸上的墨线（和 DreamAffected 的渐慢同步），收招时 fade_out_seconds 内恢复。
## 放在世界之上、UI 之下（layer 和节点顺序由关卡安排）。不改时间、不碰判定。
##
## 刻意不标 class_name（新全局类名在编辑器扫描前对 headless 不可见）。

const SHADER := preload("res://assets/shaders/dream_line_art.gdshader")

## 和 DreamAffectedComponent.ramp_seconds 保持一致，画面和变慢同步。
@export_range(0.0, 2.0, 0.05) var ramp_seconds: float = 0.6
@export_range(0.0, 2.0, 0.05) var fade_out_seconds: float = 0.25

var _rect: ColorRect = null
var _mat: ShaderMaterial = null
var _amount: float = 0.0
var _active: bool = false
var _started_msec: int = 0


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_rect = ColorRect.new()
	_rect.name = "LineArt"
	_rect.material = _mat
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	WorldTimeManager.slow_time_started.connect(_on_started)
	WorldTimeManager.slow_time_ended.connect(_on_ended)
	_active = WorldTimeManager.is_slow_time_active()
	_apply(1.0 if _active else 0.0)


func get_amount() -> float:
	return _amount


func _process(delta: float) -> void:
	if _active:
		var t := 1.0 if ramp_seconds <= 0.0 \
			else clampf((Time.get_ticks_msec() - _started_msec) / 1000.0 / ramp_seconds, 0.0, 1.0)
		_apply(maxf(_amount, 1.0 - (1.0 - t) * (1.0 - t)))
	elif _amount > 0.0:
		_apply(0.0 if fade_out_seconds <= 0.0 else maxf(0.0, _amount - delta / fade_out_seconds))


func _apply(value: float) -> void:
	_amount = value
	_mat.set_shader_parameter(&"amount", value)
	# 不用时整块隐藏：省一次全屏取样。
	_rect.visible = value > 0.0


func _on_started() -> void:
	_active = true
	_started_msec = Time.get_ticks_msec()


func _on_ended() -> void:
	_active = false
