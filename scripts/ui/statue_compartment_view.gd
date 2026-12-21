extends CanvasLayer
## courtyard_02 石像暗格的画中画（PSD「第2次循环（主屋）」）：
##   ① 点眉心机关（外圈一道微微发光的提示圈）→ ② 下巴机关向下滑开、停在下面
##   （不消失，2026-12-20 用户改），露出里面的暗格 → 点暗格里的纸卷
##   → 发 `scroll_taken`，由调用方衔接药圃笔记。
## 下巴滑到底会伸出画框下沿，`Frame` 开了 clip_contents 把它裁掉。
##
## 职责边界：只管显示、机关动画，以及画中画里的鼠标点击 / 离开键。不锁玩家、
## 不写剧情状态——锁输入由石像交互物（`statue_compartment_spot.gd`）管，Flag 由
## 关卡 StoryDirector 管。拿纸卷 / 想离开都只发信号，关掉由调用方调 `close()`。
##
## 位置与 `fragment_inset_view.gd` 一致：横向居中，纵向按 PSD 里画中画的位置
## （画布 y=118，1080 高）换算到游戏区，缩放 0.6。`Frame` 下的子节点都用 PSD
## 像素（相对「石像」图层左上角）摆放，素材位置见
## `assets/art/sprites/interactables/courtyard_02/statue_compartment/statue_compartment_layout.json`。
## 层号 45：在关卡画面之上、影院边框（FrameBars, 50）之下，对白框（60）能盖在它上面。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

signal brow_pressed ## 眉心机关被按下（下巴随后开始下滑）
signal compartment_opened ## 下巴滑走、暗格露出来，纸卷可以点了
signal scroll_taken ## 点了暗格里的纸卷
signal leave_requested ## 玩家按了离开键

## PSD 画布像素 → 游戏区像素的缩放（关卡美术都是 0.6）。
@export var source_scale: float = 0.6
## 画中画（「石像」图层）顶边在 PSD 画布里的 y（1080 高的画布）。
@export var source_top_y: float = 118.0
## 游戏区高度（不含上下影院边框），和 FrameBars.gameplay_height 一致。
@export var gameplay_height: float = 648.0
## 打开后至少看这么久才响应点击 / 离开，免得打开它的那一下顺手就触发了。
@export var min_view_seconds: float = 0.35
@export var fade_seconds: float = 0.18

@export_group("机关动画（占位手感）")
## 眉心机关按下去的时长，按下后保持缩小、变暗。
@export var brow_press_seconds: float = 0.12
@export var brow_pressed_scale: float = 0.82
@export var brow_pressed_tint: Color = Color(0.62, 0.62, 0.62, 1.0)
## 按下眉心后提示光圈淡掉的时长（光圈本身的颜色 / 大小 / 呼吸在 BrowGlow 的材质里调）。
@export var brow_glow_fade_seconds: float = 0.3
## 按下眉心后停多久下巴才开始动。
@export var chin_delay_seconds: float = 0.25
## 下巴向下滑的距离（PSD 像素）和时长，滑完停在那里。110：纸卷整卷露出来，
## 下唇贴在纸卷下面（2026-12-20 用户从 125 调高）。改了要同步 ScrollHotspot 的下沿。
@export var chin_drop_pixels: float = 110.0
@export var chin_drop_seconds: float = 0.9
@export_group("")

## 按下其中任一动作即离开画中画（上升沿，按住不算）。
@export var leave_actions: Array[StringName] = [&"interact", &"ui_cancel"]
## 占位提示文案。
@export var hint_text: String = "鼠标点击查看 · 按 E 离开"

@onready var _root: Control = $Root
@onready var _backdrop: ColorRect = $Root/Backdrop
@onready var _frame: Control = $Root/Frame
@onready var _statue: TextureRect = $Root/Frame/Statue
@onready var _chin: TextureRect = $Root/Frame/ChinCover
@onready var _brow: TextureRect = $Root/Frame/BrowButton
@onready var _brow_glow: CanvasItem = $Root/Frame/BrowGlow
@onready var _brow_hotspot: Control = $Root/Frame/BrowHotspot
@onready var _scroll_hotspot: Control = $Root/Frame/ScrollHotspot
@onready var _hint: Label = $Root/Hint
## 下巴开始下滑时放的石头摩擦声（录音，见 `assets/audio/sfx/stone/SOURCES.md`）。没有就不响。
@onready var _chin_sound: AudioStreamPlayer = get_node_or_null(^"ChinSlideSound") as AudioStreamPlayer

var _open: bool = false
var _view_time: float = 0.0
## 打开时离开键可能还按着（就是那一下 E 打开的）：先等它松开，再认新的按下。
var _held: bool = true
var _brow_down: bool = false
var _revealed: bool = false
var _scroll_sent: bool = false
var _leave_sent: bool = false
var _chin_home: Vector2 = Vector2.ZERO
var _fade_tween: Tween = null
var _mechanism_tween: Tween = null


func _ready() -> void:
	_root.visible = false
	_root.modulate.a = 0.0
	_hint.text = hint_text
	_chin_home = _chin.position
	_brow.pivot_offset = _brow.size * 0.5
	_brow_hotspot.gui_input.connect(_on_brow_gui_input)
	_scroll_hotspot.gui_input.connect(_on_scroll_gui_input)
	_apply_state(false)
	set_process(false)


func is_open() -> bool:
	return _open


## 暗格是否已经露出来（下巴滑走、纸卷可点）。
func is_revealed() -> bool:
	return _revealed


func is_brow_pressed() -> bool:
	return _brow_down


