extends CanvasLayer
## 窥视式回忆画面：把一段回忆小场景（PackedScene）铺满游戏区，前景的洞和后面的
## 场景分两层、按不同幅度一起微微晃动——离眼睛近的前景晃得多，远处的场景晃得
## 少，用视差做出“前景和后面不在一个深度上”的纵深感。
##
## 职责边界：只管显示、晃动和“玩家想离开”这一个输入。不锁玩家、不做淡入淡出、
## 不写剧情状态——那些是调用方（关卡 StoryDirector）的事。离开键按下时只发
## `dismiss_requested`，真正关掉由调用方在黑幕后调 `close()`。
##
## 小场景约定：根节点是 Node2D，坐标是 PSD 画布像素（左上角为原点），下面两个
## 子节点——`Scene`（背景 + 人物骨骼）、`Foreground`（前景洞）。缺哪个，哪层就
## 不晃。层号 45：在关卡画面之上、影院边框（FrameBars, 50）之下，所以上下超出
## 游戏区的部分自然被边框盖住；对白框（60）和全屏黑幕（95）都能盖在它上面。
## 小场景里的 z_index 和本层的提示文字共用一个画布层，所以「按 E 返回」的 Hint
## 设成 z_index 1000，小场景里的图层（含前景洞 100）都要低于它，否则会盖住提示。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

signal dismiss_requested

## 小场景的 PSD 画布尺寸。按宽度缩放到铺满游戏区。
@export var source_canvas_size: Vector2 = Vector2(2944.0, 1296.0)
## 游戏区高度（不含上下影院边框），和 FrameBars.gameplay_height 一致。
@export var gameplay_height: float = 648.0

@export_group("Sway")
## 晃动幅度，单位是 PSD 画布像素（屏幕上约为一半）。
@export var sway_amplitude: Vector2 = Vector2(16.0, 9.0)
## 晃动快慢的整体倍率。
@export_range(0.05, 3.0, 0.05) var sway_speed: float = 1.0
## 前景洞跟随晃动的比例：离眼睛近，晃得多。
@export_range(0.0, 2.0, 0.05) var foreground_factor: float = 1.0
## 后面场景跟随晃动的比例：离得远，晃得少。
@export_range(0.0, 2.0, 0.05) var scene_factor: float = 0.3
## 两层各自围绕画面中心放大一点，晃动时边缘不会露出底色。
@export_range(1.0, 1.2, 0.005) var overscan: float = 1.03

@export_group("Dismiss")
## 按下其中任一动作即请求离开（上升沿，按住不算）。
@export var dismiss_actions: Array[StringName] = [&"interact", &"ui_accept"]
## 打开后至少看这么久才响应离开键。
@export var min_view_seconds: float = 0.8
@export var hint_text: String = "按 E 返回"
## 提示文字淡入所用秒数。
@export var hint_fade_seconds: float = 0.6

@onready var _backdrop: ColorRect = $Backdrop
@onready var _stage: Node2D = $Stage
@onready var _hint: Label = $Hint

var _content: Node2D = null
var _scene_layer: Node2D = null
var _foreground_layer: Node2D = null
var _time: float = 0.0
var _view_time: float = 0.0
var _held: bool = true
var _dismiss_sent: bool = false
## 关掉时离开键不响应、提示不出现（调用方在放对白时关掉，放完再打开）。
var _dismiss_enabled: bool = true
var _enabled_time: float = 0.0


func _ready() -> void:
	visible = false
	_hint.text = hint_text
	_hint.modulate.a = 0.0
	get_viewport().size_changed.connect(_layout)
	_layout()


func _process(delta: float) -> void:
	if _content == null:
		return
	_time += delta * sway_speed
	_view_time += delta
	if _dismiss_enabled:
		_enabled_time += delta
	_apply_sway()
	_poll_dismiss()
	if _can_dismiss() and not _dismiss_sent:
		_hint.modulate.a = minf(1.0, _hint.modulate.a + delta / maxf(hint_fade_seconds, 0.01))


# --- Public API ----------------------------------------------------------------

