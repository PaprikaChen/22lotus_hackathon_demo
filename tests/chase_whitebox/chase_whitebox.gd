extends LevelBase
## 走廊追逐战白盒验证房（调参台 + 回归断言，不是关卡）。
##
## 玩法序列（教学 → 反转）：
##   1. 教学段：向右走，依次用神之力通过陷阱 A（周期石闸，减速冻结开窗口）
##      和陷阱 B（幻象贴片，显形后可过）；
##   2. 右端窗户 → 家丁鬼魂冒出，追逐开始，只能往左回跑（最左端是锁门死路）；
##   3. 反杀：家丁不躲陷阱，两个陷阱各命中一次（同一陷阱只计一次）即死。
##   被抓 / 教学段踩陷阱 → 黑幕重置回最左端，鬼魂、陷阱、神之力全复位。
##
## 本脚本就是这一段的"编排方"（正式关里这部分职责归 StoryDirector）：
## 组件只发信号，重置、扣血去重、阶段流转全在这里。
##
## 布局用"旅行秒"导出，_ready 时 × player.move_speed 换算像素——当前
## move_speed 是临时 5 倍测试值，将来调回去无需改场景。
##
## headless 运行自动跑 [TEST:chase] 断言并退出（退出码 = 失败数）：
##   Godot --headless --path . res://tests/chase_whitebox/chase_whitebox.tscn
##
## 运行时按键（避开 project.godot 已有输入动作）见场景里的 HintLabel。
##
## 注意：本脚本刻意不引用 ChaseGhost / PeriodicHazard / IllusionHazard 的
## 全局类名（新 class_name 在编辑器扫描前对 headless 不可见），相关节点
## 一律无类型引用 + duck typing，鬼魂识别走 group `&"chase_ghost"`。

signal run_reset ## 一次黑幕全复位完成（断言钩子）
signal chase_won ## 鬼魂死亡，追逐成功结束

enum Phase { TUTORIAL, CHASE, GHOST_DEAD }

const LOCK_SOURCE := &"chase_reset"
const GROUND_THICKNESS: float = 400.0
const GROUND_EDGE_MARGIN: float = 600.0
const FADE_OUT_SECONDS: float = 0.45
const FADE_HOLD_SECONDS: float = 0.25
const FADE_IN_SECONDS: float = 0.45
## 出生点离左端锁门的距离（px，不随速度缩放）。
const SPAWN_MARGIN: float = 150.0
## 鬼魂蛰伏位在窗户右侧的偏移（px）。
const GHOST_HOME_OFFSET: float = 60.0

@export_group("Layout（旅行秒 × player.move_speed）")
@export_range(0.5, 10.0, 0.1) var spawn_to_trap_a_seconds: float = 2.0
## 必须 > 陷阱 A 的安全窗（否则无神之力也能冲过去）、< DreamGap 持续 3s。
@export_range(0.2, 5.0, 0.1) var trap_a_width_seconds: float = 1.0
## 必须 ≥ DreamGap 满持续 3s + 冷却 2s，教学段才不会顶着冷却撞 B。
@export_range(1.0, 15.0, 0.1) var trap_a_to_b_seconds: float = 5.0
@export_range(0.1, 3.0, 0.05) var trap_b_width_seconds: float = 0.4
@export_range(0.5, 10.0, 0.1) var trap_b_to_window_seconds: float = 2.5

var _body: Player = null
var _phase: Phase = Phase.TUTORIAL
var _is_resetting: bool = false
var _reset_count: int = 0
var _won_count: int = 0
## 已计数的陷阱命中（陷阱节点 → true）："必须两个都踩到"由它保证。
var _counted_hits: Dictionary = {}
var _defaults: Dictionary = {}

# 布局结果（世界 x，供 HUD / 传送 / 断言用）。
var _a_left: float = 0.0
var _a_right: float = 0.0
var _b_left: float = 0.0
var _b_right: float = 0.0
var _window_x: float = 0.0
var _length: float = 0.0

var _pass_count: int = 0
var _fail_count: int = 0

