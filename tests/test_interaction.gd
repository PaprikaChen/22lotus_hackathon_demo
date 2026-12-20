extends LevelBase
## Test room: unified interaction system.
##
## Contents: SignA (dialogue-sim 0.5 s), SignB (adjacent to A, higher
## priority), OneShotC, LockedD (needs test.interaction.locked_door_key with a blocked
## fallback). Automated on start ([TEST:interaction] lines): target picking,
## priority overlap, prompt clearing, one-shot consumption, flag gating with
## fallback, input lock during simulated dialogue, inspection state
## (UNSEEN → SEEN → UPDATED, revisit prompt/text, save round trip).
## Manual: walk with A/D and press E to interact; prompt label follows.

const TextInteractableScript := preload("res://scripts/components/text_interactable.gd")
const PromptScene := preload("res://scenes/ui/interaction_prompt.tscn")
const NOTE_FLAG := &"test.interaction.inspected.note"
const GATED_NOTE_FLAG := &"test.interaction.inspected.gated_note"
const GATE_FLAG := &"test.interaction.note_gate"

@onready var _p: CharacterBody2D = get_node(player_path)
@onready var _detector: InteractionDetector = _p.get_node("InteractionDetector")
@onready var _prompt_label: Label = $UI/PromptLabel
@onready var _result_label: Label = $UI/ResultLabel
@onready var _sign_a: Interactable = $World/SignA
@onready var _sign_b: Interactable = $World/SignB
@onready var _one_shot_c: Interactable = $World/OneShotC
@onready var _locked_d: Interactable = $World/LockedD

var _pass_count: int = 0
var _fail_count: int = 0


func _ready() -> void:
	super._ready()
	_detector.prompt_changed.connect(_on_prompt_changed)
	# On-screen feedback so manual testing does not depend on the console.
	for obj: Interactable in [_sign_a, _sign_b, _one_shot_c, _locked_d]:
		obj.interacted.connect(_on_object_interacted.bind(obj))
		obj.interaction_blocked.connect(_on_object_blocked.bind(obj))
	# Picked-up one-shot visibly disappears.
	_one_shot_c.interacted.connect(
		func(_player: Node) -> void: (_one_shot_c.get_node("Visual") as Polygon2D).visible = false)
	_run_self_test.call_deferred()


func _on_prompt_changed(text: String) -> void:
	_prompt_label.text = "[E] %s" % text if not text.is_empty() else ""


func _on_object_interacted(_player: Node, obj: Interactable) -> void:
	_result_label.text = "已触发：%s（%s）" % [obj.display_name, obj.prompt_text]


func _on_object_blocked(_player: Node, obj: Interactable) -> void:
	_result_label.text = "无法触发：%s —— %s" % [obj.display_name, obj.get_interaction_prompt()]


func _check(cond: bool, label: String) -> void:
	if cond:
		_pass_count += 1
		print("[TEST:interaction] PASS  %s" % label)
	else:
		_fail_count += 1
		print("[TEST:interaction] FAIL  %s" % label)


## Teleports the player and waits for the physics server to refresh overlaps.
func _move_player_to(pos: Vector2) -> void:
	_p.global_position = pos
	_p.velocity = Vector2.ZERO
	for i in 3:
		await get_tree().physics_frame


