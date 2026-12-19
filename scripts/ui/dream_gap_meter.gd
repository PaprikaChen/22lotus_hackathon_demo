extends Control
## 绘制 PSD 能量条、条沿粒子和随神之力开启的莲花眼。

const BACK := preload("res://assets/art/ui/dream_gap/frame_back.png")
const FILL := preload("res://assets/art/ui/dream_gap/energy_fill.png")
const FRONT := preload("res://assets/art/ui/dream_gap/frame_front.png")
const LOTUS_SHADER := preload("res://assets/shaders/dream_gap_lotus.gdshader")
## 从 PSD 上框的透明窗取样，归一化到裁好的画布。
const TRACK_LEFT: float = 0.260
const TRACK_RIGHT: float = 0.845
const TRACK_Y: float = 0.50
const TRACK_HEIGHT: float = 0.24
const CHARGE_COLOR := Color(0.78, 0.89, 1.0)
const SPENT_COLOR := Color(1.0, 0.64, 0.74)
const LOTUS_KICK_SECONDS: float = 0.24
const WARNING_COLOR := Color(1.0, 0.66, 0.47)

## 神之力激活且低于此比例时，槽内出现暖色脉冲。0 关闭。
@export_range(0.0, 0.5, 0.01) var low_energy_warning_ratio: float = 0.0

class Shard:
	var point: Vector2
	var velocity: Vector2
	var remaining: float
	var lifetime: float
	var radius: float
	var charging: bool

var _energy: float = 1.0
var _previous: float = 1.0
var _charging: bool = false
var _glow: float = 0.0
var _using_power: bool = false
var _eye_open: float = 0.0
var _lotus_material: ShaderMaterial
var _lotus_kick: float = 0.0
var _lotus_emission: float = 0.0
var _lotus_power_seconds: float = 0.0
var _emission: float = 0.0
var _shards: Array[Shard] = []
var _warning_seconds: float = 0.0


func is_low_energy_warning_active() -> bool:
	return _using_power and _energy > 0.0 and _energy <= low_energy_warning_ratio


func _ready() -> void:
	_lotus_material = ShaderMaterial.new()
	_lotus_material.shader = LOTUS_SHADER
	var frame := TextureRect.new()
	frame.texture = FRONT
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.material = _lotus_material
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_update_frame_size)
	_update_frame_size()


func _update_frame_size() -> void:
	_lotus_material.set_shader_parameter(&"frame_size", size)


func set_energy(value: float, using_power: bool) -> void:
	_energy = clampf(value, 0.0, 1.0)
	if using_power and not _using_power:
		_lotus_kick = LOTUS_KICK_SECONDS
		_lotus_power_seconds = 0.0
		for i: int in 9:
			_emit_lotus_shard(true)
	_using_power = using_power


func _process(delta: float) -> void:
	var change: float = _energy - _previous
	if absf(change) > 0.00001 and absf(change) < 0.2:
		_charging = change > 0.0
		_glow = move_toward(_glow, 1.0, delta * 8.0)
		_emission += delta * (22.0 if _charging else 40.0)
		while _emission >= 1.0:
			_emission -= 1.0
			_emit_shard(_fill_edge(), _charging)
	else:
		_glow = move_toward(_glow, 0.0, delta * 4.0)
		_emission = 0.0
	_previous = _energy
	var eye_target: float = 1.0 if _using_power else 0.0
	_eye_open = move_toward(_eye_open, eye_target, delta * 10.0)
	_lotus_material.set_shader_parameter(&"eye_open", _eye_open)
	_update_lotus_effects(delta)
	var warning := is_low_energy_warning_active()
	_warning_seconds = _warning_seconds + delta if warning else 0.0
	var pulse := 0.25 + 0.60 * (0.5 + 0.5 * cos(_warning_seconds * TAU * 3.0))
	_lotus_material.set_shader_parameter(&"warning_pulse", pulse if warning else 0.0)

	for i: int in range(_shards.size() - 1, -1, -1):
		var shard: Shard = _shards[i]
		shard.remaining -= delta
		if shard.remaining <= 0.0:
			_shards.remove_at(i)
			continue
		shard.point += shard.velocity * delta
		if not shard.charging:
			shard.velocity.y += 95.0 * delta
	queue_redraw()


