extends Node2D
## 游廊独有的声音层。按实际脚步、机关时机和家丁距离播音，计时与判定由各组件负责。

## STEP、IMPACT 已改用实录素材，MURMUR（规训文字处的隔墙低语）已删（2026-12-20 用户要求）。
## 三个枚举位都保留：其余音色的随机种子按枚举序号取值。
enum Cue { STEP, SPLASH, CRAWL, BEAT, IMPACT, MURMUR, BREATH, SWEEP, FABRIC }
const CREAK := preload("res://assets/audio/sfx/box_rotate_creak_cut.ogg")
## 软底鞋踩石砖的 CC0 实录，来源见 assets/audio/sfx/footsteps/SOURCES.md。
const STEP_SOUNDS := [
	preload("res://assets/audio/sfx/footsteps/stone_soft_step_01.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_step_02.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_step_03.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_step_04.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_step_05.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_step_06.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_step_07.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_step_08.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_step_09.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_step_10.wav"),
]
const LAND_SOUNDS := [
	preload("res://assets/audio/sfx/footsteps/stone_soft_land_01.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_land_02.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_land_03.wav"),
	preload("res://assets/audio/sfx/footsteps/stone_soft_land_04.wav"),
]
## 木匾砸地：CC0 实录叠成，来源见 assets/audio/sfx/impacts/SOURCES.md。
const IMPACT_SOUNDS := [
	preload("res://assets/audio/sfx/impacts/plaque_slam_01.wav"),
	preload("res://assets/audio/sfx/impacts/plaque_slam_02.wav"),
	preload("res://assets/audio/sfx/impacts/plaque_slam_03.wav"),
	preload("res://assets/audio/sfx/impacts/plaque_slam_04.wav"),
]
## 素材是成人软底鞋，略升调更贴近丽娘的体重。
const STEP_PITCH: float = 1.05
## 低于此下落速度的"落地"只是起伏地面上掠地，按普通一步处理。
const LIGHT_LANDING_SPEED: float = 150.0
const HEAVY_LANDING_SPEED: float = 700.0
const MIX_RATE: int = 22050
static var _streams: Dictionary = {}

var _step: AudioStreamPlayer2D
var _land: AudioStreamPlayer2D
var _splash: AudioStreamPlayer2D
var _crawl: AudioStreamPlayer2D
var _beat: AudioStreamPlayer2D
var _impact: AudioStreamPlayer2D
var _creak: AudioStreamPlayer2D
var _breath: AudioStreamPlayer2D
var _sweep: AudioStreamPlayer2D
var _fabric: AudioStreamPlayer2D
var _was_on_floor: bool = false
var _fall_speed: float = 0.0
var _stride: float = 0.0
var _beat_left: float = 0.0
var _swell: float = 0.0
var _low_energy: bool = false
var _breath_left: float = 0.0


func _ready() -> void:
	_step = _spatial(_variants(STEP_SOUNDS, 1.06), -15.0, 900.0)
	_land = _spatial(_variants(LAND_SOUNDS, 1.04), -13.0, 900.0)
	for feet: AudioStreamPlayer2D in [_step, _land]:
		feet.max_polyphony = 2
	_splash = _spatial(_stream(Cue.SPLASH), -10.0, 1000.0)
	_crawl = _spatial(_stream(Cue.CRAWL), -13.0, 1550.0)
	_beat = _spatial(_stream(Cue.BEAT), -21.0, 1100.0)
	_impact = _spatial(_variants(IMPACT_SOUNDS, 1.03), -8.0, 1200.0)
	_impact.max_polyphony = 2
	_creak = _spatial(CREAK, -16.0, 1000.0)
	_breath = _spatial(_stream(Cue.BREATH), -16.0, 1050.0)
	_sweep = _spatial(_stream(Cue.SWEEP), -18.0, 1200.0)
	_fabric = _spatial(_stream(Cue.FABRIC), -15.0, 1200.0)
	for channel: AudioStreamPlayer2D in [_impact, _creak, _sweep, _fabric]:
		channel.process_mode = Node.PROCESS_MODE_ALWAYS


func track_steps(player: Player, delta: float, over_water: bool) -> void:
	var grounded := player.is_on_floor()
	var travel := absf(player.get_real_velocity().x) * delta
	var pitch := STEP_PITCH * (0.9 if over_water else 1.0)
	if not grounded:
		_fall_speed = maxf(_fall_speed, player.velocity.y)
	if not grounded or player.is_input_locked():
		_stride = 0.0
	elif not _was_on_floor:
		_stride = 0.0
		_play_landing(player.global_position, pitch)
	elif travel > 0.1:
		_stride += travel
		var stride_size := 83.0 if player.is_chase_mode() else 96.0
		if _stride >= stride_size:
			_stride = fmod(_stride, stride_size)
			_play_step(player.global_position, pitch)
	if grounded:
		_fall_speed = 0.0
	_was_on_floor = grounded


func track_pursuit(player: Player, ghost: ChaseGhost, delta: float, audible: bool) -> void:
	if not audible:
		_crawl.stop()
		_beat.stop()
		_beat_left = 0.0
		_swell = 0.0
		return
	var gap := absf(player.global_position.x - ghost.global_position.x)
	var proximity := 1.0 - smoothstep(130.0, 1120.0, gap)
	var surge: float = ghost.get_node("Visual").get_surge()
	var scaled := WorldTimeManager.get_scaled_delta(delta)
	_crawl.global_position = ghost.global_position
	if _swell < 0.67 and surge >= 0.67 and proximity > 0.0:
		_crawl.pitch_scale = lerpf(0.63, 1.04, clampf(scaled / maxf(delta, 0.0001), 0.0, 1.0))
		_crawl.volume_db = lerpf(-28.0, -12.0, proximity)
		_crawl.play()
	_swell = surge
	_beat_left -= scaled
	if proximity > 0.25 and _beat_left <= 0.0:
		_beat_left = lerpf(0.93, 0.46, proximity)
		_beat.global_position = player.global_position
		_beat.volume_db = lerpf(-34.0, -18.0, proximity)
		_beat.play()


