extends RefCounted
## 拼箱子的音效：代码现合成，偏古典、沉稳。
##
## 听感：硬木 / 木鱼似的“笃”，卡入是“咔—咚”，装齐是一记低沉的木击，跟着一声铜磬的余韵。
## 每个声音由三样叠成：
##   · 起音：2~5 毫秒的高频噪声（“脆”，手感全靠它，所以沉稳也不发闷）
##   · 本体：几个不成谐波的衰减正弦（木头 / 铜的振动模态，高的衰减快）
##   · 空间：一点小房间混响（三路反馈延迟），让声音有“落在屋里”的分量
## 合成完按峰值归一化到 gain，几种声音之间响度稳定。pick / rotate 已换成真实录音，其余仍合成（键名不变）。

const MIX_RATE := 44100

## 木头的振动模态（频率倍数, 振幅, 衰减速度）
const WOOD := [[1.0, 1.0, 1.0], [2.76, 0.32, 2.0], [5.4, 0.1, 3.6]]
## 闷一点的厚木（底座、箱体）
const THICK_WOOD := [[1.0, 1.0, 1.0], [1.58, 0.45, 1.3], [2.76, 0.22, 2.2]]
## 铜磬：两条相差一点点的基音（慢慢“嗡—嗡”地拍），加几条高的泛音
const BRONZE := [[1.0, 1.0, 1.0], [1.0035, 0.6, 1.05], [2.42, 0.42, 1.6], [3.0, 0.22, 2.1],
	[4.5, 0.14, 3.2], [5.92, 0.07, 4.2]]


## layers: 每层 {"at": 起始秒, "freq": 基频, "modes": 模态表, "decay": 基音衰减, "amp": 这层的音量}
static func render(layers: Array, seconds: float, gain: float, click: float, click_decay: float,
		reverb: float, seed: int) -> AudioStreamWAV:
	var frames := int(MIX_RATE * seconds)
	var buf := PackedFloat32Array()
	buf.resize(frames)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	# 起音：高通过的噪声，极短
	var prev := 0.0
	for i in mini(frames, int(MIX_RATE * 0.03)):
		var t := float(i) / MIX_RATE
		var n := rng.randf_range(-1.0, 1.0)
		buf[i] += (n - prev) * 0.5 * click * exp(-t * click_decay)
		prev = n
	# 本体
	for layer: Dictionary in layers:
		var start := int(float(layer.get("at", 0.0)) * MIX_RATE)
		var freq: float = layer.freq
		var decay: float = layer.decay
		var amp: float = layer.get("amp", 1.0)
		for mode: Array in layer.modes:
			var f: float = freq * float(mode[0])
			var a: float = amp * float(mode[1])
			var d: float = decay * float(mode[2])
			var phase := rng.randf() * TAU
			for i in range(start, frames):
				var t := float(i - start) / MIX_RATE
				var attack := minf(1.0, t * 2000.0)     # 0.5 毫秒淡入，免得“噗”一声
				buf[i] += sin(TAU * f * t + phase) * a * exp(-t * d) * attack
	# 小房间混响：三路反馈延迟
	if reverb > 0.0:
		var wet := PackedFloat32Array()
		wet.resize(frames)
		for delay_ms in [29.0, 37.0, 47.0]:
			var dl := int(MIX_RATE * delay_ms / 1000.0)
			var line := PackedFloat32Array()
			line.resize(frames)
			for i in frames:
				var fb := line[i - dl] * 0.42 if i >= dl else 0.0
				line[i] = buf[i] + fb
				wet[i] += line[i] - buf[i]
		for i in frames:
			buf[i] += wet[i] * reverb / 3.0
	# 收尾淡出 + 峰值归一化
	var peak := 0.0001
	var tail := int(MIX_RATE * 0.04)
	for i in frames:
		if i > frames - tail:
			buf[i] *= float(frames - i) / tail
		peak = maxf(peak, absf(buf[i]))
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		data.encode_s16(i * 2, int(clampf(buf[i] / peak * gain, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


## 兼容旧接口：单个木头声。
static func make(freq: float, decay: float, _noise: float, seconds: float = 0.18, gain: float = 0.6) -> AudioStreamWAV:
	return render([{"freq": freq, "modes": WOOD, "decay": decay}], seconds, gain, 0.4, 900.0, 0.1, int(freq))


## pick 拿起（轻“笃”）、rotate 转一档（算盘珠似的小“嗒”）、drop 放下（厚木“咚”）、
## snap 卡入（“咔—咚”）、lock 锁死（低沉木击 + 铜磬余韵）。
static var _cache: Dictionary = {}

## 真实录音（均为 CC0，Freesound HQ 预览原件放在同目录 *.mp3，*_cut.ogg 为裁剪 + 调音量后的游戏用版本；木鱼另降调到 0.7 倍并压掉高频，更沉；吱呀切掉 700Hz 以下、只留 0.46 秒，轻而细）：
##   pick   ← 木鱼一击 "Mokugyo.wav" by jonopodmore  https://freesound.org/people/jonopodmore/sounds/607215/
##   rotate ← 旧门轴吱呀 "Door Opening" by Foxfire-   https://freesound.org/people/Foxfire-/sounds/702171/
const RECORDED := {
	&"pick": preload("res://assets/audio/sfx/box_pick_mokugyo_cut.ogg"),
	&"rotate": preload("res://assets/audio/sfx/box_rotate_creak_cut.ogg"),
}


static func presets() -> Dictionary:
	if _cache.is_empty():   # 合成约 0.4 秒，整局只算一次
		_cache = _build_presets()
		_cache.merge(RECORDED, true)
	return _cache


static func _build_presets() -> Dictionary:
	return {
		# pick / rotate 用真实录音（见 RECORDED），这里不再合成。
		&"drop": render([{"freq": 142.0, "modes": THICK_WOOD, "decay": 15.0},
			{"freq": 430.0, "modes": WOOD, "decay": 40.0, "amp": 0.3}], 0.5, 0.55, 0.45, 650.0, 0.2, 13),
		&"snap": render([{"freq": 1250.0, "modes": [[1.0, 0.7, 1.0], [2.1, 0.3, 1.5]], "decay": 95.0},
			{"at": 0.028, "freq": 188.0, "modes": WOOD, "decay": 15.0}], 0.65, 0.78, 0.75, 1600.0, 0.25, 14),
		&"lock": render([{"freq": 104.0, "modes": THICK_WOOD, "decay": 7.5},
			{"at": 0.13, "freq": 392.0, "modes": BRONZE, "decay": 1.3, "amp": 0.55}], 3.2, 0.82, 0.5, 520.0, 0.32, 15),
	}
