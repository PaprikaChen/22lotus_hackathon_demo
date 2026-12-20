extends Bone2D
## 骨骼待机微动：让这一根 Bone2D 绕自己的关节点做很小的往复转动（可选再叠一点
## 平移），给回忆画面里的人物一点活气。子骨骼和挂在下面的贴图跟着走。
##
## 只动自己这根骨骼：没有碰撞、没有剧情、不读任何全局状态，也不接
## WorldTimeManager（这是演出画面，不受 DreamGap 影响）。
##
## 幅度、周期、相位都在检查器里调；`sway_degrees = 0` 就是静止。同一画面里
## 各骨骼用不同的周期和相位，动起来才不会整齐划一。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

## 最大偏转角（度）。实际转角永远不超过它。
@export_range(0.0, 10.0, 0.05, "suffix:°") var sway_degrees: float = 1.0
## 一次完整往复的秒数。
@export_range(0.5, 12.0, 0.05, "suffix:s") var period_seconds: float = 3.2
## 0..1：起始相位，用来把同一画面里的骨骼错开。
@export_range(0.0, 1.0, 0.01) var phase: float = 0.0
## 叠加的平移晃动（父空间像素），默认不动。
@export var bob_pixels: Vector2 = Vector2.ZERO
@export var playing: bool = true

var _rest_rotation: float = 0.0
var _rest_position: Vector2 = Vector2.ZERO
var _time: float = 0.0


func _ready() -> void:
	_rest_rotation = rotation
	_rest_position = position
	_time = phase * period_seconds


func _process(delta: float) -> void:
	if not playing:
		return
	_time += delta
	_apply_pose()


## 回到摆好的姿势（不改 playing）。
func reset_pose() -> void:
	rotation = _rest_rotation
	position = _rest_position


func get_rest_rotation() -> float:
	return _rest_rotation


func _apply_pose() -> void:
	var w := TAU / maxf(period_seconds, 0.01)
	# 主波 + 一条不成整数倍的慢副波，避免像节拍器；两者权重和为 1，
	# 所以 |s| <= 1，转角不会超过 sway_degrees。
	var s := sin(_time * w) * 0.8 + sin(_time * w * 0.53 + 1.7) * 0.2
	rotation = _rest_rotation + deg_to_rad(sway_degrees) * s
	if bob_pixels != Vector2.ZERO:
		position = _rest_position + bob_pixels * sin(_time * w + 0.9)
