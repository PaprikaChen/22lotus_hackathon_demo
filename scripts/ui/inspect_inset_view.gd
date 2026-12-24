extends CanvasLayer
## 点选细看的画中画：一件物品的大图上有几处可调查区域，鼠标点哪里就看哪里的细节。
## interior_01 的书案（desk_inspect_view.tscn，点开药碗 / 药包各是另一张画中画：bowl_ / packets_inspect_view.tscn，
## 没打开的药包是 sealed_packet_view.tscn，脚本继承这个）
## 和母亲画像（portrait_inspect_view.tscn）共用。
##
## 场景约定（`Root/Frame` 下，全部用 PSD 画布像素摆放，画布 = 1472×648 的游戏区）：
##   Cover     可选。先盖着的样子（合上的画卷）；调用方调 `open_cover()` 展开成 Base。
##             Base 挂了 `scroll_unroll.gdshader` 就从天杆往下慢慢垂开，没挂就直接淡入。
##             下面可以放一个 `Press`（点击范围，里面同样是 Eye / Hand）：合着的时候点它发 `cover_pressed`。
##   Base      物品大图。
##   Hotspots  每个子节点一处可调查区域（矩形就是点击范围），里面的 Eye 是平时的
##             眼睛图标，Hand 是鼠标移上去时的手。
##   Details   与 Hotspots 里**同名**的细节图。没有同名细节图的区域，点了只发 `hotspot_pressed`，
##             由调用方决定打开什么（书案：再开一张画中画，期间这张 `pause_inspecting()`）。
##
## 职责边界：只管显示和画中画里的鼠标点击 / 离开键。不锁玩家、不写剧情状态，
## 离开只发 `leave_requested`，关掉由调用方调 `close()`。
## 层号 45：在关卡画面之上、影院边框（50）之下，对白框（60）能盖在它上面。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

signal detail_shown(id: StringName)
signal hotspot_pressed(id: StringName) ## 点了没有同名细节图的区域
signal cover_pressed ## 还合着的时候点了 Cover；要不要展开由调用方决定
signal leave_requested

## true = 细节图顶替大图，再点一下回到大图（药碗换角度）；
## false = 细节图留在大图旁边，几张可以同时在（画像的三处特写）。
@export var details_replace_base: bool = false
## 游戏区高度（不含上下影院边框），和 FrameBars.gameplay_height 一致。
@export var gameplay_height: float = 648.0
## 可以操作之后至少过这么久才响应点击 / 离开，免得打开它的那一下顺手就触发了。
@export var min_view_seconds: float = 0.35
@export var fade_seconds: float = 0.18
## 细节图浮出来的用时。
@export var swap_seconds: float = 0.35
@export_group("Unroll")
## 合着的画卷淡掉、换成卷着的两根轴。
@export_range(0.0, 3.0, 0.05, "suffix:s") var untie_seconds: float = 0.6
## 画像从上往下垂开。
@export_range(0.0, 8.0, 0.1, "suffix:s") var unroll_seconds: float = 2.8
@export_group("")
## 按下其中任一动作即离开（上升沿，按住不算）。
@export var leave_actions: Array[StringName] = [&"interact", &"ui_cancel"]

@onready var _root: Control = $Root
@onready var _backdrop: Control = $Root/Backdrop
@onready var _frame: Control = $Root/Frame
@onready var _base: Control = $Root/Frame/Base
@onready var _cover: Control = get_node_or_null(^"Root/Frame/Cover") as Control
@onready var _cover_press: Control = get_node_or_null(^"Root/Frame/Cover/Press") as Control
@onready var _hotspots: Control = $Root/Frame/Hotspots
@onready var _details: Control = $Root/Frame/Details
@onready var _hint: Control = $Root/Hint

var _open: bool = false
var _interactive: bool = false
var _covered: bool = false
var _view_time: float = 0.0
## 开始操作时离开键可能还按着：先等它松开，再认新的按下。
var _held: bool = true
var _leave_sent: bool = false
## details_replace_base 时正在看的那张细节图；空 = 在看大图。
var _current: StringName = &""
var _seen: Dictionary = {}
## 现在只开放这几处；空 = 全部开放。
var _only: Array[StringName] = []
var _fade_tween: Tween = null
var _swap_tweens: Array[Tween] = []


