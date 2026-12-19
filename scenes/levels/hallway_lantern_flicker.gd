extends Node
## 游廊灯笼闪烁。遇到家丁之后由关卡 set_active(true)，每盏灯笼各自不规则地闪：
## 平时只是烛火轻晃，隔一阵随机来一下——连跳几下的“打颤”、慢慢暗下去再回亮的“喘”、
## 偶尔几乎熄掉再噼啪续上；隔得更久，所有灯笼会一起抖一下。
## 只写灯笼的 modulate，self_modulate 留给关卡别的逻辑；self_modulate 被压暗的灯笼
## （回头路那盏熄掉的）当作已熄灭，不再闪。走梦隙慢时间。

## 熄到最暗时灯笼纸的颜色：偏冷的灰紫，和游廊暗部一致。
const DARK := Color(0.30, 0.25, 0.34)
## 回亮时略冲过头的那一下。
const FLARE := Color(1.10, 1.06, 1.02)
const SETTLE_SECONDS := 0.6

var _lanterns: Array[Sprite2D] = []
var _tracks: Array[Dictionary] = []
var _active := false
var _clock := 0.0
var _next_shared := 0.0
var _settle := 0.0
var _rng := RandomNumberGenerator.new()


func setup(lanterns: Node) -> void:
	for child in lanterns.get_children():
		if child is Sprite2D:
			_lanterns.append(child)
			_tracks.append({"keys": PackedVector2Array(), "start": 0.0, "next": 0.0, "seed": _rng.randf() * 100.0})
	set_process(false)


## 打开时从各自错开的时刻开始闪；关掉时 `immediate` 为假就在 SETTLE_SECONDS 内回到常亮。
func set_active(active: bool, immediate: bool = false) -> void:
	if active == _active and not immediate:
		return
	_active = active
	if active:
		_settle = 0.0
		_clock = 0.0
		_next_shared = _rng.randf_range(5.0, 9.0)
		for track in _tracks:
			track["keys"] = PackedVector2Array()
			track["next"] = _rng.randf_range(0.05, 1.2)
		set_process(true)
	elif immediate:
		_apply_all(1.0)
		set_process(false)
	else:
		_settle = SETTLE_SECONDS


func is_active() -> bool:
	return _active


func _process(delta: float) -> void:
	var step := WorldTimeManager.get_scaled_delta(delta)
	_clock += step
	if not _active:
		_settle -= step
		var calm := clampf(1.0 - _settle / SETTLE_SECONDS, 0.0, 1.0)
		for i in _lanterns.size():
			_apply(i, lerpf(_level_at(i), 1.0, calm))
		if _settle <= 0.0:
			_apply_all(1.0)
			set_process(false)
		return
	if _clock >= _next_shared:
		# 一起抖：像有什么从廊下经过。
		var shared := _stutter(_rng.randi_range(2, 3), 0.32)
		for track in _tracks:
			_play(track, shared, _clock + _rng.randf_range(0.0, 0.06))
		_next_shared = _clock + _rng.randf_range(7.0, 13.0)
	for i in _lanterns.size():
		var track := _tracks[i]
		if _clock >= float(track["next"]) and _clock > _end_of(track):
			_play(track, _pick_event(), _clock)
			track["next"] = _end_of(track) + _rng.randf_range(0.5, 3.2)
		_apply(i, _level_at(i))


func _level_at(i: int) -> float:
	var track := _tracks[i]
	var phase := float(track["seed"])
	# 烛火常态的轻晃，几个不成倍数的频率叠起来。
	var breath := 1.0 + 0.035 * sin(_clock * 7.3 + phase) + 0.025 * sin(_clock * 13.1 + phase * 1.7) \
		+ 0.015 * sin(_clock * 23.0 + phase * 0.3)
	return breath * _sample(track, _clock)


## 事件是 (秒, 亮度) 折线，从 1 出发回到 1。
func _pick_event() -> PackedVector2Array:
	var roll := _rng.randf()
	if roll < 0.45:
		return _stutter(_rng.randi_range(2, 5), _rng.randf_range(0.22, 0.5))
	if roll < 0.85:
		var low := _rng.randf_range(0.38, 0.6)
		var fall := _rng.randf_range(0.10, 0.22)
		var hold := _rng.randf_range(0.18, 0.6)
		return PackedVector2Array([Vector2(0.0, 1.0), Vector2(fall, low),
			Vector2(fall + hold * 0.5, low + 0.08), Vector2(fall + hold, low),
			Vector2(fall + hold + 0.16, 1.08), Vector2(fall + hold + 0.32, 1.0)])
	# 几乎熄掉，再噼啪两下续上。
	var dark := _rng.randf_range(0.4, 0.9)
	var keys := PackedVector2Array([Vector2(0.0, 1.0), Vector2(0.06, 0.12), Vector2(0.06 + dark, 0.1)])
	var t := 0.06 + dark
	for flicker in 2:
		t += _rng.randf_range(0.04, 0.08)
		keys.append(Vector2(t, _rng.randf_range(0.7, 1.05)))
		t += _rng.randf_range(0.04, 0.09)
		keys.append(Vector2(t, _rng.randf_range(0.15, 0.35)))
	keys.append(Vector2(t + 0.07, 1.08))
	keys.append(Vector2(t + 0.25, 1.0))
	return keys


func _stutter(count: int, low: float) -> PackedVector2Array:
	var keys := PackedVector2Array([Vector2(0.0, 1.0)])
	var t := 0.0
	for blink in count:
		t += _rng.randf_range(0.03, 0.07)
		keys.append(Vector2(t, low + _rng.randf_range(-0.08, 0.12)))
		t += _rng.randf_range(0.04, 0.09)
		keys.append(Vector2(t, _rng.randf_range(0.8, 1.05)))
	keys.append(Vector2(t + 0.08, 1.0))
	return keys


func _play(track: Dictionary, keys: PackedVector2Array, start: float) -> void:
	track["keys"] = keys
	track["start"] = start


func _end_of(track: Dictionary) -> float:
	var keys: PackedVector2Array = track["keys"]
	return float(track["start"]) + (keys[keys.size() - 1].x if keys.size() > 0 else 0.0)


func _sample(track: Dictionary, now: float) -> float:
	var keys: PackedVector2Array = track["keys"]
	var t := now - float(track["start"])
	if keys.size() < 2 or t <= 0.0 or t >= keys[keys.size() - 1].x:
		return 1.0
	var i := 1
	while keys[i].x < t:
		i += 1
	var a := keys[i - 1]
	var b := keys[i]
	return lerpf(a.y, b.y, (t - a.x) / maxf(b.x - a.x, 0.001))


func _apply(i: int, level: float) -> void:
	var lantern := _lanterns[i]
	if lantern.self_modulate != Color.WHITE:
		lantern.modulate = Color.WHITE
		return
	lantern.modulate = DARK.lerp(Color.WHITE, level) if level <= 1.0 \
		else Color.WHITE.lerp(FLARE, minf((level - 1.0) / 0.1, 1.0))


func _apply_all(level: float) -> void:
	for i in _lanterns.size():
		_apply(i, level)
