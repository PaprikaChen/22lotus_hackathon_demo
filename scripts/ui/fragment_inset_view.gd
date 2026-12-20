extends CanvasLayer
## 箱子碎片的画中画：在关卡画面上方弹出一张带框的插画（PSD 里的「画中画」图层），
## 让玩家看清这块碎片是箱子的哪一块；再按一下就把它收进梦奁。
##
## 职责边界：只管显示、淡入淡出和“玩家确认收下”这一个输入。不锁玩家、不写
## 剧情状态——锁输入由拾取物（`box_fragment_pickup.gd`）管，Flag / 梦奁由关卡
## StoryDirector 管。确认时只发 `collect_requested`，关掉由调用方调 `close()`。
##
## 位置：横向居中；纵向按 PSD 里画中画的位置（画布 y=160，1080 高）换算到游戏区，
## 缩放与关卡美术一致（PSD 画布 1080 高 → 游戏区 648 高，即 0.6）。
## 层号 45：在关卡画面之上、影院边框（FrameBars, 50）之下，对白框（60）能盖在它上面。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

signal collect_requested

## PSD 画布像素 → 游戏区像素的缩放（关卡美术都是 0.6）。
@export var source_scale: float = 0.6
## 画中画顶边在 PSD 画布里的 y（1080 高的画布）。
@export var source_top_y: float = 160.0
## 游戏区高度（不含上下影院边框），和 FrameBars.gameplay_height 一致。
@export var gameplay_height: float = 648.0
## 打开后至少看这么久才响应确认，免得打开它的那一下顺手就收了。
@export var min_view_seconds: float = 0.35
@export var fade_seconds: float = 0.18
## 按下其中任一动作即确认收下（上升沿，按住不算）。鼠标左键点画面也算。
@export var confirm_actions: Array[StringName] = [&"interact", &"ui_accept"]
@export var hint_text: String = "按 E 或点击收进梦奁"

@onready var _root: Control = $Root
@onready var _backdrop: ColorRect = $Root/Backdrop
@onready var _inset: TextureRect = $Root/Inset
@onready var _hint: Label = $Root/Hint

var _open: bool = false
var _view_time: float = 0.0
## 打开时确认键可能还按着（就是那一下打开的）：先等它松开，再认新的按下。
var _held: bool = true
var _request_sent: bool = false
var _tween: Tween = null


func _ready() -> void:
	_root.visible = false
	_root.modulate.a = 0.0
	_hint.text = hint_text
	set_process(false)


func is_open() -> bool:
	return _open


## 弹出这张画中画。已经开着就只换图。
func open(texture: Texture2D) -> void:
	_inset.texture = texture
	_layout()
	_view_time = 0.0
	_held = true
	_request_sent = false
	if _open:
		return
	_open = true
	_root.visible = true
	set_process(true)
	_fade_to(1.0)


## 收起。可以 await：淡出完才返回。
func close() -> void:
	if not _open:
		return
	_open = false
	set_process(false)
	await _fade_to(0.0).finished
	if not _open:
		_root.visible = false


## 确认收下（测试 / 别的输入源也可以直接调）。只发一次，直到下次 open()。
func request_collect() -> void:
	if not _open or _request_sent:
		return
	_request_sent = true
	collect_requested.emit()


func _process(delta: float) -> void:
	_view_time += delta
	var pressed := false
	for action: StringName in confirm_actions:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			pressed = true
			break
	# 手动认上升沿：godot-ai 注入的是按住状态，is_action_just_pressed 收不到。
	if not pressed:
		_held = false
	elif not _held:
		_held = true
		if _view_time >= min_view_seconds:
			request_collect()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	var mouse := event as InputEventMouseButton
	if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		if _view_time >= min_view_seconds:
			request_collect()


func _layout() -> void:
	var canvas := get_viewport().get_visible_rect().size
	var bar := maxf((canvas.y - gameplay_height) * 0.5, 0.0)
	var size := Vector2.ZERO
	if _inset.texture != null:
		size = _inset.texture.get_size() * source_scale
	_inset.size = size
	_inset.position = Vector2((canvas.x - size.x) * 0.5, bar + source_top_y * source_scale)
	_backdrop.position = Vector2.ZERO
	_backdrop.size = canvas
	_hint.position = Vector2(_inset.position.x, _inset.position.y + size.y + 10.0)
	_hint.size = Vector2(size.x, 28.0)


func _fade_to(alpha: float) -> Tween:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_root, "modulate:a", alpha, fade_seconds)
	return _tween
