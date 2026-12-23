class_name RotaryLockUI
extends CanvasLayer
## 三重旋锁的界面 + 判定。数值一律来自 `InnerGateLockConfig`。
##
## 职责边界：
##   · 开 / 关界面，开着时 `paused = true` + 玩家输入锁（来源 `rotary_lock`，
##     只释放自己那一把，参照 `memory_box_ui.gd` 的做法）；
##   · 把鼠标按下的点按 **内 → 中 → 外** 的顺序问三层的 `contains_point()`，
##     命中谁就只拖谁——外层的四个花瓣因此不会盖住中层和内层；
##   · **点「开锁」按钮时才结算**（转到位不自动开锁）；
##   · 档位音效和开锁音效是**两个独立**的 AudioStreamPlayer 事件。
##
## **它不碰门、不写 Flag、不切场景**：成功只发 `solved`，后果由 StoryDirector
## 决定（AGENTS.md §5.5）。主动关闭发 `closed`，不算成功、不改门的状态。
##
## 背板（`rotary_lock_plate.gd`）负责把「转了几格」亮给玩家看，只显示不判定。
##
## 判定只看三层各停在离起点第几格（背板亮几格就算几格），**不分先后**。
## 不对 → 先抖一下，抖完三层归位，然后发 `rejected`。锁自己只数次数；
## 第几次给什么提示由 StoryDirector 决定（`show_thought()` / `pulse_skip_button()`）。

signal opened
signal closed ## 关闭（无论成功与否）
signal solved ## 三层格数都对，只发一次
signal rejected(failed_attempts: int) ## 答错且已开始归位；参数是累计第几次

const LOCK_SOURCE := &"rotary_lock"
const PLATE_SCRIPT := preload("res://scripts/ui/rotary_lock_plate.gd")
const THOUGHT_HOLD_SECONDS := 6.0
const THOUGHT_FADE_SECONDS := 0.5
const SKIP_PULSE_SECONDS := 1.8
const SKIP_PULSE_COLOR := Color(1.5, 1.45, 1.55)

## 被锁界面暂停 / 锁住的玩家（可留空，纯 UI 测试场景用）。
@export var player_path: NodePath
@export_group("Nodes")
@export var outer_ring_path: NodePath = ^"Root/LockCenter/OuterRing"
@export var middle_ring_path: NodePath = ^"Root/LockCenter/MiddleRing"
@export var inner_ring_path: NodePath = ^"Root/LockCenter/InnerRing"
@export var lock_center_path: NodePath = ^"Root/LockCenter"
@export var plate_path: NodePath = ^"Root/LockCenter/Plate"
@export var close_button_path: NodePath = ^"Root/CloseButton"
@export var unlock_button_path: NodePath = ^"Root/UnlockButton"
@export var skip_button_path: NodePath = ^"Root/SkipButton"
@export var hint_label_path: NodePath = ^"Root/HintLabel"
@export var thought_label_path: NodePath = ^"Root/ThoughtLabel"
@export_group("Audio")
## 档位「咔哒」。拨过一格响一声；失败归位也用同一条（响一声，不是逐档连响）。
## 没挂资源时安全跳过，不影响功能。
@export var detent_sfx: AudioStream = null
## 开锁成功音。和档位音是不同事件，不要复用同一个 player。
@export var unlock_sfx: AudioStream = null

var _player: Node = null
var _center: Control = null
var _plate: PLATE_SCRIPT = null
## 背板亮光正在显示哪一层：拖拽中和松手吸附期间有效。
var _lit_ring: RotaryLockRing = null
var _hint: Label = null
var _thought: Label = null
## 命中询问顺序：内 → 中 → 外。
var _rings: Array[RotaryLockRing] = []
var _rings_by_id: Dictionary = {}
var _detent_player: AudioStreamPlayer = null
var _unlock_player: AudioStreamPlayer = null