# 组件引用刻意不标类型（headless 全局类名扫描问题，见文件头）。
@onready var _trap_a = $TrapA
@onready var _trap_b = $TrapB
@onready var _ghost = $Ghost
@onready var _fade = $ScreenFade
@onready var _window: Area2D = $WindowTrigger
@onready var _spawn: Marker2D = $SpawnPoint
@onready var _camera: Camera2D = $Camera2D
@onready var _ground_shape: CollisionShape2D = $Geometry/Ground/GroundShape
@onready var _floor_visual: Polygon2D = $Geometry/FloorVisual
@onready var _left_door: StaticBody2D = $Geometry/LeftDoor
@onready var _right_wall: StaticBody2D = $Geometry/RightWall
@onready var _debug_zones: Node2D = $DebugZones
@onready var _zone_a_overlay: Polygon2D = $DebugZones/ZoneAOverlay
@onready var _zone_b_overlay: Polygon2D = $DebugZones/ZoneBOverlay
@onready var _hud: PanelContainer = $UI/HudPanel
@onready var _info: Label = $UI/HudPanel/Rows/InfoLabel
@onready var _event: Label = $UI/MsgPanel/Rows/EventLabel


func _ready() -> void:
	_body = get_node(player_path) as Player
	_defaults = {
		"speed_ratio": _ghost.speed_ratio,
		"cycle_period": _trap_a.cycle_period,
		"safe_duration": _trap_a.safe_duration,
		"stun_duration": _ghost.stun_duration,
	}
	# 布局必须先算好：LevelBase._ready() 会按 SpawnPoint 的位置放人。
	_apply_layout()
	super._ready()
	_ghost.set_player(_body)
	_wire()
	_camera.make_current()
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _process(_delta: float) -> void:
	_update_camera()
	if _hud.visible:
		_info.text = "\n".join(_hud_rows())


# --- 布局 ---------------------------------------------------------------------

func _apply_layout() -> void:
	var v: float = _body.move_speed
	var spawn_x := SPAWN_MARGIN
	_a_left = spawn_x + spawn_to_trap_a_seconds * v
	_a_right = _a_left + trap_a_width_seconds * v
	_b_left = _a_right + trap_a_to_b_seconds * v
	_b_right = _b_left + trap_b_width_seconds * v
	_window_x = _b_right + trap_b_to_window_seconds * v
	_length = _window_x + 260.0

	_spawn.position = Vector2(spawn_x, 0.0)
	_trap_a.position = Vector2((_a_left + _a_right) * 0.5, 0.0)
	_trap_a.set_zone_width(_a_right - _a_left)
	_trap_b.position = Vector2((_b_left + _b_right) * 0.5, 0.0)
	_trap_b.set_zone_width(_b_right - _b_left)
	_window.position = Vector2(_window_x, 0.0)
	_ghost.set_home_position(Vector2(_window_x + GHOST_HOME_OFFSET, 0.0))
	_left_door.position = Vector2(40.0, 0.0)
	_right_wall.position = Vector2(_length, 0.0)

	var rect := _ground_shape.shape as RectangleShape2D
	rect.size = Vector2(_length + GROUND_EDGE_MARGIN * 2.0, GROUND_THICKNESS)
	_ground_shape.position = Vector2(_length * 0.5, GROUND_THICKNESS * 0.5)
	_floor_visual.polygon = PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(_length, 0.0),
		Vector2(_length, 26.0), Vector2(0.0, 26.0),
	])
	_zone_a_overlay.polygon = PackedVector2Array([
		Vector2(_a_left, -150.0), Vector2(_a_right, -150.0),
		Vector2(_a_right, 0.0), Vector2(_a_left, 0.0),
	])
	_zone_b_overlay.polygon = PackedVector2Array([
		Vector2(_b_left, -150.0), Vector2(_b_right, -150.0),
		Vector2(_b_right, 0.0), Vector2(_b_left, 0.0),
	])


## 只横向跟人、纵向固定；两端贴边停住。headless 下是 64×64 假视口，数字不可信。
func _update_camera() -> void:
	var view := get_viewport_rect().size
	var cam_x := _body.global_position.x
	if _length > view.x:
		cam_x = clampf(cam_x, view.x * 0.5, _length - view.x * 0.5)
	else:
		cam_x = _length * 0.5
	_camera.global_position = Vector2(cam_x, -220.0)


# --- 编排接线 -------------------------------------------------------------------

