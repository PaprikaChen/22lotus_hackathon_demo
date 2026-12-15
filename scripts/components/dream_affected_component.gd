class_name DreamAffectedComponent
extends Node
## Unified opt-in for world objects that react to DreamGap.
##
## Add as a child of an enemy / platform / trap and:
##  - TIME_SCALE: the owner drives its motion with get_scaled_delta(delta)
##    pulled from THIS component every physics frame (same pull model the
##    existing moving_platform.gd / test_enemy.gd use directly — those stay
##    as they are; new objects go through this component).
##  - VISUAL_REVEAL: the parent CanvasItem is hidden normally and shown while
##    DreamGap is active (or listen to the signals for custom presentation).
##
## Registration is signal-based (connect on _ready, auto-disconnect on free):
## nothing scans the scene tree, and the player never holds object references.

signal dream_gap_started
signal dream_gap_ended
signal reveal_changed(revealed: bool)

enum DreamEffectType { TIME_SCALE, VISUAL_REVEAL, BOTH }

@export var effect_type: DreamEffectType = DreamEffectType.TIME_SCALE

## Custom slow factor while DreamGap is active. < 0.0 means "use the global
## WorldTimeManager rate". 0.0 freezes the object completely.
@export var custom_time_scale: float = -1.0

## When the effect includes VISUAL_REVEAL, automatically toggle the parent
## CanvasItem's visibility. Disable to drive custom visuals via signals.
@export var auto_apply_reveal: bool = true

## 神之力开始后，用多少真实秒从原速渐渐慢到目标速度（缓出曲线：先快后慢）。
## 0 = 一开就到位（默认，旧行为）。收招时一律立即恢复原速。
@export_range(0.0, 2.0, 0.05) var ramp_seconds: float = 0.0

## 本次神之力开始的时刻（毫秒，真实时间）。
var _slow_started_msec: int = 0


func _ready() -> void:
	WorldTimeManager.slow_time_started.connect(_on_slow_time_started)
	WorldTimeManager.slow_time_ended.connect(_on_slow_time_ended)
	if affects_reveal():
		_apply_reveal(WorldTimeManager.is_slow_time_active())


# --- Public API -------------------------------------------------------------

func affects_time() -> bool:
	return effect_type == DreamEffectType.TIME_SCALE or effect_type == DreamEffectType.BOTH


func affects_reveal() -> bool:
	return effect_type == DreamEffectType.VISUAL_REVEAL or effect_type == DreamEffectType.BOTH


## Owners call this from _physics_process instead of using raw delta.
## Objects not affected by time (reveal-only / none) always get real delta.
func get_scaled_delta(delta: float) -> float:
	if not affects_time() or not WorldTimeManager.is_slow_time_active():
		return delta
	var target := custom_time_scale if custom_time_scale >= 0.0 \
		else WorldTimeManager.world_time_scale
	return delta * lerpf(1.0, target, get_ramp_progress())


## 渐慢进度 0..1（已缓出）：0 = 还是原速，1 = 已到目标速度。没开神之力为 0。
## 表现层（线稿、色调）可以读它和时间同步淡入。
func get_ramp_progress() -> float:
	if not WorldTimeManager.is_slow_time_active():
		return 0.0
	if ramp_seconds <= 0.0:
		return 1.0
	var t := clampf((Time.get_ticks_msec() - _slow_started_msec) / 1000.0 / ramp_seconds, 0.0, 1.0)
	return 1.0 - (1.0 - t) * (1.0 - t)


# --- Internal ---------------------------------------------------------------

func _on_slow_time_started() -> void:
	_slow_started_msec = Time.get_ticks_msec()
	dream_gap_started.emit()
	if affects_reveal():
		_apply_reveal(true)


func _on_slow_time_ended() -> void:
	dream_gap_ended.emit()
	if affects_reveal():
		_apply_reveal(false)


func _apply_reveal(revealed: bool) -> void:
	if auto_apply_reveal:
		var canvas := get_parent() as CanvasItem
		if canvas != null:
			canvas.visible = revealed
	reveal_changed.emit(revealed)