var _is_open: bool = false
var _was_paused: bool = false
var _is_solved: bool = false
## 正在播成功演出：期间禁止拖动、禁止再次判定。
var _is_finishing: bool = false
var _dragging_ring: RotaryLockRing = null
## 正在播答错的抖动：期间同样禁止拖动和再次判定。
var _is_rejecting: bool = false
## 锁体的原位。抖动被打断时要放回这里。
var _center_home: Vector2 = Vector2.ZERO

var _unlock_button: BaseButton = null
var _skip_button: BaseButton = null

var _cancel_held: bool = false
var _feedback_tween: Tween = null
var _thought_tween: Tween = null
var _skip_tween: Tween = null
## 累计转错几次。关掉再开不清零；一层都没动就点「开锁」不算。
var _failed_attempts: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_player = get_node_or_null(player_path)
	_center = get_node_or_null(lock_center_path) as Control
	if _center != null:
		_center_home = _center.position
	_hint = get_node_or_null(hint_label_path) as Label
	_thought = get_node_or_null(thought_label_path) as Label
	_clear_hints()
	_plate = get_node_or_null(plate_path) as PLATE_SCRIPT
	_collect_rings()
	_build_audio()
	var close_button := get_node_or_null(close_button_path) as BaseButton
	if close_button != null:
		close_button.pressed.connect(close)
	_unlock_button = get_node_or_null(unlock_button_path) as BaseButton
	if _unlock_button != null:
		_unlock_button.pressed.connect(try_unlock)
	_skip_button = get_node_or_null(skip_button_path) as BaseButton
	if _skip_button != null:
		_skip_button.pressed.connect(skip_puzzle)
		_skip_button.visible = false
	_clear_plate()


func _collect_rings() -> void:
	# 顺序即命中优先级：小的图形先问，外层最后。
	for path in [inner_ring_path, middle_ring_path, outer_ring_path]:
		var ring := get_node_or_null(path) as RotaryLockRing
		if ring == null:
			push_warning("RotaryLockUI: 找不到锁的一层：%s" % path)
			continue
		_rings.append(ring)
		_rings_by_id[ring.layer_id] = ring
		ring.detent_stepped.connect(_on_detent_stepped.bind(ring))


func _build_audio() -> void:
	# 两个独立的 Audio Source：换正式素材只需要给导出属性挂 stream，
	# 谜题逻辑一行不用改。
	_detent_player = AudioStreamPlayer.new()
	_detent_player.name = "DetentSfx"
	_detent_player.stream = detent_sfx
	# 锁界面开着时 `get_tree().paused = true`，默认继承的进程模式会让音频
	# 跟着暂停——整个锁就哑了。显式设成 ALWAYS，和本层的 process_mode 一致。
	_detent_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_detent_player)
	_unlock_player = AudioStreamPlayer.new()
	_unlock_player.name = "UnlockSfx"
	_unlock_player.stream = unlock_sfx
	_unlock_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_unlock_player)


# --- 开关 ---------------------------------------------------------------------

func is_open() -> bool:
	return _is_open


func is_solved() -> bool:
	return _is_solved


func get_failed_attempts() -> int:
	return _failed_attempts


## 在锁界面里放一句念头，停一会儿自己淡掉。对话框在本层下面、又随场景暂停，
## 开着锁的时候用不了，所以这里自带一行。
func show_thought(text: String) -> void:
	if _thought == null or not _is_open:
		return
	if _thought_tween != null:
		_thought_tween.kill()
	_thought.text = text
	_thought.modulate.a = 0.0
	_thought.visible = true
	_thought_tween = create_tween()
	_thought_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_thought_tween.tween_property(_thought, "modulate:a", 1.0, THOUGHT_FADE_SECONDS)
	_thought_tween.tween_interval(THOUGHT_HOLD_SECONDS)
	_thought_tween.tween_property(_thought, "modulate:a", 0.0, THOUGHT_FADE_SECONDS)
	_thought_tween.tween_callback(_thought.hide)


