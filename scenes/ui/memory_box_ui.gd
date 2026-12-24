extends CanvasLayer
## 梦奁（Dream Box）UI — a drawer-of-slots view over MemoryManager.
##
## Keepsake text and illustrations come from MemoryEntry resources. Opening freezes the
## world with get_tree().paused (this layer runs ALWAYS), which also freezes
## an active DreamGap's timers — the ability resumes untouched on close.
## A pre-existing pause is respected and restored, never cancelled.
##
## Input: `open_action` toggles (press once open, again close), ui_cancel
## (Esc) closes. Player control is held with the source-based input lock
## ("memory_box") and ONLY that source is released on close — locks held by
## dialogue/cutscenes stay intact.

signal opened
signal closed
## 详情页里的动作按钮按下了（见 `set_entry_action()`）。发出之前界面已经合上、输入已经还回。
signal entry_action_pressed(memory_id: StringName)

const LOCK_SOURCE := &"memory_box"
const SLOT_SIZE := Vector2(278, 39)

## The player to lock while the box is open (optional; UI-only scenes may
## leave it unset).
@export var player_path: NodePath
@export var open_action: StringName = &"open_memory_box"

@onready var _grid: GridContainer = $Root/MemoryGrid
@onready var _empty_label: Label = $Root/EmptyLabel
@onready var _icon: TextureRect = $Root/DetailPanel/Icon
@onready var _memory_title: Label = $Root/DetailPanel/MemoryTitle
@onready var _status_label: Label = $Root/DetailPanel/StatusLabel
@onready var _description: Label = $Root/DetailPanel/Description

var _player: Node = null
var _is_open: bool = false
var _was_paused: bool = false
var _selected_id: StringName = &""
## 信物 id → 动作按钮文字。只活在这一关里，不入档；由关卡 Director 设置和清掉。
var _entry_actions: Dictionary = {}
var _action_button: Button = null
## 正在放「按 Tab 打开梦奁」的那个对话框（见 `open_through_dialogue()`）。
var _hint_dialogue: Node = null

# Rising-edge tracking (project convention; see AGENTS.md).
var _open_held: bool = false
var _cancel_held: bool = false
var _warned_missing_action: bool = false


func set_player(player: Node) -> void:
	_player = player


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	if not player_path.is_empty():
		_player = get_node_or_null(player_path)
	$Root/CloseButton.pressed.connect(close)
	_build_action_button()
	MemoryManager.memory_state_changed.connect(_on_memory_state_changed)


func _exit_tree() -> void:
	if _is_open:
		_release_pause()


func _process(_delta: float) -> void:
	if InputMap.has_action(open_action):
		var pressed := Input.is_action_pressed(open_action)
		if pressed and not _open_held:
			toggle()
		_open_held = pressed
	elif not _warned_missing_action:
		push_warning("MemoryBoxUI: input action '%s' does not exist." % open_action)
		_warned_missing_action = true

	var cancel_pressed := Input.is_action_pressed("ui_cancel")
	if cancel_pressed and not _cancel_held and _is_open:
		close()
	_cancel_held = cancel_pressed


# --- Public API -----------------------------------------------------------------

func is_open() -> bool:
	return _is_open


## Single gate for "may the box open right now". Dialogue, cutscenes, death
## and other flows hold player input locks, so they block opening here
## without scattering per-system checks.
func can_open_memory_box() -> bool:
	if _is_open:
		return false
	if _player != null and _player.has_method("is_input_locked") and _player.is_input_locked():
		return false
	return true


## 给一件信物的详情页加一个动作按钮（例：「拿出来看」）。按下后先合上梦奁，再发
## `entry_action_pressed`。界面不管按下之后发生什么。
func set_entry_action(memory_id: StringName, label: String) -> void:
	_entry_actions[memory_id] = label
	_refresh_action_button()


func clear_entry_action(memory_id: StringName) -> void:
	_entry_actions.erase(memory_id)
	_refresh_action_button()


func is_entry_action_visible() -> bool:
	return _is_open and _action_button.visible


func press_entry_action() -> void:
	if not is_entry_action_visible():
		return
	var id := _selected_id
	close()
	entry_action_pressed.emit(id)


## 对话框马上要放「按 Tab 打开梦奁」这类提示时，在放之前调一次：字一出来按 Tab 就收掉
## 剩下的字、直接打开，不用先按空格翻完。只管这一次，对话框一关就失效，别的台词照旧挡着。
func open_through_dialogue(dialogue: Node) -> void:
	_hint_dialogue = dialogue
	if dialogue != null and not dialogue.is_connected(&"closed", _on_hint_closed):
		dialogue.connect(&"closed", _on_hint_closed, CONNECT_ONE_SHOT)


func _on_hint_closed() -> void:
	_hint_dialogue = null


func toggle() -> void:
	if _is_open:
		close()
		return
	if is_instance_valid(_hint_dialogue) and _hint_dialogue.call(&"is_showing"):
		# 关掉的同时，等着这句放完的流程会接着走完、放开它自己的锁，下面就能打开了。
		_hint_dialogue.call(&"hide_box")
	if can_open_memory_box():
		open()


func open() -> void:
	if _is_open or not can_open_memory_box():
		return
	_is_open = true
	visible = true
	if _player != null and _player.has_method("lock_input"):
		_player.lock_input(LOCK_SOURCE)
	_was_paused = get_tree().paused
	get_tree().paused = true
	_selected_id = &""
	_clear_detail()
	_rebuild_grid()
	_focus_first_slot()
	opened.emit()


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	_release_pause()
	closed.emit()


