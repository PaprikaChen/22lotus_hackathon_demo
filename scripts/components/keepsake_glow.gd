extends PointLight2D
## 梦奁里有东西「醒了」：人身上透出一点一明一暗的金光，隔一阵响一声木头轻响，直到玩家去看。
## 光分两份：一团叠加的光晕（人本来就举着蜡烛，只打光看不出来）+ 照亮周围的点光。
## 挂在 Player 下。只管光和声音，不认识梦奁、不读 Flag；什么时候开始 / 停由 StoryDirector 调。
##
## 声音是拼箱子时拿起木板的那一声（CC0 木鱼录音），让人联想到箱子。
## 不挂全局类名：新 class_name 对 headless 运行不可见（见 AGENTS.md）。

signal knocked(count: int)

## 光圈半径（世界像素）。
@export_range(20.0, 400.0, 1.0, "suffix:px") var radius: float = 120.0
@export_range(0.0, 4.0, 0.05) var glow_energy: float = 0.9
## 光晕半径和最亮时的强度（屋里有 CanvasModulate 压暗，所以要大于 1）。
@export_range(10.0, 200.0, 1.0, "suffix:px") var halo_radius: float = 62.0
@export_range(0.0, 6.0, 0.05) var halo_strength: float = 0.8
## 一明一暗的周期。
@export_range(0.5, 10.0, 0.1, "suffix:s") var pulse_seconds: float = 2.6
## 响的那一下额外亮多少，然后慢慢落回去。
@export_range(0.0, 4.0, 0.05) var knock_flare: float = 0.8
## 隔多久再响一次。
@export_range(1.0, 60.0, 0.5, "suffix:s") var knock_interval: float = 9.0
@export var knock_sound: AudioStream = preload("res://assets/audio/sfx/box_pick_mokugyo_cut.ogg")
@export var knock_volume_db: float = -6.0

var _active: bool = false
var _level: float = 0.0
var _flare: float = 0.0
var _time: float = 0.0
var _until_knock: float = 0.0
var _count: int = 0
var _player: AudioStreamPlayer = null
var _halo: Sprite2D = null


func _ready() -> void:
	if texture == null:
		texture = _make_texture()
	texture_scale = radius * 2.0 / texture.get_size().x
	energy = 0.0
	enabled = false
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_halo = Sprite2D.new()
	_halo.name = "Halo"
	_halo.texture = texture
	_halo.material = additive
	_halo.scale = Vector2.ONE * halo_radius * 2.0 / texture.get_size().x
	_halo.visible = false
	add_child(_halo)
	_player = AudioStreamPlayer.new()
	_player.stream = knock_sound
	_player.volume_db = knock_volume_db
	add_child(_player)


func is_active() -> bool:
	return _active


func get_knock_count() -> int:
	return _count


## 开始发光。`knock_now` 为假时先安静一个周期（读档进来别马上响）。
func start(knock_now: bool = true) -> void:
	if _active:
		return
	_active = true
	enabled = true
	_time = 0.0
	_count = 0
	_until_knock = knock_interval
	if knock_now:
		_knock()


func stop() -> void:
	_active = false


func _process(delta: float) -> void:
	if not enabled:
		return
	_time += delta
	_level = move_toward(_level, 1.0 if _active else 0.0, delta / 0.8)
	_flare = move_toward(_flare, 0.0, delta * knock_flare / 1.2)
	var pulse := 0.6 - 0.4 * cos(_time * TAU / pulse_seconds)
	energy = _level * (glow_energy * pulse + _flare)
	var halo := _level * (pulse + _flare) * halo_strength
	_halo.modulate = Color(color.r * halo, color.g * halo, color.b * halo, 1.0)
	_halo.visible = halo > 0.001
	if not _active:
		enabled = _level > 0.0
		return
	_until_knock -= delta
	if _until_knock <= 0.0:
		_until_knock = knock_interval
		_knock()


func _knock() -> void:
	_count += 1
	_flare = knock_flare
	_player.play()
	knocked.emit(_count)


func _make_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var made := GradientTexture2D.new()
	made.gradient = gradient
	made.width = 128
	made.height = 128
	made.fill = GradientTexture2D.FILL_RADIAL
	made.fill_from = Vector2(0.5, 0.5)
	made.fill_to = Vector2(1.0, 0.5)
	return made