## 「跳过谜题」轻轻亮一次。
func pulse_skip_button() -> void:
	if _skip_button == null or not _skip_button.visible:
		return
	if _skip_tween != null:
		_skip_tween.kill()
	_skip_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_skip_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_skip_tween.tween_property(_skip_button, "modulate", SKIP_PULSE_COLOR, SKIP_PULSE_SECONDS * 0.4)
	_skip_tween.tween_property(_skip_button, "modulate", Color.WHITE, SKIP_PULSE_SECONDS * 0.6)


func _clear_hints() -> void:
	if _thought_tween != null:
		_thought_tween.kill()
	if _skip_tween != null:
		_skip_tween.kill()
	if _thought != null:
		_thought.visible = false
	if _skip_button != null:
		_skip_button.modulate = Color.WHITE


## 按 layer_id 取一层（`InnerGateLockConfig.LAYER_*`）。回归测试和调试用。
func get_ring(layer_id: StringName) -> RotaryLockRing:
	return _rings_by_id.get(layer_id, null) as RotaryLockRing


## 单一闸门：对话 / 过场 / 梦奁都持玩家输入锁，所以这里一句就够，
## 不用到处补各系统的判断。
func can_open() -> bool:
	if _is_open or _is_solved:
		return false
	if _player != null and _player.has_method("is_input_locked") and _player.is_input_locked():
		return false
	return true


func open() -> void:
	if not can_open():
		return
	_is_open = true
	visible = true
	_clear_plate()
	# 每次打开都从起点开始。
	for ring in _rings:
		ring.set_detent_index(0)
	_set_unlock_button_enabled(true)
	_set_skip_button_visible(true)
	for ring in _rings:
		ring.set_input_locked(false)
	if _player != null and _player.has_method("lock_input"):
		_player.lock_input(LOCK_SOURCE)
	_was_paused = get_tree().paused
	get_tree().paused = true
	opened.emit()


## 关闭。主动关闭**不算成功**，也不改门的状态。
func close() -> void:
	if not _is_open:
		return
	_end_drag(true)
	_stop_rejecting()
	_clear_hints()
	_is_open = false
	visible = false
	_set_skip_button_visible(false)
	get_tree().paused = _was_paused
	if _player != null and _player.has_method("unlock_input"):
		_player.unlock_input(LOCK_SOURCE)
	closed.emit()


## 读档 / 进关恢复：门已经开过了，锁不该再能玩。幂等。
func set_solved(value: bool) -> void:
	_is_solved = value
	for ring in _rings:
		ring.set_input_locked(value)
	# 开过的锁不能再提交一次。
	_set_unlock_button_enabled(not value)
	_set_skip_button_visible(false)


# --- 输入 ---------------------------------------------------------------------

func _process(delta: float) -> void:
	_update_plate(delta)
	# Esc 关闭。用轮询 + 手动上升沿，和项目其余输入检测保持一致
	# （AGENTS.md §2：MCP 注入不产生 just_pressed 边沿）。
	var cancel := Input.is_action_pressed("ui_cancel")
	if cancel and not _cancel_held and _is_open:
		close()
	_cancel_held = cancel


func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		# **只有真的抓到某一层时才吞掉事件。**`_input()` 跑在 GUI 派发之前，
		# 无条件 set_input_as_handled() 会把「开锁」/「收手」按钮的点击一起吞掉，
		# 按钮就永远收不到鼠标。没抓到层就放行，让它继续走 GUI。
		if button.pressed:
			if _try_begin_drag(_to_canvas(button.position)):
				get_viewport().set_input_as_handled()
		elif _dragging_ring != null:
			_end_drag(false)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging_ring != null:
		_dragging_ring.update_drag(_to_canvas((event as InputEventMouseMotion).position))
		get_viewport().set_input_as_handled()


## 鼠标事件的坐标是视口（已按 canvas_items 拉伸换算）坐标；本层没有额外
## 变换，所以直接就是各层 Node2D 所在的画布坐标。留一层函数是为了以后
## 万一给 CanvasLayer 加了 offset/scale 只改这里。
func _to_canvas(position: Vector2) -> Vector2:
	return transform.affine_inverse() * position