func _release_pause() -> void:
	get_tree().paused = _was_paused
	if is_instance_valid(_player) and _player.has_method("unlock_input"):
		_player.unlock_input(LOCK_SOURCE)


# --- Grid -----------------------------------------------------------------------

func _rebuild_grid() -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	var ids := MemoryManager.get_unlocked_memories()
	_empty_label.visible = ids.is_empty()
	for id in ids:
		_grid.add_child(_make_slot(id))


func _make_slot(memory_id: StringName) -> Button:
	var btn := Button.new()
	btn.set_meta("memory_id", String(memory_id))
	btn.custom_minimum_size = SLOT_SIZE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.toggle_mode = true
	btn.set_pressed_no_signal(memory_id == _selected_id)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.clip_text = true
	btn.text = _slot_text(memory_id)
	btn.pressed.connect(_on_slot_pressed.bind(memory_id))
	return btn


func _slot_text(memory_id: StringName) -> String:
	var entry := MemoryManager.get_memory_data(memory_id)
	var text := entry.title if entry != null else String(memory_id)
	var badge := _badge_text(memory_id)
	if not badge.is_empty():
		text += "　·　" + badge
	return text


func _badge_text(memory_id: StringName) -> String:
	match MemoryManager.get_unread_state(memory_id):
		MemoryManager.UNREAD_NEW:
			return "新收录"
		MemoryManager.UNREAD_UPDATED:
			return "有新页"
		_:
			return ""


func _focus_first_slot() -> void:
	if _grid.get_child_count() > 0:
		(_grid.get_child(0) as Button).grab_focus()


func _find_slot(memory_id: StringName) -> Button:
	for child in _grid.get_children():
		if child is Button and String(child.get_meta("memory_id", "")) == String(memory_id):
			return child
	return null


# --- Detail ---------------------------------------------------------------------

func _on_slot_pressed(memory_id: StringName) -> void:
	var previous := _find_slot(_selected_id)
	if previous != null:
		previous.set_pressed_no_signal(false)
	var current := _find_slot(memory_id)
	if current != null:
		current.set_pressed_no_signal(true)
	_show_detail(memory_id)
	# Viewing the detail is what clears NEW/UPDATED — opening the box alone
	# must not mark anything as read.
	MemoryManager.mark_as_read(memory_id)
	# 焦点交给动作按钮：键盘再按一次空格就能接着走。
	if _action_button.visible:
		_action_button.grab_focus()


func _show_detail(memory_id: StringName) -> void:
	var entry := MemoryManager.get_memory_data(memory_id)
	if entry == null:
		_clear_detail()
		return
	_selected_id = memory_id
	var stage_index := MemoryManager.get_current_stage(memory_id)
	_icon.texture = _display_icon(entry, stage_index)
	_icon.visible = _icon.texture != null
	_memory_title.text = entry.title
	var status := "记忆 %d / %d" % [stage_index + 1, entry.get_stage_count()]
	var badge := _badge_text(memory_id)
	if not badge.is_empty():
		status += "   " + badge
	_status_label.text = status
	var stage := entry.get_stage(stage_index)
	var desc := entry.get_stage_description(stage_index)
	if stage != null and not stage.stage_title.is_empty():
		desc = stage.stage_title + "\n\n" + desc
	_description.text = desc
	_refresh_action_button()


func _clear_detail() -> void:
	_selected_id = &""
	_icon.texture = null
	_icon.hide()
	_memory_title.text = "信物记忆"
	_status_label.text = ""
	_description.text = "选一件信物，翻看丽娘记下的往事。" if not MemoryManager.get_unlocked_memories().is_empty() else ""
	_refresh_action_button()


## 写在信纸右下角的一行墨字，不加底色块。
func _build_action_button() -> void:
	_action_button = Button.new()
	_action_button.name = "ActionButton"
	_action_button.flat = true
	_action_button.visible = false
	_action_button.position = Vector2(438.0, 346.0)
	_action_button.size = Vector2(162.0, 42.0)
	_action_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_action_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_action_button.add_theme_font_size_override(&"font_size", 24)
	for color_name: StringName in [&"font_color", &"font_focus_color", &"font_hover_color",
			&"font_pressed_color", &"font_hover_pressed_color"]:
		_action_button.add_theme_color_override(color_name, Color(0.4, 0.24, 0.31, 1.0))
	var line := StyleBoxFlat.new()
	line.bg_color = Color(0, 0, 0, 0)
	line.border_width_bottom = 1
	line.border_color = Color(0.4, 0.24, 0.31, 0.55)
	line.content_margin_right = 4.0
	for style_name: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		_action_button.add_theme_stylebox_override(style_name, line)
	_action_button.pressed.connect(press_entry_action)
	$Root/DetailPanel.add_child(_action_button)


func _refresh_action_button() -> void:
	if _action_button == null:
		return
	var label := String(_entry_actions.get(_selected_id, ""))
	_action_button.text = label
	_action_button.visible = not label.is_empty()


func _display_icon(entry: MemoryEntry, stage_index: int) -> Texture2D:
	var icon := entry.get_stage_icon(stage_index)
	if icon != null and icon.resource_path != "res://icon.svg":
		return icon
	return null


# --- Reactions --------------------------------------------------------------------

func _on_memory_state_changed(memory_id: StringName) -> void:
	if not _is_open:
		return
	var slot := _find_slot(memory_id)
	if slot == null:
		# Unlocked while the box is open: add the new slot without stealing focus.
		_rebuild_grid()
		return
	slot.text = _slot_text(memory_id)
	if _selected_id == memory_id:
		_show_detail(memory_id)
