@tool
extends RichTextEffect
## [tremble level=2.4 rate=14] 每个字各抖各的：一层不规则的跳帧抖（像牙关打战），
## 叠一层慢一点的晃。每个字的频率和相位都不同，相邻两个字不会同步。
## level 是像素幅度，rate 是每秒大约跳几下。

var bbcode := "tremble"


func _process_custom_fx(char_fx: CharFXTransform) -> bool:
	var level := float(char_fx.env.get("level", 2.4))
	var rate := float(char_fx.env.get("rate", 14.0))
	var index := float(char_fx.range.x)
	var t := char_fx.elapsed_time
	var own := rate * (0.65 + 0.7 * _hash(index, 1.0))
	var step := floorf(t * own + _hash(index, 2.0) * 7.0)
	var jolt := Vector2(_hash(index, step) - 0.5, _hash(index + 0.5, step + 3.3) - 0.5) * 2.0
	var sway := Vector2(sin(t * own * 0.41 + _hash(index, 4.0) * TAU),
		cos(t * own * 0.37 + _hash(index, 5.0) * TAU))
	char_fx.offset = (jolt * 0.7 + sway * 0.45) * level
	return true


static func _hash(a: float, b: float) -> float:
	var n := sin(a * 12.9898 + b * 78.233) * 43758.5453
	return n - floorf(n)