## 返回是否接管了这次按下（= 这个点命中了某一层）。false 表示这次点击不属于
## 锁体，调用方必须放行给 GUI（按钮就在那下面）。
func _try_begin_drag(point: Vector2) -> bool:
	if _is_solved or _is_finishing or _is_rejecting:
		return false
	for ring in _rings:
		if ring.contains_point(point) and ring.begin_drag(point):
			_dragging_ring = ring
			_lit_ring = ring
			return true
	return false


func _end_drag(cancelled: bool) -> void:
	if _dragging_ring == null:
		return
	var ring := _dragging_ring
	# 先清引用：end_drag() 可能同步发出最后一档，回调里不该看到还在拖的状态。
	_dragging_ring = null
	if cancelled:
		ring.cancel_drag()
	else:
		ring.end_drag()


func _notification(what: int) -> void:
	# 失焦（切窗口）时安全结束拖拽，未完成的一段回弹、不计数。
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_end_drag(true)


# --- 背板显示 -----------------------------------------------------------------

func _update_plate(delta: float) -> void:
	# 开锁演出期间保持最后的样子，不跟着三层归零熄掉。
	if _plate == null or not _is_open or _is_finishing:
		return
	if _lit_ring != null and (_lit_ring.is_dragging() or _lit_ring.is_settling()):
		# +0.001：吸附后的角度有浮点误差，别让满格显示成差一点。
		_plate.show_sweep(fmod(_lit_ring.get_cells_progress() + 0.001,
			float(InnerGateLockConfig.CELLS_PER_TURN)))
	elif _lit_ring != null:
		# 刚落定：对齐到整格，半格的余光不留在背板上。
		_plate.show_sweep(float(_lit_cells(_lit_ring.layer_id)))
		_lit_ring = null
	else:
		_plate.fade_sweep(delta)
	_plate.set_counts(
		_lit_cells(InnerGateLockConfig.LAYER_INNER),
		_lit_cells(InnerGateLockConfig.LAYER_MIDDLE),
		_lit_cells(InnerGateLockConfig.LAYER_OUTER))


func _lit_cells(layer_id: StringName) -> int:
	var ring := get_ring(layer_id)
	return posmod(ring.get_cells_turned(), InnerGateLockConfig.CELLS_PER_TURN) if ring != null else 0


# --- 判定 ---------------------------------------------------------------------

func _clear_plate() -> void:
	_lit_ring = null
	if _plate != null:
		_plate.clear_display()


## 每跨一档一次「咔哒」，和最终开锁音是两个事件。转动本身不结算。
func _on_detent_stepped(_direction: int, ring: RotaryLockRing) -> void:
	_play(_detent_player)
	InnerGateLockConfig.log_debug("%s 停在第 %d 格" % [ring.layer_id, _lit_cells(ring.layer_id)])


## 「开锁」按钮：**唯一的结算入口**。
## 失败一律三层归位，按钮继续可用。
func try_unlock() -> void:
	if not _is_open or _is_solved or _is_finishing or _is_rejecting:
		return
	if _dragging_ring != null:
		# 手还按在某一层上：先把这一段收干净再判，免得半档悬着。
		_end_drag(false)
	if not _is_solution_correct():
		_on_wrong_attempt()
		return
	_on_solved()


## 辅助入口：直接进入与正确答案完全相同的成功链路。
## UI 仍然只发 solved；门、Flag 与切场景继续由 StoryDirector 决定。
func skip_puzzle() -> void:
	if not _is_open or _is_solved or _is_finishing:
		return
	_end_drag(true)
	_stop_rejecting()
	_on_solved()


## 三层各自停的格数都对就算对，不管先转哪一层。
func _is_solution_correct() -> bool:
	for expected in InnerGateLockConfig.SOLUTION:
		if _lit_cells(expected["layer"]) != int(expected["steps"]):
			return false
	return true


