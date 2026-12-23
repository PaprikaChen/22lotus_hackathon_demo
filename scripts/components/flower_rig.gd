class_name FlowerRig
extends Sprite2D
## 药圃和桥前的浮游花用同一条风曲线，按真实时间摆动，只负责表现。

const WIND := preload("res://assets/shaders/flower_wind.gdshader")

@export_range(0.0, 60.0, 1.0, "suffix:px") var tip_sway: float = 34.0
@export_range(0.1, 4.0, 0.05) var sway_speed: float = 1.15
## 原贴图像素坐标，x 是风的起点，y 以下的花根不动。默认值对应药圃长卷。
@export var wind_origin := Vector2(5600, 920)
@export_range(1.0, 2048.0, 1.0, "suffix:px") var sway_height: float = 820.0

var _wind := ShaderMaterial.new()
var _time: float = 0.0


func _ready() -> void:
	_wind.shader = WIND
	_wind.set_shader_parameter(&"tip_sway", tip_sway)
	_wind.set_shader_parameter(&"wind_origin", wind_origin)
	_wind.set_shader_parameter(&"sway_height", sway_height)
	material = _wind


func _process(delta: float) -> void:
	_time += delta * sway_speed
	_wind.set_shader_parameter(&"phase", _time)