func _wire() -> void:
	_trap_a.player_hit.connect(_on_trap_player_hit)
	_trap_b.player_hit.connect(_on_trap_player_hit)
	_trap_a.ghost_hit.connect(_on_trap_ghost_hit.bind(_trap_a))
	_trap_b.ghost_hit.connect(_on_trap_ghost_hit.bind(_trap_b))
	_ghost.caught_player.connect(_on_player_caught)
	_ghost.hit_taken.connect(_on_ghost_wounded)
	_ghost.died.connect(_on_ghost_died)
	_window.body_entered.connect(_on_window_entered)


func _on_window_entered(body: Node2D) -> void:
	if not (body is Player) or _phase != Phase.TUTORIAL or _is_resetting:
		return
	_phase = Phase.CHASE
	_ghost.activate()
	_show("家丁的鬼魂从窗户里冒了出来——快往回跑！")


func _on_trap_player_hit(_player: Player) -> void:
	_begin_full_reset()


func _on_player_caught(_player: Player) -> void:
	if _is_resetting:
		return # 鬼魂每帧扫 overlap，黑幕期间会连发
	_show("被家丁抓住了。")
	_begin_full_reset()


func _on_trap_ghost_hit(ghost, trap) -> void:
	if _counted_hits.has(trap) or _is_resetting:
		return
	_counted_hits[trap] = true
	ghost.take_trap_hit()


func _on_ghost_wounded(remaining_hp: int) -> void:
	_show("家丁被陷阱击中，还剩 %d 条命——引去另一个陷阱！" % remaining_hp)


func _on_ghost_died() -> void:
	_phase = Phase.GHOST_DEAD
	_won_count += 1
	chase_won.emit()
	_show("家丁被陷阱击毙。走廊安静了下来。")


# --- 黑幕全复位（流程照搬 BacktrackTrap._do_reset()，另加三方复位）------------------

func _begin_full_reset() -> void:
	if _is_resetting:
		return
	_is_resetting = true
	_do_full_reset()


func _do_full_reset() -> void:
	_body.lock_input(LOCK_SOURCE)
	_body.velocity = Vector2.ZERO
	if _fade != null:
		await _fade.fade_out(FADE_OUT_SECONDS)
	_reset_run_state()
	if FADE_HOLD_SECONDS > 0.0:
		await get_tree().create_timer(FADE_HOLD_SECONDS, true, false, true).timeout
	if _fade != null:
		await _fade.fade_in(FADE_IN_SECONDS)
	# 淡入期间闸门照常走相位：重获控制前再归零一次，让每次重开的
	# 闸门节奏从同一相位起步（确定性 = 公平的重试）。
	_trap_a.reset_trap()
	_body.unlock_input(LOCK_SOURCE)
	_is_resetting = false
	_reset_count += 1
	run_reset.emit()


func _reset_run_state() -> void:
	WorldTimeManager.reset_state()
	_body.global_position = get_default_spawn_position()
	_body.velocity = Vector2.ZERO
	_body.set_spawn_point(_body.global_position)
	_ghost.reset_ghost()
	_trap_a.reset_trap()
	_trap_b.reset_trap()
	_counted_hits.clear()
	_phase = Phase.TUTORIAL


func _exit_tree() -> void:
	# 黑幕中途卸载场景时把锁还掉（LevelBase 进关也会兜底清理）。
	if _is_resetting and _body != null:
		_body.unlock_input(LOCK_SOURCE)


# --- HUD ----------------------------------------------------------------------

func _hud_rows() -> PackedStringArray:
	var rows := PackedStringArray()
	var gap: float = _ghost.global_position.x - _body.global_position.x
	rows.append("阶段  %s   重置 %d 次   已计命中 %d/2" % [
		Phase.keys()[_phase], _reset_count, _counted_hits.size()])
	rows.append("神之力  %s   剩余 %.2fs / 冷却 %.2fs" % [
		WorldTimeManager.SlowTimeState.keys()[WorldTimeManager.current_state],
		WorldTimeManager.get_active_time_remaining(),
		WorldTimeManager.get_cooldown_time_remaining()])
	rows.append("玩家  x=%d   进度 %d%%" % [
		int(_body.global_position.x),
		roundi(_body.global_position.x / maxf(_length, 1.0) * 100.0)])
	rows.append("家丁  %s   HP %d   x=%d   与玩家差 %d px（%.2f 玩家秒）" % [
		_ghost.get_state_name(), _ghost.get_hp(), int(_ghost.global_position.x),
		int(absf(gap)), absf(gap) / maxf(_body.move_speed, 1.0)])
	rows.append("陷阱A  相位 %.2f / %.2f   %s%s   安全窗 %.2fs" % [
		_trap_a.get_cycle_time(), _trap_a.cycle_period,
		"危险" if _trap_a.is_dangerous() else "安全",
		"（冻结）" if WorldTimeManager.is_slow_time_active() else "",
		_trap_a.safe_duration])
	rows.append("陷阱B  %s" % ("显形（可过）" if _trap_b.is_revealed() else "伪装（致命）"))
	rows.append("参数  鬼魂速度比 ×%.2f   硬直 %.2fs" % [
		_ghost.speed_ratio, _ghost.stun_duration])
	rows.append("布局  A[%d,%d]  B[%d,%d]  窗 %d  全长 %d" % [
		int(_a_left), int(_a_right), int(_b_left), int(_b_right),
		int(_window_x), int(_length)])
	return rows