func track_energy(origin: Vector2, warning: bool, delta: float) -> void:
	_breath_left = maxf(0.0, _breath_left - delta)
	if warning and not _low_energy and _breath_left <= 0.0:
		_breath.global_position = origin
		_breath.play()
		_breath_left = 1.25
	_low_energy = warning


func hush() -> void:
	for channel: AudioStreamPlayer2D in [_step, _land, _crawl, _beat, _breath, _creak, _impact, _splash, _sweep, _fabric]:
		channel.stop()
	_stride = 0.0
	_fall_speed = 0.0
	_was_on_floor = false
	_beat_left = 0.0
	_swell = 0.0


func play_splash(origin: Vector2) -> void:
	_splash.global_position = origin
	_splash.play()


func play_rope(origin: Vector2, dramatic: bool = false) -> void:
	_creak.global_position = origin
	_creak.volume_db = -10.0 if dramatic else -16.0
	_creak.pitch_scale = 0.76 if dramatic else 0.90
	_creak.play()


func play_impact(origin: Vector2, volume: float, pitch: float = 1.0) -> void:
	_impact.global_position = origin
	_impact.volume_db = volume
	_impact.pitch_scale = pitch
	_impact.play()


func play_shadow_sweep(origin: Vector2) -> void:
	_sweep.global_position = origin
	_sweep.play()


func play_shadow_grip(origin: Vector2, resisting: bool) -> void:
	_fabric.global_position = origin
	_fabric.pitch_scale = 0.72 if resisting else 1.06
	_fabric.volume_db = -21.0 if resisting else -15.0
	_fabric.play()


func _play_step(origin: Vector2, pitch: float) -> void:
	_step.pitch_scale = pitch
	_step.global_position = origin
	_step.play()


## 落地音量随下落速度变化：小跳轻、从高处落下重。
func _play_landing(origin: Vector2, pitch: float) -> void:
	var weight := smoothstep(LIGHT_LANDING_SPEED, HEAVY_LANDING_SPEED, _fall_speed)
	if weight <= 0.0:
		_play_step(origin, pitch)
		return
	_land.pitch_scale = pitch
	_land.volume_db = lerpf(-19.0, -12.0, weight)
	_land.global_position = origin
	_land.play()


static func _variants(sounds: Array, pitch_spread: float) -> AudioStreamRandomizer:
	var pool := AudioStreamRandomizer.new()
	pool.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	pool.random_pitch = pitch_spread
	pool.random_volume_offset_db = 1.5
	for sound: AudioStream in sounds:
		pool.add_stream(-1, sound)
	return pool


func _spatial(stream: AudioStream, volume: float, distance: float) -> AudioStreamPlayer2D:
	var channel := AudioStreamPlayer2D.new()
	channel.stream = stream
	channel.volume_db = volume
	channel.max_distance = distance
	channel.attenuation = 0.82
	add_child(channel)
	return channel


## 水、爬行和气息等以短采样合成一次，保持发声时机可调。
static func _stream(cue: Cue) -> AudioStreamWAV:
	if _streams.has(cue):
		return _streams[cue]
	var lengths: Array[float] = [0.15, 0.54, 0.49, 0.29, 0.75, 4.8, 0.28, 0.17, 0.21]
	var length := lengths[cue]
	var frames := int(length * MIX_RATE)
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 142 + cue
	var soft := 0.0
	var low := 0.0
	for i in frames:
		var t := float(i) / MIX_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		soft = lerpf(soft, noise, 0.15)
		low = lerpf(low, noise, 0.027)
		var sample := 0.0
		match cue:
			Cue.SPLASH:
				var water := t * TAU * (181.0 - 198.0 * t)
				sample = (0.9 * soft + 0.21 * noise + 0.2 * sin(water)) * exp(-8.0 * t)
				var bubble := (t - 0.11) * 25.0
				sample += 0.25 * sin(water * 1.9) * exp(-bubble * bubble)
			Cue.CRAWL:
				var drag := sin(t / length * PI) * (0.75 + 0.25 * sin(TAU * 13.0 * t))
				sample = (1.55 * low + 0.60 * soft + 0.18 * sin(TAU * (72.0 - 24.0 * t) * t)) * drag
			Cue.BEAT:
				var second := maxf(t - 0.13, 0.0)
				sample = 0.77 * sin(TAU * 52.0 * t) * exp(-37.0 * t)
				sample += 0.50 * sin(TAU * 60.0 * second) * exp(-41.0 * second)
			Cue.BREATH:
				sample = (1.2 * soft + 0.65 * low + 0.12 * sin(TAU * (299.0 - 130.0 * t) * t)) * sin(PI * t / length)
			Cue.SWEEP:
				var gust := sin(PI * t / length)
				sample = (1.15 * soft + 0.35 * (noise - soft)) * gust * gust
			Cue.FABRIC:
				var rasp := (0.56 + 0.44 * sin(TAU * 42.0 * t)) * exp(-18.0 * t)
				sample = (0.82 * soft + 0.24 * noise + 0.76 * low) * rasp
		var envelope := smoothstep(0.0, 0.005, t)
		envelope *= 1.0 - smoothstep(length * 0.8, length, t)
		pcm.encode_s16(i * 2, int(tanh(sample * 0.9) * envelope * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = pcm
	_streams[cue] = wav
	return wav
