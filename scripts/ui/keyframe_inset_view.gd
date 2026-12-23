extends CanvasLayer
## 关键帧画中画：在关卡画面上方弹出一张带框的插画，按顺序放几张关键帧，
## 帧与帧之间交叉淡化（后一帧盖在前一帧上慢慢浮出来）。
##
## 职责边界：只管显示和淡入淡出。不锁玩家、不接输入、不写剧情状态——
## 什么时候开、看完配什么字幕、什么时候收，都是调用方（关卡 StoryDirector）的事。
##
##     await view.play()   # 淡入第一帧 → 停 → 逐帧交叉淡化，最后一帧完全浮出后返回
##     ...                 # 调用方配字幕等
##     await view.close()  # 淡出
##
## 位置：横向居中；纵向按 PSD 里画中画的位置（画布 1080 高）换算到游戏区，
## 缩放与关卡美术一致（0.6）——与 fragment_inset_view 同一套换算。
## 层号 45：在关卡画面之上、影院边框（50）之下，对白框（60）能盖在它上面。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

signal frame_shown(index: int)

## 按顺序播放的关键帧（同尺寸）。
@export var frames: Array[Texture2D] = []

@export_group("Layout")
## PSD 画布像素 → 游戏区像素的缩放（关卡美术都是 0.6）。
@export var source_scale: float = 0.6
## 画中画顶边在 PSD 画布里的 y（1080 高的画布）。
@export var source_top_y: float = 86.0
## 游戏区高度（不含上下影院边框），和 FrameBars.gameplay_height 一致。
@export var gameplay_height: float = 648.0

@export_group("Timing")
## 整块画中画淡入 / 淡出。
@export_range(0.0, 3.0, 0.01, "suffix:s") var fade_seconds: float = 0.4
## 每一帧（除最后一帧）完全显示后停多久，才开始换下一帧。
@export_range(0.0, 10.0, 0.05, "suffix:s") var hold_seconds: float = 1.6
## 两帧之间交叉淡化的用时。
@export_range(0.0, 5.0, 0.05, "suffix:s") var crossfade_seconds: float = 1.2

@onready var _root: Control = $Root
@onready var _backdrop: ColorRect = $Root/Backdrop
@onready var _back: TextureRect = $Root/Back
@onready var _front: TextureRect = $Root/Front

var _open: bool = false
var _index: int = -1
var _tween: Tween = null


func _ready() -> void:
	_root.visible = false
	_root.modulate.a = 0.0


func is_open() -> bool:
	return _open


## 当前完全显示的那一帧（交叉淡化期间仍是前一帧）；没开时为 -1。
func get_frame_index() -> int:
	return _index


## 从第一帧放到最后一帧。可以 await：最后一帧完全浮出后返回。
func play() -> void:
	if frames.is_empty():
		return
	_open = true
	_index = 0
	_back.texture = frames[0]
	_front.texture = null
	_front.modulate.a = 0.0
	_layout()
	_root.visible = true
	await _tween_property(_root, ^"modulate:a", 1.0, fade_seconds)
	if not _open:
		return
	frame_shown.emit(0)
	for i in range(1, frames.size()):
		if hold_seconds > 0.0:
			await get_tree().create_timer(hold_seconds).timeout
		if not _open:
			return
		_front.texture = frames[i]
		await _tween_property(_front, ^"modulate:a", 1.0, crossfade_seconds)
		if not _open:
			return
		_back.texture = frames[i]
		_front.modulate.a = 0.0
		_index = i
		frame_shown.emit(i)


## 收起。可以 await：淡出完才返回。
func close() -> void:
	if not _open:
		return
	_open = false
	await _tween_property(_root, ^"modulate:a", 0.0, fade_seconds)
	if not _open:
		_root.visible = false
		_index = -1


func _layout() -> void:
	var canvas := get_viewport().get_visible_rect().size
	var bar := maxf((canvas.y - gameplay_height) * 0.5, 0.0)
	var size := frames[0].get_size() * source_scale
	var pos := Vector2((canvas.x - size.x) * 0.5, bar + source_top_y * source_scale)
	for rect: TextureRect in [_back, _front]:
		rect.position = pos
		rect.size = size
	_backdrop.position = Vector2.ZERO
	_backdrop.size = canvas


func _tween_property(target: Object, property: NodePath, value: float, seconds: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if seconds <= 0.0:
		target.set_indexed(property, value)
		return
	_tween = create_tween()
	_tween.tween_property(target, property, value, seconds)
	await _tween.finished