## 失败：先抖（背板还亮着玩家转的格数），抖完三层归位。
func _on_wrong_attempt() -> void:
	# 一层都没动就点「开锁」多半是在试按钮，照样抖，但不算一次。
	var counts := _rings.any(func(ring: RotaryLockRing) -> bool:
		return ring.get_detent_index() != 0)
	if counts:
		_failed_attempts += 1
	if _center == null:
		_finish_rejecting(counts)
		return
	_is_rejecting = true
	_kill_feedback_tween()
	_feedback_tween = create_tween()
	_feedback_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var offsets: Array[float] = [10.0, -10.0, 8.0, -6.0, 3.0, 0.0]
	for offset in offsets:
		_feedback_tween.tween_property(_center, "position",
			_center_home + Vector2(offset, 0.0),
			InnerGateLockConfig.FAILURE_SECONDS / offsets.size())
	_feedback_tween.tween_callback(_finish_rejecting.bind(counts))


func _finish_rejecting(counts: bool) -> void:
	_is_rejecting = false
	_clear_plate()
	_return_rings_home()
	if counts:
		rejected.emit(_failed_attempts)


## 抖到一半关界面 / 跳过：停下来，锁体放回原位。
func _stop_rejecting() -> void:
	if not _is_rejecting:
		return
	_is_rejecting = false
	_kill_feedback_tween()
	_center.position = _center_home


## 归位 = 三层都回到 0 档。走 ring 现成的吸附插值，手感和平时落位一致。
## 归位和拨档共用同一条「咔哒」，但**只响一声**：`set_detent_index()` 是静默的
## （不发 detent_stepped），所以这里手动播一次。逐档补响会变成一串扫射，
## 而归位在听感上是「锁被推回去」的一下，不是玩家又拨了 N 格。
func _return_rings_home() -> void:
	for ring in _rings:
		ring.set_detent_index(0, true)
	_play(_detent_player)


func _set_unlock_button_enabled(enabled: bool) -> void:
	if _unlock_button != null:
		_unlock_button.disabled = not enabled
		_unlock_button.visible = enabled


func _set_skip_button_visible(value: bool) -> void:
	if _skip_button != null:
		_skip_button.visible = value and not _is_solved and not _is_finishing
		_skip_button.disabled = not _skip_button.visible


func _on_solved() -> void:
	_is_solved = true
	_is_finishing = true
	for ring in _rings:
		ring.set_input_locked(true)
	# 开锁成功后按钮收起，防止重复提交。
	_set_unlock_button_enabled(false)
	_set_skip_button_visible(false)
	_play(_unlock_player)
	if _hint != null:
		_hint.text = "锁芯落下了。"
	# 成功演出：三层归零对齐 + 轻微发光。
	for ring in _rings:
		ring.set_detent_index(0, true)
	if _center != null:
		_kill_feedback_tween()
		_feedback_tween = create_tween()
		_feedback_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_feedback_tween.tween_property(_center, "modulate",
			Color(1.6, 1.55, 1.3, 1.0), InnerGateLockConfig.SUCCESS_SECONDS * 0.5)
		_feedback_tween.tween_property(_center, "modulate",
			Color.WHITE, InnerGateLockConfig.SUCCESS_SECONDS * 0.5)
	await get_tree().create_timer(
		InnerGateLockConfig.SUCCESS_SECONDS, true, false, true).timeout
	_is_finishing = false
	solved.emit()
	close()


func _kill_feedback_tween() -> void:
	if _feedback_tween != null and _feedback_tween.is_valid():
		_feedback_tween.kill()
	_feedback_tween = null


func _play(player: AudioStreamPlayer) -> void:
	# 没挂占位音频时静默降级，不 push_warning 刷屏。
	if player != null and player.stream != null:
		player.play()


func _exit_tree() -> void:
	_kill_feedback_tween()
	# 卸载时把暂停和输入锁还回去，别跨场景残留。
	if _is_open:
		get_tree().paused = _was_paused
		if _player != null and _player.has_method("unlock_input"):
			_player.unlock_input(LOCK_SOURCE)
		_is_open = false
