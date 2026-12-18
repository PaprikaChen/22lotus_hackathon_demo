extends ColorRect
## 河段薄雾的表现。神之力下淡去一些，给渡河路线留出对比。

@onready var _mist_material: ShaderMaterial = material as ShaderMaterial
var _fade: Tween


func _ready() -> void:
	WorldTimeManager.slow_time_started.connect(_fade_for_dream.bind(true))
	WorldTimeManager.slow_time_ended.connect(_fade_for_dream.bind(false))
	_mist_material.set_shader_parameter(&"dream_visibility",
		0.32 if WorldTimeManager.is_slow_time_active() else 1.0)


func _fade_for_dream(active: bool) -> void:
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_mist_material, "shader_parameter/dream_visibility",
		0.32 if active else 1.0, 0.3)