func _ready() -> void:
	_root.visible = false
	_root.modulate.a = 0.0
	_root.gui_input.connect(_on_root_gui_input)
	for hotspot: Control in _hotspots.get_children():
		hotspot.gui_input.connect(_on_hotspot_gui_input.bind(hotspot))
		hotspot.mouse_entered.connect(_set_hovered.bind(hotspot, true))
		hotspot.mouse_exited.connect(_set_hovered.bind(hotspot, false))
	if _cover_press != null:
		_cover_press.gui_input.connect(_on_cover_gui_input)
		_cover_press.mouse_entered.connect(_set_hovered.bind(_cover_press, true))
		_cover_press.mouse_exited.connect(_set_hovered.bind(_cover_press, false))
	set_process(false)


func is_open() -> bool:
	return _open


func is_covered() -> bool:
	return _covered


## 这处细节现在是不是显示着。
func is_detail_visible(id: StringName) -> bool:
	var detail := _details.get_node_or_null(NodePath(id)) as Control
	return detail != null and detail.visible


## 弹出。`interactive` = false 时只显示大图、不出图标也不收输入，
## 等调用方放完字幕再调 `begin_inspecting()`。`covered` = false 时跳过 Cover，直接是展开的样子。
func open(interactive: bool = true, covered: bool = true) -> void:
	_kill_swaps()
	_interactive = false
	_leave_sent = false
	_current = &""
	_seen.clear()
	_covered = covered and _cover != null
	if _cover != null:
		_cover.visible = _covered
		_cover.modulate.a = 1.0
	_base.visible = not _covered
	_base.modulate.a = 1.0
	_set_unroll(1.0)
	for detail: Control in _details.get_children():
		detail.visible = false
	for hotspot: Control in _hotspots.get_children():
		_set_hovered(hotspot, false)
	if _cover_press != null:
		_set_hovered(_cover_press, false)
	_layout()
	_refresh()
	_open = true
	_root.visible = true
	_fade_to(1.0)
	# 合着的时候也能点 Cover，同样要先看够 min_view_seconds，所以现在就开始计时。
	_view_time = 0.0
	set_process(_covered)
	if interactive:
		begin_inspecting()


## 开始收鼠标和离开键。
func begin_inspecting() -> void:
	if not _open:
		return
	_interactive = true
	_view_time = 0.0
	_held = true
	_refresh()
	set_process(true)


## 只开放这几处可调查区域，别处不出图标也点不了；传空数组 = 全部开放。关掉再开也记着。
func limit_hotspots(ids: Array[StringName]) -> void:
	_only = ids
	_refresh()


## 先不收鼠标和离开键（图标、提示一起收起），画面留着；调 `begin_inspecting()` 接着看。
## 细看中途要插一段对白时用。
func pause_inspecting() -> void:
	_interactive = false
	_refresh()


## 收起。可以 await：淡出完才返回。
func close() -> void:
	if not _open:
		return
	_open = false
	_interactive = false
	set_process(false)
	_refresh()
	await _fade_to(0.0).finished
	if not _open:
		_root.visible = false


