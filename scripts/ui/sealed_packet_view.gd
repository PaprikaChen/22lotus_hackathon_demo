extends "res://scripts/ui/inspect_inset_view.gd"
## 没打开的药包近景：表层药签可以撕下来，露出底下那张。
## 打开、收起、离开键都沿用点选细看的画中画，这里只多管那张能撕的纸（peel_slip.gd）。
## 撕没撕过由调用方记，打开前用 `set_peeled()` 告诉它。

signal _peel_ended(done: bool)

## 药签飘走之后停多久才算完（留给玩家看清底下那张）。
@export_range(0.0, 3.0, 0.05, "suffix:s") var reveal_seconds: float = 0.8

@onready var _slip: ColorRect = $Root/Frame/Base/SlipTop
@onready var _peel_sound: AudioStreamPlayer = $PeelSound


func _ready() -> void:
	super()
	_slip.connect(&"torn", _on_slip_torn)
	_slip.connect(&"peeled", _on_slip_peeled)
	leave_requested.connect(_peel_ended.emit.bind(false))


func set_peeled(peeled: bool) -> void:
	_slip.call("reset", peeled)


func is_peeled() -> bool:
	return _slip.call("is_gone")


## 开放撕纸，等到撕下来（true）或者没撕就按键离开（false）才返回。
func wait_for_peel() -> bool:
	begin_inspecting()
	return await _peel_ended


## 撕下来的那一刻起不再认离开键，等纸飘走。
func _on_slip_torn() -> void:
	_peel_sound.play()
	pause_inspecting()


func _on_slip_peeled() -> void:
	await get_tree().create_timer(reveal_seconds).timeout
	_peel_ended.emit(true)


func _refresh() -> void:
	super()
	_slip.set(&"active", _interactive)
