extends Sprite2D
## 三重旋锁的固定背板（八瓣 = 八格）。**只管画**，不判断谜底。
##
## 转动时：正在转的那一层转过几格，就从起点逆时针亮起几瓣（`show_sweep()`）。
## 松手落位后亮光退掉，由每瓣的三个小圆孔记住三层各转了几格（`set_counts()`）。
## 孔的位置和颜色在 `assets/shaders/rotary_lock_plate.gdshader`。

## 松手后亮光先停一下再退，让人看清停在第几格。
const HOLD_SECONDS := 0.35
const FADE_SECONDS := 0.45

var _light: float = 0.0
var _hold: float = 0.0
var _sweep: float = 0.0
var _counts: Vector3 = Vector3.ZERO


## 每帧喂：正在转的那一层当前转过的格数（可带小数）。
func show_sweep(cells: float) -> void:
	_sweep = cells
	_light = 1.0
	_hold = HOLD_SECONDS
	_push()


## 没有层在转：亮光停一下再退。
func fade_sweep(delta: float) -> void:
	if _light <= 0.0:
		return
	if _hold > 0.0:
		_hold -= delta
		return
	_light = maxf(0.0, _light - delta / FADE_SECONDS)
	_push()


## 由内到外，和每瓣三个孔的排列一致（瓶的孔最靠起点那侧）。
func set_counts(vase: int, ring: int, flower: int) -> void:
	var counts := Vector3(vase, ring, flower)
	if counts == _counts:
		return
	_counts = counts
	_push()


## 归位 / 重新打开界面：全部熄掉。
func clear_display() -> void:
	_light = 0.0
	_sweep = 0.0
	_counts = Vector3.ZERO
	_push()


func get_lit_cells() -> int:
	return int(_sweep + 0.001) if _light > 0.0 else 0


func get_counts() -> Vector3:
	return _counts


func _push() -> void:
	var mat := material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter(&"sweep", _sweep)
	mat.set_shader_parameter(&"light_amount", _light)
	mat.set_shader_parameter(&"hole_counts", _counts)