## 展开盖着的画卷：解开旧绳（合着的样子淡掉）→ 画像慢慢垂下。可以 await：全展开才返回。
func open_cover() -> void:
	if not _open or not _covered:
		return
	_covered = false
	_refresh()
	_base.visible = true
	_set_unroll(0.0)
	_fade_in(_base, untie_seconds)
	_fade_away(_cover, untie_seconds)
	if _base.material is ShaderMaterial:
		var tween := create_tween()
		tween.tween_interval(untie_seconds)
		tween.tween_method(_set_unroll, 0.0, 1.0, unroll_seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_swap_tweens.append(tween)
		await tween.finished
	else:
		await get_tree().create_timer(untie_seconds).timeout
	_refresh()


## 看某一处的细节（测试也可以直接调）。
func show_detail(id: StringName) -> void:
	var detail := _details.get_node_or_null(NodePath(id)) as Control
	if not _interactive or _covered or detail == null or _current != &"" or detail.visible \
			or not _is_available(id):
		return
	_seen[id] = true
	detail.visible = true
	_fade_in(detail)
	if details_replace_base:
		_current = id
		_base.visible = false
	_refresh()
	detail_shown.emit(id)


## details_replace_base 时从细节图回到大图。
func back_to_base() -> void:
	if not _interactive or _current == &"":
		return
	(_details.get_node(NodePath(_current)) as Control).visible = false
	_current = &""
	_base.visible = true
	_fade_in(_base)
	_refresh()


func request_leave() -> void:
	if not _interactive or _leave_sent:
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


## 点在可调查区域以外：在看替换式细节就回到大图。
func _on_root_gui_input(event: InputEvent) -> void:
	if _is_click(event):
		back_to_base()


func _on_hotspot_gui_input(event: InputEvent, hotspot: Control) -> void:
	if _is_click(event):
		hotspot.accept_event()
		if _details.has_node(NodePath(hotspot.name)):
			show_detail(hotspot.name)
		else:
			hotspot_pressed.emit(hotspot.name)


## 合着的时候还没轮到 `_interactive`（多半有对白框等着选），所以单独判断。
func _on_cover_gui_input(event: InputEvent) -> void:
	if _open and _covered and _is_left_press(event):
		_cover_press.accept_event()
		cover_pressed.emit()


func _is_click(event: InputEvent) -> bool:
	return _interactive and _is_left_press(event)


func _is_left_press(event: InputEvent) -> bool:
	var mouse := event as InputEventMouseButton
	return mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT \
		and _view_time >= min_view_seconds


func _set_hovered(hotspot: Control, hovered: bool) -> void:
	(hotspot.get_node(^"Eye") as CanvasItem).visible = not hovered
	(hotspot.get_node(^"Hand") as CanvasItem).visible = hovered


## 哪些区域能点、图标亮不亮。并排式的细节看过就收掉那处图标；替换式的每次都能再看。
func _refresh() -> void:
	_root.mouse_filter = Control.MOUSE_FILTER_STOP if _interactive else Control.MOUSE_FILTER_IGNORE
	for hotspot: Control in _hotspots.get_children():
		hotspot.visible = _interactive and not _covered and _current == &"" and _is_available(hotspot.name) \
			and (details_replace_base or not _seen.has(hotspot.name))
	if _cover_press != null:
		_cover_press.visible = _covered
	_hint.visible = _interactive


func _is_available(id: StringName) -> bool:
	return _only.is_empty() or _only.has(id)


func _set_unroll(amount: float) -> void:
	var scroll := _base.material as ShaderMaterial
	if scroll != null:
		scroll.set_shader_parameter(&"unroll", amount)


func _fade_in(item: CanvasItem, seconds: float = swap_seconds) -> void:
	item.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(item, ^"modulate:a", 1.0, seconds)
	_swap_tweens.append(tween)


func _fade_away(item: CanvasItem, seconds: float = swap_seconds) -> void:
	var tween := create_tween()
	tween.tween_property(item, ^"modulate:a", 0.0, seconds)
	tween.tween_callback(item.hide)
	_swap_tweens.append(tween)


func _kill_swaps() -> void:
	for tween in _swap_tweens:
		if tween.is_valid():
			tween.kill()
	_swap_tweens.clear()


func _layout() -> void:
	var canvas := get_viewport().get_visible_rect().size
	_root.size = canvas
	_backdrop.size = canvas
	_frame.position = ((canvas - Vector2(_frame.size.x, gameplay_height)) * 0.5).max(Vector2.ZERO)
	_hint.position = Vector2(0.0, _frame.position.y + gameplay_height - 30.0)
	_hint.size = Vector2(canvas.x, 26.0)


func _fade_to(alpha: float) -> Tween:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_root, ^"modulate:a", alpha, fade_seconds)
	return _fade_tween
