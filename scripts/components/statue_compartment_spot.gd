extends Interactable
## courtyard_02 三尊石像中间那尊：按 E → 石像暗格画中画（`statue_compartment_view.tscn`）
## → 点眉心机关 → 下巴滑走露出暗格 → 点纸卷 → 收起画中画、还输入 →
## 发 `note_found`，再发 `text_requested(display_text)`（关卡把字送进对白框）。
## 中途按 E / Esc 离开只收起画中画；暗格已经打开的话，下次再看保持打开。
##
## 职责边界：只管“画中画怎么开关、开着时锁住玩家、暗格开没开”。写 Flag、铺笔记
## 纸张图都是关卡 StoryDirector 的事（读档时由 Director 调 `set_revealed()`）。
##
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

signal text_requested(text: String)
signal note_found(player: Node)

## 纸卷里的笔记文字（点纸卷后送进对白框）。
@export_multiline var display_text: String = ""

const INPUT_LOCK := &"statue_compartment_inset"

@onready var _view: CanvasLayer = $InsetView

var _player: Node = null
var _revealed: bool = false


func _ready() -> void:
	_view.connect(&"brow_pressed", _on_brow_pressed)
	_view.connect(&"scroll_taken", _on_scroll_taken)
	_view.connect(&"leave_requested", _on_leave_requested)


func get_inset_view() -> CanvasLayer:
	return _view


func is_inset_open() -> bool:
	return _view != null and bool(_view.call("is_open"))


## 暗格是否已经打开（眉心按过）。
func is_revealed() -> bool:
	return _revealed


## Director 读档恢复用：暗格打开 / 合上，只摆状态。画中画开着时不动它。
func set_revealed(value: bool) -> void:
	_revealed = value


func can_interact(player: Node) -> bool:
	return super.can_interact(player) and not is_inset_open()


func _on_interact(player: Node) -> void:
	_player = player
	if _player != null and _player.has_method("lock_input"):
		_player.call("lock_input", INPUT_LOCK)
	_view.call("open", _revealed)


## 按下眉心就算打开：动画没放完就离开，下次再看也是打开的。
func _on_brow_pressed() -> void:
	_revealed = true


func _on_scroll_taken() -> void:
	var player := await _close_view()
	note_found.emit(player)
	text_requested.emit(display_text)


func _on_leave_requested() -> void:
	await _close_view()


## 收起画中画、还输入，返回刚才那位玩家。
func _close_view() -> Node:
	await _view.call("close")
	var player := _player
	_player = null
	if player != null and is_instance_valid(player) and player.has_method("unlock_input"):
		player.call("unlock_input", INPUT_LOCK)
	return player