func _draw() -> void:
	var bounds := Rect2(Vector2.ZERO, size)
	var edge := _fill_edge()
	draw_texture_rect(BACK, bounds, false)
	if _energy > 0.0:
		var width: float = lerpf(TRACK_LEFT, TRACK_RIGHT, _energy)
		draw_texture_rect_region(FILL, Rect2(Vector2.ZERO, Vector2(edge.x, size.y)),
			Rect2(Vector2.ZERO, Vector2(FILL.get_width() * width, FILL.get_height())))
	if _glow > 0.0 and _energy > 0.0:
		var half_height: float = size.y * TRACK_HEIGHT * 0.5
		var color: Color = CHARGE_COLOR if _charging else SPENT_COLOR
		var axis := Vector2(0.0, half_height)
		draw_line(edge - axis, edge + axis, Color(color, _glow * 0.25), 5.0, true)
		draw_line(edge - axis, edge + axis, Color(color, _glow * 0.85), 1.4, true)
	if is_low_energy_warning_active():
		_draw_energy_warning(edge)
	for shard: Shard in _shards:
		var alpha: float = shard.remaining / shard.lifetime
		var radius: float = shard.radius * (0.35 + 0.65 * alpha)
		var color: Color = CHARGE_COLOR if shard.charging else SPENT_COLOR
		var center := shard.point
		draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -radius),
			center + Vector2(radius * 0.7, 0.0), center + Vector2(0.0, radius),
			center + Vector2(-radius * 0.7, 0.0)]), Color(color, alpha * 0.85))


func _fill_edge() -> Vector2:
	return Vector2(size.x * lerpf(TRACK_LEFT, TRACK_RIGHT, _energy), size.y * TRACK_Y)


func _draw_energy_warning(edge: Vector2) -> void:
	var pulse := 0.5 + 0.5 * cos(_warning_seconds * TAU * 3.0)
	var alpha := 0.25 + 0.48 * pulse
	var left := size.x * TRACK_LEFT
	var half_height := size.y * TRACK_HEIGHT * 0.45
	# 亮起的是槽沿与剩余填充，不拉伸外框，和家丁靠近时的心跳区分。
	var track := Rect2(left, edge.y - half_height, size.x * (TRACK_RIGHT - TRACK_LEFT), 2.0 * half_height)
	draw_rect(track, Color(WARNING_COLOR, alpha), false, 1.4)
	var fill := Rect2(track.position, Vector2(edge.x - left, track.size.y))
	draw_rect(fill, Color(WARNING_COLOR, alpha * 0.44))


func _update_lotus_effects(delta: float) -> void:
	_lotus_kick = maxf(0.0, _lotus_kick - delta)
	var phase: float = (LOTUS_KICK_SECONDS - _lotus_kick) * 69.0
	var offset := Vector2(cos(phase) * 2.5, sin(phase * 1.2) * 1.35)
	_lotus_material.set_shader_parameter(&"lotus_shake", offset * pow(_lotus_kick / LOTUS_KICK_SECONDS, 2.0))
	if not _using_power:
		_lotus_emission = 0.0
		return
	_lotus_power_seconds += delta
	_lotus_material.set_shader_parameter(&"power_seconds", _lotus_power_seconds)
	_lotus_emission += delta * 27.0
	while _lotus_emission >= 1.0:
		_lotus_emission -= 1.0
		_emit_lotus_shard(false)


func _emit_lotus_shard(burst: bool) -> void:
	var center := Vector2(size.x * 0.094, size.y * TRACK_Y)
	var angle: float = randf_range(0.0, TAU) if burst else randf_range(0.1, PI - 0.1)
	var outward := Vector2.from_angle(angle)
	var shard: Shard = _emit_shard(center + outward * Vector2(size.y * 0.53, size.y * 0.42), false)
	shard.velocity = (outward * randf_range(45.0, 102.0) if burst
		else Vector2(outward.x * randf_range(9.0, 23.0), randf_range(21.0, 40.0)))
	shard.radius *= 1.30 if burst else 1.12


func _emit_shard(origin: Vector2, charging: bool) -> Shard:
	var shard := Shard.new()
	shard.point = origin + Vector2(randf_range(-2.0, 2.0), randf_range(-5.0, 5.0))
	shard.velocity = Vector2(randf_range(-14.0, 26.0),
		randf_range(-34.0, -18.0) if charging else randf_range(13.0, 31.0))
	shard.lifetime = randf_range(0.30, 0.58)
	shard.remaining = shard.lifetime
	shard.radius = randf_range(1.1, 2.5)
	shard.charging = charging
	_shards.append(shard)
	return shard