## 弹出画中画。`revealed` = 暗格之前已经打开过：直接摆成打开的样子。
func open(revealed: bool = false) -> void:
	_kill_mechanism()
	_apply_state(revealed)
	_layout()
	_view_time = 0.0
	_held = true
	_scroll_sent = false
	_leave_sent = false
	if _open:
		return
	_open = true
	_root.visible = true
	set_process(true)
	_fade_to(1.0)


## 收起。可以 await：淡出完才返回。机关动画没放完就停在原地，下次 open() 重新摆状态。
func close() -> void:
	if not _open:
		return
	_open = false
	set_process(false)
	_kill_mechanism()
	await _fade_to(0.0).finished
	if not _open:
		_root.visible = false


## 按眉心机关（测试 / 别的输入源也可以直接调）。只按得下去一次。
func press_brow() -> void:
	if not _open or _brow_down:
		return
	_brow_down = true
	_set_hotspot_enabled(_brow_hotspot, false)
	brow_pressed.emit()
	_kill_mechanism()
	_mechanism_tween = create_tween()
	_mechanism_tween.tween_property(_brow, "scale", Vector2.ONE * brow_pressed_scale, brow_press_seconds)
	_mechanism_tween.parallel().tween_property(_brow, "modulate", brow_pressed_tint, brow_press_seconds)
	_mechanism_tween.parallel().tween_property(_brow_glow, "modulate:a", 0.0, brow_glow_fade_seconds)
	_mechanism_tween.tween_interval(chin_delay_seconds)
	_mechanism_tween.tween_callback(_play_chin_sound)
	_mechanism_tween.tween_property(_chin, "position:y", _chin_home.y + chin_drop_pixels,
		chin_drop_seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_mechanism_tween.tween_callback(_finish_reveal)


## 点暗格里的纸卷（测试 / 别的输入源也可以直接调）。暗格没露出来不算；只发一次，直到下次 open()。
func take_scroll() -> void:
	if not _open or not _revealed or _scroll_sent:
		return
	_scroll_sent = true
	_set_hotspot_enabled(_scroll_hotspot, false)
	scroll_taken.emit()


## 离开画中画（测试 / 别的输入源也可以直接调）。拿了纸卷之后不再响应。
func request_leave() -> void:
	if not _open or _leave_sent or _scroll_sent:
		return
	_leave_sent = true
	leave_requested.emit()


func _process(delta: float) -> void:
	_view_time += delta
	var pressed := false
	for action: StringName in leave_actions:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			pressed = true
			break
	# 手动认上升沿：godot-ai 注入的是按住状态，is_action_just_pressed 收不到。
	if not pressed:
		_held = false
	elif not _held:
		_held = true
		if _view_time >= min_view_seconds:
			request_leave()


func _on_brow_gui_input(event: InputEvent) -> void:
	if not _is_left_press(event):
		return
	_brow_hotspot.accept_event()
	if _view_time >= min_view_seconds:
		press_brow()


func _on_scroll_gui_input(event: InputEvent) -> void:
	if not _is_left_press(event):
		return
	_scroll_hotspot.accept_event()
	if _view_time >= min_view_seconds:
		take_scroll()


func _is_left_press(event: InputEvent) -> bool:
	var mouse := event as InputEventMouseButton
	return mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT


func _finish_reveal() -> void:
	_chin.position.y = _chin_home.y + chin_drop_pixels
	_brow_glow.visible = false
	_revealed = true
	_set_hotspot_enabled(_scroll_hotspot, true)
	compartment_opened.emit()


## 一次摆好机关状态，不放动画（打开画中画 / 读档后用）。
func _apply_state(revealed: bool) -> void:
	_brow_down = revealed
	_revealed = revealed
	_brow.scale = Vector2.ONE * (brow_pressed_scale if revealed else 1.0)
	_brow.modulate = brow_pressed_tint if revealed else Color.WHITE
	_brow_glow.visible = not revealed
	_brow_glow.modulate.a = 1.0
	_chin.position = _chin_home + Vector2(0.0, chin_drop_pixels if revealed else 0.0)
	_set_hotspot_enabled(_brow_hotspot, not revealed)
	_set_hotspot_enabled(_scroll_hotspot, revealed)


func _set_hotspot_enabled(hotspot: Control, enabled: bool) -> void:
	hotspot.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE


func _kill_mechanism() -> void:
	if _mechanism_tween != null and _mechanism_tween.is_valid():
		_mechanism_tween.kill()
	_mechanism_tween = null
	# 机关停在半路（滑到一半就离开），声音也跟着停。
	if _chin_sound != null and _chin_sound.playing:
		_chin_sound.stop()


## 石头摩擦声在下巴起滑的同一刻开始；素材 0.9 秒处那下“落定”对着下巴滑到底。
func _play_chin_sound() -> void:
	if _chin_sound != null and _chin_sound.stream != null:
		_chin_sound.play()


## 测试用：石头摩擦声是不是正在放。
func is_chin_sound_playing() -> bool:
	return _chin_sound != null and _chin_sound.playing


func _layout() -> void:
	var canvas := get_viewport().get_visible_rect().size
	var bar := maxf((canvas.y - gameplay_height) * 0.5, 0.0)
	var size := Vector2.ZERO
	if _statue.texture != null:
		size = _statue.texture.get_size() * source_scale
	_frame.scale = Vector2.ONE * source_scale
	_frame.position = Vector2((canvas.x - size.x) * 0.5, bar + source_top_y * source_scale)
	_backdrop.position = Vector2.ZERO
	_backdrop.size = canvas
	_hint.position = Vector2(_frame.position.x, _frame.position.y + size.y + 10.0)
	_hint.size = Vector2(size.x, 28.0)


func _fade_to(alpha: float) -> Tween:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_root, "modulate:a", alpha, fade_seconds)
	return _fade_tween