func _show(message: String) -> void:
	_event.text = message
	print("[LAB:chase] ", message)


# --- 调参按键 -------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_BRACKETLEFT:
			_ghost.speed_ratio = maxf(0.5, _ghost.speed_ratio - 0.02)
		KEY_BRACKETRIGHT:
			_ghost.speed_ratio = minf(2.0, _ghost.speed_ratio + 0.02)
		KEY_MINUS:
			_trap_a.cycle_period = maxf(_trap_a.safe_duration + 0.1, _trap_a.cycle_period - 0.25)
		KEY_EQUAL:
			_trap_a.cycle_period += 0.25
		KEY_9:
			_trap_a.safe_duration = maxf(0.1, _trap_a.safe_duration - 0.1)
		KEY_0:
			_trap_a.safe_duration = minf(_trap_a.cycle_period - 0.1, _trap_a.safe_duration + 0.1)
		KEY_COMMA:
			_ghost.stun_duration = maxf(0.2, _ghost.stun_duration - 0.2)
		KEY_PERIOD:
			_ghost.stun_duration += 0.2
		KEY_G:
			if _phase == Phase.TUTORIAL and not _is_resetting:
				_phase = Phase.CHASE
				_ghost.activate()
		KEY_K:
			_ghost.reset_ghost()
			_counted_hits.clear()
			_phase = Phase.TUTORIAL
		KEY_R:
			_begin_full_reset()
		KEY_1:
			_ghost.speed_ratio = _defaults["speed_ratio"]
			_trap_a.cycle_period = _defaults["cycle_period"]
			_trap_a.safe_duration = _defaults["safe_duration"]
			_ghost.stun_duration = _defaults["stun_duration"]
		KEY_2:
			_place(_spawn.position.x)
		KEY_3:
			_place(_b_left - 250.0)
		KEY_4:
			_place(_window_x - 320.0)
		KEY_H:
			_hud.visible = not _hud.visible
		KEY_F1:
			_debug_zones.visible = not _debug_zones.visible
		_:
			return
	get_viewport().set_input_as_handled()


func _place(x: float) -> void:
	_body.global_position = Vector2(x, 0.0)
	_body.velocity = Vector2.ZERO


# --- headless 自动断言 -----------------------------------------------------------

func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:chase] %s  %s" % ["PASS" if condition else "FAIL", label])


## 逐物理帧轮询条件，超时返回当前值。
func _until(cond: Callable, max_frames: int = 600) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return bool(cond.call())


