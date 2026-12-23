extends Node2D
## 飘落的白纸钱（圆形方孔）。远的小而慢、近的大而快；一边左右晃一边翻面。
## 图集 paper_coins.png 由 tools/build_paper_coin.py 用灵堂画稿的炭笔笔迹画成：
## 8 列 = 翻面的八个姿势，6 行 = 小、中、大各两种。线的粗细和画稿一样，所以这里不大幅缩放。
## 只管画：整群自己循环，掉出底边从顶上再来。灵堂（mother_wall_truth_cutscene.gd）在用。
## 不挂全局类名：新 class_name 对 headless 运行不可见（见 AGENTS.md）。

const SHEET: Texture2D = preload("res://assets/art/cg/wall_truth/paper_coins.png")
const POSES: int = 8
const CELL: float = 112.0
## 画稿像素 → 世界像素（mourning.png 宽 2453，铺满 1472）。
const ART_SCALE: float = 1472.0 / 2453.0
## 翻到侧面时最窄剩多少，和生成脚本一致。
const EDGE_ON: float = 0.13

@export var amount: int = 22
## 飘落的范围（本地坐标）。
@export var area: Vector2 = Vector2(1472.0, 648.0)
## 下落速度：最远 → 最近，像素 / 秒。
@export var fall_speed: Vector2 = Vector2(34.0, 82.0)
@export var sway: float = 34.0
## 画面四周是黑的：离光圈中心多远开始变暗、多远全黑。
@export var light_center: Vector2 = Vector2(740.0, 320.0)
@export var light_radius: Vector2 = Vector2(400.0, 590.0)
@export var speed_scale: float = 1.0

var _coins: Array[Dictionary] = []


func _ready() -> void:
	var offset := Vector2(randf(), randf())
	for i in amount:
		# 平方：远处的多、近处的少。
		var depth := pow(randf(), 2.0)
		# 张数少，纯随机会挤成一堆；用低差异序列铺开。
		var spot := Vector2(fposmod(offset.x + i * 0.7549, 1.0), fposmod(offset.y + i * 0.5698, 1.0))
		_coins.append({
			"depth": depth,
			"x": spot.x * area.x,
			"y": lerpf(-CELL * 0.5, area.y, spot.y),
			"speed": lerpf(fall_speed.x, fall_speed.y, depth) * randf_range(0.8, 1.2),
			"phase": randf() * TAU,
			"sway_rate": randf_range(0.5, 1.1),
			"flip_rate": randf_range(0.7, 1.7),
			"spin": randf_range(-0.5, 0.5),
			"tilt": randf() * TAU,
			"row": mini(int(depth * 3.0), 2) * 2 + randi() % 2,
			"zoom": randf_range(0.92, 1.1),
		})
	_coins.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.depth < b.depth)


func _process(delta: float) -> void:
	var step := delta * speed_scale
	for coin in _coins:
		# 平着的时候兜风、落得慢，侧过来就往下一滑。
		var facing: float = absf(cos(coin.phase * coin.flip_rate))
		coin.y += coin.speed * lerpf(1.45, 0.75, facing) * step
		coin.phase += step
		coin.tilt += coin.spin * step
		if coin.y > area.y + CELL * 0.5:
			coin.y = -CELL * 0.5
			coin.x = randf_range(0.0, area.x)
	queue_redraw()


func _draw() -> void:
	var cell := Vector2(CELL, CELL)
	for coin in _coins:
		var depth: float = coin.depth
		var at := Vector2(coin.x + sin(coin.phase * coin.sway_rate) * sway * lerpf(0.4, 1.0, depth), coin.y)
		var light := 1.0 - smoothstep(light_radius.x, light_radius.y, at.distance_to(light_center))
		if light <= 0.0:
			continue
		var angle := fposmod(coin.phase * coin.flip_rate, PI)
		var pose := roundi(angle / PI * POSES)
		# 两个姿势之间只补一点压扁，翻面就不跳。
		var between := maxf(absf(cos(angle)), EDGE_ON) / maxf(absf(cos(pose * PI / POSES)), EDGE_ON)
		var zoom: float = ART_SCALE * coin.zoom
		draw_set_transform(at, coin.tilt, Vector2(zoom, zoom * clampf(between, 0.6, 1.5)))
		var shade := lerpf(0.45, 1.0, light)
		draw_texture_rect_region(SHEET, Rect2(-cell * 0.5, cell),
			Rect2(Vector2(pose % POSES, coin.row) * CELL, cell), Color(shade, shade, shade, light))