## 换上一段回忆并显示。已有内容会先被移除。
func open(vignette: PackedScene) -> void:
	close()
	if vignette == null:
		push_warning("MemoryPeepView: open() 收到空场景。")
		return
	_content = vignette.instantiate() as Node2D
	if _content == null:
		push_error("MemoryPeepView: 回忆场景的根节点必须是 Node2D。")
		return
	_stage.add_child(_content)
	_scene_layer = _content.get_node_or_null(^"Scene") as Node2D
	_foreground_layer = _content.get_node_or_null(^"Foreground") as Node2D
	_time = 0.0
	_view_time = 0.0
	_enabled_time = 0.0
	_dismiss_sent = false
	_dismiss_enabled = true
	# 打开那一下的按键还按着时，要先松开才算新的一次。
	_held = _is_dismiss_pressed()
	_hint.modulate.a = 0.0
	_apply_sway()
	visible = true


## 移除当前回忆并隐藏。没打开时调用也安全。
func close() -> void:
	if _content != null:
		_content.queue_free()
	_content = null
	_scene_layer = null
	_foreground_layer = null
	_dismiss_sent = false
	visible = false


func is_open() -> bool:
	return _content != null


func is_dismiss_requested() -> bool:
	return _dismiss_sent


## 开 / 关离开键和「按 E 返回」提示。每次 open() 都会恢复成开。重新打开时那一下
## 还按着的键（比如刚跳过最后一句对白）要先松开才算。`request_dismiss()` 不受影响。
func set_dismiss_enabled(enabled: bool) -> void:
	if enabled == _dismiss_enabled:
		return
	_dismiss_enabled = enabled
	_enabled_time = 0.0
	_held = _is_dismiss_pressed()
	if not enabled:
		_hint.modulate.a = 0.0


func is_dismiss_enabled() -> bool:
	return _dismiss_enabled


## 「按 E 返回」提示现在的不透明度（测试用）。
func get_hint_alpha() -> float:
	return _hint.modulate.a


## 请求离开（离开键和测试都走这里）。每次打开只发一次。
func request_dismiss() -> void:
	if _content == null or _dismiss_sent:
		return
	_dismiss_sent = true
	_hint.modulate.a = 0.0
	dismiss_requested.emit()


func get_content() -> Node2D:
	return _content


func get_scene_layer() -> Node2D:
	return _scene_layer


func get_foreground_layer() -> Node2D:
	return _foreground_layer


# --- Internal -------------------------------------------------------------------

func _layout() -> void:
	var canvas := get_viewport().get_visible_rect().size
	_backdrop.position = Vector2.ZERO
	_backdrop.size = canvas
	var bar := maxf((canvas.y - gameplay_height) * 0.5, 0.0)
	var stage_scale := canvas.x / maxf(source_canvas_size.x, 1.0)
	_stage.position = Vector2(0.0, bar + (gameplay_height - source_canvas_size.y * stage_scale) * 0.5)
	_stage.scale = Vector2(stage_scale, stage_scale)
	_hint.position = Vector2(0.0, bar + gameplay_height - _hint.size.y - 16.0)
	_hint.size.x = canvas.x


func _apply_sway() -> void:
	var t := _time
	# 几条不成整数倍的正弦叠在一起，近似手持时缓慢、不规律的晃动。
	var nx := sin(t * TAU * 0.13) * 0.6 + sin(t * TAU * 0.29 + 1.3) * 0.3 + sin(t * TAU * 0.71 + 0.4) * 0.1
	var ny := sin(t * TAU * 0.11 + 2.1) * 0.6 + sin(t * TAU * 0.23 + 0.7) * 0.3 + sin(t * TAU * 0.61 + 2.9) * 0.1
	var offset := Vector2(nx * sway_amplitude.x, ny * sway_amplitude.y)
	_place_layer(_scene_layer, offset * scene_factor)
	_place_layer(_foreground_layer, offset * foreground_factor)


func _place_layer(layer: Node2D, offset: Vector2) -> void:
	if layer == null:
		return
	var center := source_canvas_size * 0.5
	layer.scale = Vector2(overscan, overscan)
	layer.position = center * (1.0 - overscan) + offset


func _poll_dismiss() -> void:
	var pressed := _is_dismiss_pressed()
	if pressed and not _held and _can_dismiss():
		request_dismiss()
	_held = pressed


## 打开后看够 min_view_seconds、离开键开着，且重新打开后至少过了一小会儿。
func _can_dismiss() -> bool:
	return _dismiss_enabled and _view_time >= min_view_seconds and _enabled_time >= 0.2


func _is_dismiss_pressed() -> bool:
	for action: StringName in dismiss_actions:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			return true
	return false