func _run_self_test() -> void:
	print("[TEST:interaction] --- self-test start ---")

	# Single object in range.
	await _move_player_to(_one_shot_c.global_position + Vector2(0, -30))
	_check(_detector.get_current_target() == _one_shot_c, "nearest single object targeted")

	# Out of range clears target and prompt.
	await _move_player_to(Vector2(150, 420))
	_check(_detector.get_current_target() == null, "target cleared after leaving range")
	_check(_prompt_label.text.is_empty(), "prompt cleared after leaving range")

	# Two overlapping objects: higher priority wins.
	await _move_player_to((_sign_a.global_position + _sign_b.global_position) / 2.0 + Vector2(0, -30))
	_check(_detector.get_current_target() == _sign_b,
		"higher-priority object wins in overlap (B over A)")

	# One-shot consumes exactly once and drops out of targeting.
	_one_shot_c.interact(_p)
	_one_shot_c.interact(_p)
	_check(_one_shot_c.interact_count == 1, "one-shot object fires exactly once")
	await _move_player_to(_one_shot_c.global_position + Vector2(0, -30))
	_check(_detector.get_current_target() != _one_shot_c,
		"consumed one-shot no longer targeted")

	# Flag-gated object: blocked fallback first, works after flag is set.
	await _move_player_to(_locked_d.global_position + Vector2(0, -30))
	_check(_locked_d.get_interaction_prompt() == _locked_d.blocked_prompt_text,
		"blocked prompt shown while flag missing")
	_locked_d.interact(_p)
	_check(_locked_d.blocked_count == 1 and _locked_d.interact_count == 0,
		"blocked path taken while flag missing")
	StoryFlagManager.set_flag(&"test.interaction.locked_door_key")
	_locked_d.interact(_p)
	_check(_locked_d.interact_count == 1, "interaction works after flag set")
	_check(_locked_d.get_interaction_prompt() == _locked_d.prompt_text,
		"normal prompt restored after flag set")
	StoryFlagManager.clear_flag(&"test.interaction.locked_door_key")

	# Simulated dialogue locks input for its duration, then restores control.
	await _move_player_to(_sign_a.global_position + Vector2(-40, -30))
	_sign_a.interact(_p)
	await get_tree().physics_frame
	_check(_p.is_input_locked(), "input locked during simulated dialogue")
	_check(_p.get_state() == _p.State.INTERACT, "player state INTERACT during dialogue")
	await get_tree().create_timer(0.8).timeout
	_check(not _p.is_input_locked(), "input restored after dialogue ends")

	await _test_inspection_state()
	await _test_eye_prompt()

	print("[TEST:interaction] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	print("[TEST:interaction] MANUAL: E-key press path and no re-trigger while a dialogue holds the lock.")
	if DisplayServer.get_name() == "headless":
		get_tree().quit(_fail_count)


## 调查状态：探针是运行时建的 TextInteractable（无碰撞，只直接调用），
## 不改测试房场景。
func _test_inspection_state() -> void:
	for flag: StringName in [NOTE_FLAG, GATED_NOTE_FLAG, GATE_FLAG]:
		StoryFlagManager.clear_flag(flag)

	var note := _make_note(NOTE_FLAG)
	var states: Array[int] = []
	var texts: Array[String] = []
	note.inspect_state_changed.connect(func(s: Interactable.InspectState) -> void: states.append(s))
	note.text_requested.connect(func(t: String) -> void: texts.append(t))

	_check(note.get_inspect_state() == Interactable.InspectState.UNSEEN, "inspect: fresh note is UNSEEN")
	_check(note.get_interaction_prompt() == note.prompt_text, "inspect: UNSEEN uses prompt_text")

	note.interact(_p)
	_check(texts.back() == note.display_text and not note.is_revisit(),
		"inspect: first look shows display_text")
	_check(note.get_inspect_state() == Interactable.InspectState.SEEN
		and states.size() == 1 and states[0] == Interactable.InspectState.SEEN,
		"inspect: first look -> SEEN, signal once")
	_check(int(StoryFlagManager.get_value(NOTE_FLAG, -1)) == 0, "inspect: seen revision 0 stored in flag")
	_check(note.get_interaction_prompt() == note.revisit_prompt_text, "inspect: SEEN uses revisit_prompt_text")

	note.interact(_p)
	_check(texts.back() == note.revisit_text and note.is_revisit(), "inspect: second look shows revisit_text")
	_check(states.size() == 1, "inspect: re-looking at SEEN content emits nothing")

	note.set_content_revision(1)
	_check(note.get_inspect_state() == Interactable.InspectState.UPDATED and states.back() == Interactable.InspectState.UPDATED,
		"inspect: content bump -> UPDATED")
	_check(note.get_interaction_prompt() == note.prompt_text, "inspect: UPDATED falls back to prompt_text")
	note.interact(_p)
	_check(texts.back() == note.display_text and not note.is_revisit(),
		"inspect: first look after update is new content")
	_check(note.get_inspect_state() == Interactable.InspectState.SEEN and int(StoryFlagManager.get_value(NOTE_FLAG, -1)) == 1,
		"inspect: updated content seen -> SEEN at revision 1")

	# 读档往返：JSON 把 int 变 float，重建的节点要从 Flag 读回状态。
	var round_trip: Variant = JSON.parse_string(JSON.stringify(StoryFlagManager.get_save_data()))
	StoryFlagManager.load_save_data(round_trip as Dictionary)
	var reloaded := _make_note(NOTE_FLAG)
	_check(reloaded.get_inspect_state() == Interactable.InspectState.SEEN, "inspect: SEEN survives save round trip")
	reloaded.set_content_revision(1) # Director 的 _apply_ 在恢复链路里重放同一版本
	_check(reloaded.get_inspect_state() == Interactable.InspectState.SEEN, "inspect: restoring same revision stays SEEN")
	reloaded.set_content_revision(2)
	_check(reloaded.get_inspect_state() == Interactable.InspectState.UPDATED, "inspect: later bump after load -> UPDATED")

	var unsaved := _make_note(&"")
	unsaved.interact(_p)
	_check(unsaved.get_inspect_state() == Interactable.InspectState.SEEN, "inspect: unpersisted note tracks SEEN in memory")
	_check(_make_note(&"").get_inspect_state() == Interactable.InspectState.UNSEEN,
		"inspect: unpersisted state not shared between nodes")

	var gated := _make_note(GATED_NOTE_FLAG)
	gated.required_flag = GATE_FLAG
	gated.interact(_p)
	_check(gated.get_inspect_state() == Interactable.InspectState.UNSEEN, "inspect: blocked interaction does not count as seen")

	# 走探测器：SignA 前面已经被调查过（不持久化），提示应换成回顾提示。
	_sign_a.revisit_prompt_text = "再看一眼告示"
	await _move_player_to(_sign_a.global_position + Vector2(-80, -30))
	_check(_detector.get_current_target() == _sign_a and _prompt_label.text == "[E] 再看一眼告示",
		"inspect: detector prompt switches to revisit_prompt_text")

	for flag: StringName in [NOTE_FLAG, GATED_NOTE_FLAG, GATE_FLAG]:
		StoryFlagManager.clear_flag(flag)


## 眼睛图标：没看过 / 有新内容时呼吸，看过时变淡且恒定。运行时挂一个
## InteractionPrompt，不改测试房场景。
func _test_eye_prompt() -> void:
	var prompt := PromptScene.instantiate() as InteractionPrompt
	prompt.player_path = _p.get_path()
	$UI.add_child(prompt)
	var eye: CanvasItem = prompt.get_node("Eye")
	var dim := prompt.seen_alpha

	await _move_player_to(_sign_b.global_position + Vector2(80, -30))
	var unseen := await _sample_eye_alpha(eye, 40)
	_check(_detector.get_current_target() == _sign_b and unseen.y - unseen.x > 0.05 and unseen.x > dim + 0.05,
		"eye: unseen target breathes (alpha %.2f–%.2f)" % [unseen.x, unseen.y])

	# SignA 前面看过：切过去立刻是淡的，不从亮处渐变。
	await _move_player_to(_sign_a.global_position + Vector2(-80, -30))
	var seen := await _sample_eye_alpha(eye, 40)
	_check(_detector.get_current_target() == _sign_a and absf(seen.x - dim) < 0.01 and absf(seen.y - dim) < 0.01,
		"eye: seen target dim and still (alpha %.2f–%.2f)" % [seen.x, seen.y])

	_sign_a.set_content_revision(1)
	await get_tree().create_timer(0.5).timeout
	var updated := await _sample_eye_alpha(eye, 40)
	_check(updated.y - updated.x > 0.05 and updated.x > dim + 0.05,
		"eye: updated content breathes again (alpha %.2f–%.2f)" % [updated.x, updated.y])

	_sign_a.interact(_p)
	await get_tree().create_timer(0.5).timeout
	var reseen := await _sample_eye_alpha(eye, 20)
	_check(absf(reseen.x - dim) < 0.01 and absf(reseen.y - dim) < 0.01,
		"eye: re-seen content fades back to dim (alpha %.2f–%.2f)" % [reseen.x, reseen.y])

	prompt.queue_free()
	await get_tree().create_timer(0.6).timeout # 等 SignA 的模拟对话放开输入锁


## 按物理帧（固定 60Hz，headless 下也跟真实时间走）采样，返回 (最小, 最大)。
func _sample_eye_alpha(eye: CanvasItem, frames: int) -> Vector2:
	var lo := INF
	var hi := -INF
	for i in frames:
		await get_tree().physics_frame
		lo = minf(lo, eye.modulate.a)
		hi = maxf(hi, eye.modulate.a)
	return Vector2(lo, hi)


func _make_note(flag: StringName) -> TextInteractableScript:
	var note := TextInteractableScript.new()
	note.prompt_text = "看信"
	note.revisit_prompt_text = "再看看信"
	note.display_text = "整封长信"
	note.revisit_text = "还是那封信。"
	note.inspected_flag = flag
	$World.add_child(note)
	return note
