extends Cutscene
## 站上拼好的箱子后的「前半段记忆」（c03 回程墙下）（闪回第 3 级，无对白）。
##
## 用户 2026-12-23 的逐帧动画「妈妈跳墙假回忆.psd」，17 帧：墙头的背影 → 推近 → 侧过脸、
## 嘴角一扬 → 转回去 → 往墙外落下去 → 空了的夕阳 → 墙和树，一片叶子落地。
## 慢慢亮起 → 逐帧硬切 → 最后画面硬切断。节点演出时现建、演完即删，场景里只挂这一个 Node。
##
## 省内存（17 张整幅图全放进显存要 247 MB）：
##   · 所有帧共用一张夕阳底，每帧只存和底图不同的那块线稿；第 7 帧 = 第 6 帧 + 一张嘴的
##     小图；第 13–17 帧 = 同一张树和墙 + 一片叶子。素材由 tools/split_wall_memory_psd.py 拆。
##   · 边放边读：后台线程提前读下一帧，内存里只留当前帧和下一帧，换过去就放掉上一帧。
##   · 贴图只写路径，不 preload、不进 .tscn，所以进 c03 时一张都不占。
##
## 只管表现（Cutscene 规则）：不写 Flag，不解锁信物。

## 换到第几帧（1 起，和 PSD 图层名一致）。
signal frame_shown(number: int)

## 亮起用时。
@export var fade_in_seconds: float = 0.8
## 每一帧停多久（秒），依次是 PSD 的 1–17。默认约 10 秒，节奏终稿归用户。
@export var frame_seconds: PackedFloat32Array = PackedFloat32Array([
	1.2, 0.5, 0.5, 0.4, 0.9, # 墙头背影，一步步推近
	0.8, 0.9, 0.6, # 侧过脸、嘴角一扬、转回去
	0.16, 0.14, 0.14, 0.9, # 落下去，画面空了
	0.45, 0.3, 0.3, 0.3, 1.2, # 叶子落地
])
## 整段快慢，2 = 快一倍。测试会调大。
@export var playback_speed: float = 1.0
## 画面切断后黑多久再交还画面。
@export var cut_black_seconds: float = 0.35
## 盖在世界之上、对话框之下。
@export var canvas_layer: int = 60
## 游戏区（不含上下影院边框），画面放在这一块里。
@export var gameplay_size: Vector2 = Vector2(1472.0, 648.0)

const ART_DIR := "res://assets/art/cg/wall_memory/"
const BACKDROP := "backdrop"
## 每一帧在夕阳底上叠哪几张，先画的在下面。第 12 帧就是空的底。
const FRAMES: Array[Array] = [
	["figure_01"], ["figure_02"], ["figure_03"], ["figure_04"], ["figure_05"],
	["figure_06"], ["figure_06", "smile"], ["figure_08"],
	["figure_09"], ["figure_10"], ["figure_11"], [],
	["tree_wall", "leaf_13"], ["tree_wall", "leaf_14"], ["tree_wall", "leaf_15"],
	["tree_wall", "leaf_16"], ["tree_wall", "leaf_17"],
]
## 每张图在游戏区里的位置（拆图脚本打印的）。
const RECTS := {
	"figure_01": Rect2(317.44, 57.00, 831.11, 541.20),
	"figure_02": Rect2(168.62, 20.40, 1125.15, 627.60),
	"figure_03": Rect2(29.40, 4.20, 1329.18, 643.80),
	"figure_04": Rect2(9.60, 0.00, 988.93, 648.00),
	"figure_05": Rect2(0.00, 0.00, 979.93, 648.00),
	"figure_06": Rect2(0.00, 0.00, 873.72, 648.00),
	"figure_08": Rect2(0.00, 0.00, 980.53, 648.00),
	"figure_09": Rect2(5.40, 83.40, 888.72, 564.60),
	"figure_10": Rect2(0.00, 210.00, 870.12, 438.00),
	"figure_11": Rect2(43.81, 398.40, 775.31, 249.60),
	"smile": Rect2(726.70, 228.60, 36.00, 15.00),
	"tree_wall": Rect2(80.41, 0.00, 1073.55, 645.00),
	"leaf_13": Rect2(631.89, 130.80, 40.81, 58.80),
	"leaf_14": Rect2(666.69, 249.60, 35.40, 88.80),
	"leaf_15": Rect2(631.89, 383.40, 37.21, 79.20),
	"leaf_16": Rect2(561.08, 516.00, 84.01, 42.00),
	"leaf_17": Rect2(489.67, 586.20, 106.81, 33.00),
}

