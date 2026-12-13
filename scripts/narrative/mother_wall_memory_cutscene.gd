extends Cutscene
## 站上拼好的箱子后的「前半段记忆」（c03 回程墙下）（闪回第 3 级，无对白）。
##
## 灰盒占位：夕阳色底、墙头一道线、墙头坐着一个女人的剪影（一条腿跨向墙外）、
## 一截海棠枝。慢慢亮起 → 停住 → 画面硬切断。全部节点在演出时现建、演完即删，
## 场景里只需要挂这一个 Node。美术、时长、音效终稿归用户。
##
## 只管表现（Cutscene 规则）：不写 Flag，不解锁信物。

## 亮起用时。
@export var fade_in_seconds: float = 0.8
## 画面停住多久（加上亮起约 6–8 秒）。测试会调短。
@export var hold_seconds: float = 6.0
## 画面切断后黑多久再交还画面。
@export var cut_black_seconds: float = 0.35
## 盖在世界之上、对话框之下。
@export var canvas_layer: int = 60

const SKY_TOP := Color(0.93, 0.55, 0.32)
const SKY_BOTTOM := Color(0.98, 0.78, 0.5)
const WALL_COLOR := Color(0.22, 0.17, 0.16)
const FIGURE_COLOR := Color(0.1, 0.07, 0.08)
const BRANCH_COLOR := Color(0.16, 0.1, 0.1)
const BLOSSOM_COLOR := Color(0.95, 0.62, 0.66)

var _layer: CanvasLayer = null


func _perform() -> void:
	_build()
	var root := _layer.get_node(^"Root") as Control
	var tween := create_tween()
	tween.tween_property(root, "modulate:a", 1.0, fade_in_seconds)
	await tween.finished
	await get_tree().create_timer(hold_seconds).timeout
	if not is_playing():
		return  # 中途被 skip()
	# 硬切：整幅画面一下子没了，只剩黑。
	(_layer.get_node(^"Root/Picture") as Control).visible = false
	await get_tree().create_timer(cut_black_seconds).timeout
	if not is_playing():
		return
	_teardown()
	finish()


func skip() -> void:
	_teardown()
	super.skip()


func is_showing_picture() -> bool:
	return _layer != null


func _build() -> void:
	_teardown()
	_layer = CanvasLayer.new()
	_layer.name = "WallMemoryLayer"
	_layer.layer = canvas_layer
	add_child(_layer)
	var size := get_viewport().get_visible_rect().size
	var root := Control.new()
	root.name = "Root"
	root.size = size
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.modulate.a = 0.0
	_layer.add_child(root)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = size
	root.add_child(black)
	var picture := Control.new()
	picture.name = "Picture"
	picture.size = size
	root.add_child(picture)
	_add_sky(picture, size)
	var wall_top := size.y * 0.62
	var wall := ColorRect.new()
	wall.color = WALL_COLOR
	wall.position = Vector2(0.0, wall_top)
	wall.size = Vector2(size.x, size.y - wall_top)
	picture.add_child(wall)
	var art := Node2D.new()
	picture.add_child(art)
	_add_branch(art, size)
	_add_seated_figure(art, Vector2(size.x * 0.55, wall_top))


func _add_sky(parent: Control, size: Vector2) -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, SKY_TOP)
	gradient.set_color(1, SKY_BOTTOM)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.5, 0.0)
	texture.fill_to = Vector2(0.5, 1.0)
	var sky := TextureRect.new()
	sky.texture = texture
	sky.size = size
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	parent.add_child(sky)
	var sun := Polygon2D.new()
	sun.color = Color(1.0, 0.9, 0.7, 0.85)
	sun.polygon = _circle(Vector2(size.x * 0.78, size.y * 0.5), 70.0)
	parent.add_child(sun)


func _add_branch(parent: Node2D, size: Vector2) -> void:
	var branch := Polygon2D.new()
	branch.color = BRANCH_COLOR
	branch.polygon = PackedVector2Array([
		Vector2(0.0, size.y * 0.18), Vector2(size.x * 0.42, size.y * 0.3),
		Vector2(size.x * 0.42, size.y * 0.32), Vector2(0.0, size.y * 0.24)])
	parent.add_child(branch)
	for i in 7:
		var blossom := Polygon2D.new()
		blossom.color = BLOSSOM_COLOR
		var t := float(i) / 6.0
		var center := Vector2(size.x * 0.4 * t + 20.0, size.y * (0.2 + 0.1 * t) + (i % 2) * 18.0)
		blossom.polygon = _circle(center, 12.0)
		parent.add_child(blossom)


## 坐在墙头的女人：身子朝右（墙外），一条腿跨过去垂在墙外。只是剪影。
func _add_seated_figure(parent: Node2D, seat: Vector2) -> void:
	var body := Polygon2D.new()
	body.color = FIGURE_COLOR
	body.polygon = PackedVector2Array([
		seat + Vector2(-34, 0), seat + Vector2(-26, -96), seat + Vector2(-8, -120),
		seat + Vector2(14, -118), seat + Vector2(26, -92), seat + Vector2(30, 0)])
	parent.add_child(body)
	var head := Polygon2D.new()
	head.color = FIGURE_COLOR
	head.polygon = _circle(seat + Vector2(4, -142), 20.0)
	parent.add_child(head)
	var bun := Polygon2D.new()  # 发髻 + 簪
	bun.color = FIGURE_COLOR
	bun.polygon = PackedVector2Array([
		seat + Vector2(-14, -160), seat + Vector2(-34, -172), seat + Vector2(-8, -168)])
	parent.add_child(bun)
	var leg := Polygon2D.new()  # 跨到墙外那条腿
	leg.color = FIGURE_COLOR
	leg.polygon = PackedVector2Array([
		seat + Vector2(10, -4), seat + Vector2(64, 6), seat + Vector2(70, 78),
		seat + Vector2(54, 80), seat + Vector2(48, 20), seat + Vector2(8, 10)])
	parent.add_child(leg)


func _circle(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 20:
		var angle := TAU * float(i) / 20.0
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return points


func _teardown() -> void:
	if _layer != null:
		_layer.queue_free()
		_layer = null
