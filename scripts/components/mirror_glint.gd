extends Node2D
## 铜镜反光：玩家第一次走进 `trigger_band`（相对本节点的横向区间，默认在镜子左边
## 一段），镜面上斜着扫过一道光，镜缘闪一下星芒。纯表现：不锁玩家、不碰交互，
## 只在播过之后写一个持久 Flag（`seen_flag`），读档或回到本关不再播。
## 触发写法照 `peek_scare.gd`。
##
## 本节点放在镜面（椭圆）中心，`mirror_radii` 是镜面的半径（世界坐标）。
## 关卡里有 CanvasModulate 压暗，叠加光画在同一画布上也会被压暗，所以光画在
## 一个跟随相机的独立 CanvasLayer 里（`follow_viewport_enabled`），坐标仍是世界坐标。
## 不挂全局类名：新 class_name 对 headless 运行不可见（见 AGENTS.md）。

signal glint_started
signal glint_finished

const SHADER := preload("res://assets/shaders/mirror_glint.gdshader")

@export var player_path: NodePath
## 玩家横坐标落进 [本节点 x + band.x, 本节点 x + band.y] 就播。默认镜子在
## 画面中心偏右两三百像素时（相机跟着玩家居中）。
@export var trigger_band: Vector2 = Vector2(-300.0, -60.0)
## 镜面椭圆的半径（世界像素）。
@export var mirror_radii: Vector2 = Vector2(39.0, 53.0)
## 播过就写这个持久 Flag，有了它就不再播。留空 = 每次进关都会播。
@export var seen_flag: StringName = &""
## 可选：闪光时放的音效。留空就静默。
@export var sting: AudioStream

@export_group("Look")
@export var glow_color: Color = Color(1.0, 0.9, 0.74, 1.0)
## 峰值亮度（光带、外晕、星芒一起按它缩放）。0.85 用户嫌亮，2026-12-22 调弱 30%。
@export_range(0.0, 2.0, 0.01) var peak_intensity: float = 0.6
## 光带扫过镜面的用时。
@export_range(0.1, 3.0, 0.01, "suffix:s") var sweep_seconds: float = 0.75
## 开头亮起 / 结尾收掉各占多久（包在扫光时间里）。
@export_range(0.0, 1.0, 0.01, "suffix:s") var ramp_seconds: float = 0.18
## 矩形比镜面大多少倍（留给外晕和星芒）。
@export var rect_over_radius: Vector2 = Vector2(1.6, 1.4)

var _player: Node2D = null
var _layer: CanvasLayer = null
var _rect: ColorRect = null
var _material: ShaderMaterial = null
var _sting_player: AudioStreamPlayer = null
var _played: bool = false
var _playing: bool = false


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node2D
	_build()
	if sting != null:
		_sting_player = AudioStreamPlayer.new()
		_sting_player.stream = sting
		add_child(_sting_player)
	if seen_flag != &"" and StoryFlagManager.has_flag(seen_flag):
		_played = true
	if _player == null:
		push_warning("MirrorGlint %s: 没接上 player，不会自己触发。" % name)
		_played = true
	set_process(not _played)


func _process(_delta: float) -> void:
	if _player.has_method("is_input_locked") and _player.call("is_input_locked"):
		return
	var dx := _player.global_position.x - global_position.x
	if dx >= trigger_band.x and dx <= trigger_band.y:
		play()


func has_played() -> bool:
	return _played


func is_playing() -> bool:
	return _playing


## 不再自己触发（比如镜子已经调查过、架子已经挪走）。不写 Flag，只管本次进关。
func cancel() -> void:
	_played = true
	set_process(false)


## 立即播一次（触发区之外也可以手动调）。播过就不再播。
func play() -> void:
	if _played:
		return
	_played = true
	_playing = true
	set_process(false)
	if seen_flag != &"":
		StoryFlagManager.set_flag(seen_flag)
	glint_started.emit()
	_place_rect()
	_rect.visible = true
	if _sting_player != null:
		_sting_player.play()
	var tween := create_tween()
	tween.set_parallel(true)
	_material.set_shader_parameter(&"progress", 0.0)
	_material.set_shader_parameter(&"intensity", 0.0)
	tween.tween_method(_set_progress, 0.0, 1.0, sweep_seconds) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var ramp := minf(ramp_seconds, sweep_seconds * 0.5)
	tween.tween_method(_set_intensity, 0.0, peak_intensity, ramp)
	tween.tween_method(_set_intensity, peak_intensity, 0.0, ramp).set_delay(sweep_seconds - ramp)
	await tween.finished
	if not is_inside_tree():
		return
	_rect.visible = false
	_playing = false
	glint_finished.emit()


# --- 内部 ----------------------------------------------------------------------

func _build() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "GlintLayer"
	_layer.layer = 1
	_layer.follow_viewport_enabled = true
	add_child(_layer)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_rect = ColorRect.new()
	_rect.name = "Glint"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _material
	_rect.visible = false
	_layer.add_child(_rect)


func _place_rect() -> void:
	var half := mirror_radii * rect_over_radius
	_rect.position = global_position - half
	_rect.size = half * 2.0
	_material.set_shader_parameter(&"rect_over_radius", rect_over_radius)
	_material.set_shader_parameter(&"glow_color", glow_color)


func _set_progress(value: float) -> void:
	_material.set_shader_parameter(&"progress", value)


func _set_intensity(value: float) -> void:
	_material.set_shader_parameter(&"intensity", value)