var _layer: CanvasLayer = null
var _picture: Control = null
var _backdrop: TextureRect = null
## 叠在底图上的两层。用 Sprite2D：Control 会把坐标取整，线稿会和底图错开半个像素。
var _slots: Array[Sprite2D] = []
## 已经读好的图：只有底图、当前帧、下一帧。
var _textures: Dictionary = {}
## 正在后台读的图。
var _pending: Dictionary = {}
## 提前读后面几帧。
var _preload_ahead: int = 1


func _perform() -> void:
	_build()
	_request([BACKDROP])
	_request(_get_layers(0))
	if not await _wait_loaded([BACKDROP]) or not await _show_frame(0):
		return
	var root := _layer.get_node(^"Root") as Control
	var tween := create_tween()
	tween.tween_property(root, "modulate:a", 1.0, fade_in_seconds / playback_speed)
	await tween.finished
	for i in _get_frame_count():
		if i > 0 and not await _show_frame(i):
			return
		var seconds := frame_seconds[i] if i < frame_seconds.size() else 0.3
		await get_tree().create_timer(seconds / playback_speed).timeout
		if not is_playing():
			return  # 中途被 skip()
	# 硬切：整幅画面一下子没了，只剩黑。
	_picture.visible = false
	await get_tree().create_timer(cut_black_seconds).timeout
	if not is_playing():
		return
	_teardown()
	finish()


func skip() -> void:
	_teardown()
	super.skip()


func _exit_tree() -> void:
	_teardown()


func is_showing_picture() -> bool:
	return _layer != null


## 现在握着几张贴图（含底图和正在读的）。测试用来确认没有越积越多。
func get_held_texture_count() -> int:
	return _textures.size() + _pending.size()


## 换到第 index 帧（0 起），顺手开始读下一帧、放掉用不着的。返回 false = 中途被 skip()。
## 下一帧还没读完就在当前帧多停一会儿，不会闪空。
func _show_frame(index: int) -> bool:
	var names: Array = _get_layers(index)
	_request(names)
	if not await _wait_loaded(names):
		return false
	for i in _slots.size():
		var slot := _slots[i]
		slot.visible = i < names.size()
		slot.texture = _textures.get(names[i]) if slot.visible else null
		if slot.texture != null:
			var rect: Rect2 = _get_rect(names[i])
			slot.position = rect.position
			slot.scale = rect.size / slot.texture.get_size()
	var next: Array = []
	for i in range(index + 1, mini(index + 1 + _preload_ahead, _get_frame_count())):
		next.append_array(_get_layers(i))
	for loaded: String in _textures.keys():
		if loaded != BACKDROP and not names.has(loaded) and not next.has(loaded):
			_textures.erase(loaded)
	_request(next)
	frame_shown.emit(index + 1)
	return true


# --- 数据（真回忆继承本脚本，只换这几个） ------------------------------------------

func _get_frame_count() -> int:
	return FRAMES.size()


## 第 index 帧（0 起）在底图上叠哪几张，先画的在下面，最多两张。
func _get_layers(index: int) -> Array:
	return FRAMES[index]


func _get_rect(id: String) -> Rect2:
	return RECTS[id]


func _request(names: Array) -> void:
	for id: String in names:
		if _textures.has(id) or _pending.has(id):
			continue
		if ResourceLoader.load_threaded_request(_path(id), "Texture2D") == OK:
			_pending[id] = true
		else:
			_textures[id] = null
			push_error("WallMemory: 读不到 %s" % _path(id))


## 等这几张读完。返回 false = 中途被 skip()。
func _wait_loaded(names: Array) -> bool:
	for id: String in names:
		while _pending.has(id) and ResourceLoader.load_threaded_get_status(_path(id)) \
				== ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
			if not is_playing() or not is_inside_tree():
				return false
		if _pending.erase(id):
			_textures[id] = ResourceLoader.load_threaded_get(_path(id)) as Texture2D
			if id == BACKDROP:
				_backdrop.texture = _textures[id]
	return true


func _path(id: String) -> String:
	return ART_DIR + id + ".png"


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
	_picture = Control.new()
	_picture.name = "Picture"
	_picture.size = gameplay_size
	_picture.position = (size - gameplay_size) * 0.5
	_picture.clip_contents = true
	root.add_child(_picture)
	var backdrop := TextureRect.new()
	backdrop.name = "Backdrop"
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.size = gameplay_size
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.add_child(backdrop)
	_backdrop = backdrop
	for i in 2:
		var slot := Sprite2D.new()
		slot.centered = false
		_picture.add_child(slot)
		_slots.append(slot)


func _teardown() -> void:
	# 读了一半的也要取走，不然它会一直挂在加载器里不放。
	for id: String in _pending:
		ResourceLoader.load_threaded_get(_path(id))
	_pending.clear()
	_textures.clear()
	_slots.clear()
	_picture = null
	_backdrop = null
	if _layer != null:
		_layer.queue_free()
		_layer = null