func _wait_frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _run_self_test() -> void:
	print("[TEST:chase] --- self-test start ---")
	await _wait_frames(2)

	# --- 1 基线 ---
	_check(_body.movement_mode == MovementMode.Mode.SIDE_SCROLL, "移动模式 SIDE_SCROLL")
	_check(_body.jump_enabled == false, "禁跳跃已下发")
	_check(_body.global_position.distance_to(get_default_spawn_position()) < 4.0, "出生在最左端出生点")
	_check(WorldTimeManager.current_state == WorldTimeManager.SlowTimeState.READY, "神之力初始 READY")
	_check(_ghost.is_dormant() and not _ghost.visible, "家丁开局蛰伏隐藏")

	# --- 2 陷阱 A：无神之力必重置 ---
	var resets := _reset_count
	_place(_a_left - 100.0)
	_trap_a.set_cycle_time(0.0) # 最宽容的进入时机：安全窗刚开
	Input.action_press(&"move_right")
	var reset_began := await _until(func() -> bool: return _is_resetting, 600)
	Input.action_release(&"move_right")
	_check(reset_began, "A 无神之力：进入后被命中")
	await _until(func() -> bool: return _reset_count > resets, 600)
	_check(_body.global_position.distance_to(get_default_spawn_position()) < 4.0, "重置后回到出生点")
	_check(not _body.is_input_locked(), "重置后输入锁已释放")

	# --- 3 陷阱 A：开神之力可通过（冻结开窗口）---
	_place(_a_left - 80.0)
	_trap_a.set_cycle_time(0.0)
	_check(WorldTimeManager.request_slow_time(), "A 段 request_slow_time 成功")
	var t1: float = _trap_a.get_cycle_time()
	await _wait_frames(10)
	_check(is_equal_approx(t1, _trap_a.get_cycle_time()), "神之力期间 A 相位冻结")
	resets = _reset_count
	Input.action_press(&"move_right")
	var crossed := await _until(
		func() -> bool: return _body.global_position.x > _a_right + 60.0, 240)
	Input.action_release(&"move_right")
	_check(crossed and _reset_count == resets and not _is_resetting, "A 开神之力可通过")
	WorldTimeManager.reset_state()

	# --- 4 陷阱 B：无神之力必重置 ---
	resets = _reset_count
	_place(_b_left - 100.0)
	Input.action_press(&"move_right")
	reset_began = await _until(func() -> bool: return _is_resetting, 600)
	Input.action_release(&"move_right")
	_check(reset_began, "B 无神之力：踩上即被命中")
	await _until(func() -> bool: return _reset_count > resets, 600)

	# --- 5 陷阱 B：显形语义 ---
	_place(_b_left - 80.0)
	WorldTimeManager.reset_state()
	_check(WorldTimeManager.request_slow_time(), "B 段 request_slow_time 成功")
	await get_tree().physics_frame
	_check(_trap_b.is_revealed() and not _trap_b.is_lethal_to_player(), "神之力期间 B 显形且对玩家无害")
	_check(_trap_b.get_node("TrueFormVisual").visible
		and not _trap_b.get_node("DisguiseVisual").visible, "显形视觉切换正确")
	resets = _reset_count
	Input.action_press(&"move_right")
	crossed = await _until(
		func() -> bool: return _body.global_position.x > _b_right + 60.0, 240)
	Input.action_release(&"move_right")
	_check(crossed and _reset_count == resets, "B 开神之力可通过")
	WorldTimeManager.reset_state()
	await get_tree().physics_frame
	_check(_trap_b.is_lethal_to_player() and not _trap_b.is_revealed(), "神之力结束后 B 恢复伪装与杀伤")

	# --- 6 到窗触发追逐 ---
	_place(_window_x - 320.0)
	Input.action_press(&"move_right")
	var triggered := await _until(func() -> bool: return _phase == Phase.CHASE, 240)
	Input.action_release(&"move_right")
	_check(triggered, "到窗触发追逐")
	_place(_length * 0.5 - 3000.0) # 立刻拉远，避免冒出后原地被抓
	_check(await _until(func() -> bool: return _ghost.is_chasing(), 240), "冒出后进入追击")

	# --- 7 追击方向 ---
	var mid := _length * 0.5
	_ghost.global_position = Vector2(mid, 0.0)
	_place(mid - 3000.0)
	await get_tree().physics_frame
	var gx: float = _ghost.global_position.x
	await _wait_frames(5)
	_check(_ghost.global_position.x < gx, "追击朝左逼近玩家")
	_ghost.global_position = Vector2(mid, 0.0)
	_place(mid + 3000.0)
	await get_tree().physics_frame
	gx = _ghost.global_position.x
	await _wait_frames(5)
	_check(_ghost.global_position.x > gx, "玩家在右侧时追击转向")

	# --- 10 鬼魂吃减速 ---
	# 注意玩家采样点必须落在两陷阱之间的安全地带（mid-4000 会站进 A 的杀伤区）。
	_ghost.global_position = Vector2(mid, 0.0)
	_place(mid - 3000.0)
	await get_tree().physics_frame
	var x0: float = _ghost.global_position.x
	await _wait_frames(12)
	var d_normal := absf(_ghost.global_position.x - x0)
	WorldTimeManager.reset_state()
	_check(WorldTimeManager.request_slow_time(), "追击中 request_slow_time 成功")
	await get_tree().physics_frame
	x0 = _ghost.global_position.x
	await _wait_frames(12)
	var d_slow := absf(_ghost.global_position.x - x0)
	WorldTimeManager.reset_state()
	var ratio := d_slow / maxf(d_normal, 0.001)
	_check(absf(ratio - WorldTimeManager.slow_time_scale) < 0.08,
		"鬼魂吃减速（位移比 %.2f ≈ %.2f）" % [ratio, WorldTimeManager.slow_time_scale])

	# --- 8a 鬼踩 B：第一击 + 同陷阱去重 ---
	_place(_b_left - 2500.0)
	_ghost.global_position = Vector2(_b_right + 150.0, 0.0)
	await get_tree().physics_frame
	var first_hit := await _until(func() -> bool: return _ghost.get_hp() == 1, 600)
	if not first_hit:
		print("[LAB:chase] DEBUG 8a 超时 鬼=%s hp=%d x=%.0f 玩家 x=%.0f" % [
			_ghost.get_state_name(), _ghost.get_hp(), _ghost.global_position.x,
			_body.global_position.x])
	_check(first_hit, "鬼踩 B 第一击：HP 2→1")
	_check(_ghost.is_stunned(), "第一击后硬直")
	_check(await _until(func() -> bool: return _ghost.is_chasing(), 600), "硬直结束恢复追击")
	_ghost.global_position = Vector2(_b_right + 150.0, 0.0)
	await _until(func() -> bool: return _ghost.global_position.x < _b_left - 80.0, 600)
	_check(_ghost.get_hp() == 1, "同一陷阱重踩不再扣血")

	# --- 8b 鬼踩 A：第二击死亡 ---
	_place(_a_left - 2500.0)
	_ghost.global_position = Vector2(_a_right + 150.0, 0.0)
	_trap_a.set_cycle_time(_trap_a.safe_duration + 0.05)
	_check(await _until(func() -> bool: return _ghost.is_dead(), 600), "鬼踩 A 第二击：死亡")
	_check(_phase == Phase.GHOST_DEAD, "追逐进入成功态")
	_check(_won_count >= 1, "chase_won 已发出")

	# --- 9 被抓全复位 ---
	_begin_full_reset()
	resets = _reset_count
	await _until(func() -> bool: return _reset_count > resets, 600)
	_check(_phase == Phase.TUTORIAL and _ghost.is_dormant(), "手动全复位回教学段")
	_place(_window_x - 320.0)
	Input.action_press(&"move_right")
	await _until(func() -> bool: return _phase == Phase.CHASE, 240)
	Input.action_release(&"move_right")
	await _until(func() -> bool: return _ghost.is_chasing(), 240)
	resets = _reset_count
	_ghost.global_position = _body.global_position
	_check(await _until(func() -> bool: return _reset_count > resets, 600), "被抓触发黑幕重置")
	_check(_body.global_position.distance_to(get_default_spawn_position()) < 4.0, "被抓后回最左端")
	_check(not _body.is_input_locked(), "被抓重置后输入锁已释放")
	_check(_ghost.is_dormant() and _ghost.get_hp() == _ghost.max_hp, "鬼魂复位回蛰伏满血")
	_check(_ghost.global_position.distance_to(
		Vector2(_window_x + GHOST_HOME_OFFSET, 0.0)) < 4.0, "鬼魂回到窗位")
	_check(_trap_a.get_cycle_time() < 0.35, "A 相位已复位")
	_check(_trap_b.is_lethal_to_player() and not _trap_b.is_revealed(), "B 回伪装态")
	_check(WorldTimeManager.current_state == WorldTimeManager.SlowTimeState.READY
		and is_equal_approx(WorldTimeManager.world_time_scale, 1.0), "神之力回 READY / 倍率 1.0")
	_check(_counted_hits.is_empty(), "命中计数已清空")

	print("[TEST:chase] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	print("[TEST:chase] MANUAL: 追逐全程时长（目标 20–40s）、被抓判定的宽容手感、")
	print("[TEST:chase] MANUAL: 冷却窗口的压迫感（A→B 间距 vs 鬼魂速度比）需开窗真人调参。")
	if DisplayServer.get_name() == "headless":
		get_tree().quit(_fail_count)
