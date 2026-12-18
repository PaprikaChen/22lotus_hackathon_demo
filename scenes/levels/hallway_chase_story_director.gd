extends StoryDirector
## 游廊初入幻境、试跳、匾额与廊中文字的独白。教学暂停及机关相位由关卡负责。

const STORY_LOCK := &"hallway_intro"
const WINDOW_SEEN := &"hallway_chase.window_encounter_seen"
@onready var _encounter: Cutscene = $"../WindowEncounter"
const TEXT_SEEN := &"hallway_chase.precepts_seen"
## 走上右端游廊一小段后先左一步、右一步，再说“这些文字……”：[朝向, 走速比例, 秒]。
const PRECEPTS_STEPS := [
	[-1, 0.35, 0.32],
	[-1, 0.0, 0.22],
	[1, 0.35, 0.32],
	[1, 0.0, 0.3],
]
const LookAround := preload("res://scripts/narrative/look_around_sequence.gd")
const SCARED := preload("res://assets/art/sprites/liniang/liniang_portrait_scared.png")
@onready var _text_trigger: Area2D = $"../PreceptsTrigger"
@onready var _player: Player = $"../Player"
@onready var _dialogue: CanvasLayer = $"../DialogueBox"


func _connect_actors() -> void:
	_level.connect(&"ghost_trapped_in_river", _on_ghost_trapped_in_river)
	_level.connect(&"window_reached", _on_window_reached)
	_level.connect(&"plaque_approached", _on_plaque_approached)
	_text_trigger.body_entered.connect(_on_precepts_entered)


func _on_ghost_trapped_in_river() -> void:
	_dialogue.show_subtitle("这个河能把它困住一下……再把它引到匾额处或许能拦住他！", 5.0)


func _restore_story_state() -> void:
	_apply_precepts()


func _apply_precepts() -> void:
	var seen := StoryFlagManager.has_flag(TEXT_SEEN) or StoryFlagManager.has_flag(_level.FLAG_GHOST_DEFEATED)
	_text_trigger.set_deferred(&"monitoring", not seen)


## 和花窗家丁现身是两件事：这里只看字，不碰追逐。
func _on_precepts_entered(body: Node2D) -> void:
	if body != _player or StoryFlagManager.has_flag(TEXT_SEEN) or _player.is_chase_mode():
		return
	StoryFlagManager.set_flag(TEXT_SEEN)
	_apply_precepts()
	_player.begin_interaction(STORY_LOCK)
	while not _player.is_on_floor():
		await get_tree().physics_frame
	_player.velocity.x = 0.0
	await LookAround.play(_player, PRECEPTS_STEPS, get_tree())
	# 只让丽娘驻足，字列在她眼前继续落下。
	_dialogue.show_text("这些文字……", null, "丽娘")
	await _dialogue.closed
	_player.end_interaction(STORY_LOCK)


func _on_story_ready() -> void:
	if StoryFlagManager.has_flag(_level.FLAG_GHOST_DEFEATED) or not _level.jump_tutorial_enabled:
		return
	# 中途读档不把丽娘拉回开场，也不在危险地形上试跳。
	if not _player.global_position.is_equal_approx(_level.get_default_spawn_position()):
		return
	_player.begin_interaction(STORY_LOCK)
	_dialogue.show_text("我这是来到了何处……", null, "丽娘")
	await _dialogue.closed
	while not _player.is_on_floor():
		await get_tree().physics_frame
	for strength: float in [0.68, 1.0]:
		if _player.scripted_jump(strength):
			await get_tree().physics_frame
			while not _player.is_on_floor() or _player.velocity.y < 0.0:
				await get_tree().physics_frame
			await get_tree().create_timer(0.22, false).timeout
	_dialogue.show_text("这段时间身子原本不好，走几步就要歇一歇。\n可为何现在，竟感到这样轻巧？", null, "丽娘")
	await _dialogue.closed
	_player.end_interaction(STORY_LOCK)


func _on_plaque_approached() -> void:
	_player.begin_interaction(STORY_LOCK)
	_player.velocity.x = 0.0
	await _level.plaque_landed
	await get_tree().create_timer(0.18, false).timeout
	_dialogue.show_text("这匾额每落一回，便叫人吓得魂飞魄散……\n待它升起，若能借神之力定住片刻，兴许便过得去。",
			_scared_portrait(), "丽娘")
	await _dialogue.closed
	_player.end_interaction(STORY_LOCK)
	_level.start_power_lesson()


## 只有第一次进窗区看变身；追逐失败沿用关卡原有的窗前重开。
func _on_window_reached() -> void:
	if _encounter.is_playing():
		return
	if StoryFlagManager.has_flag(WINDOW_SEEN):
		_level.start_window_chase()
		return
	_encounter.play()
	await _encounter.finished
	StoryFlagManager.set_flag(WINDOW_SEEN)
	_level.start_window_chase(true)


## 惊恐脸沿用默认立绘的裁切区域，和花窗现身那句一致。
func _scared_portrait() -> Texture2D:
	var normal := _dialogue.liniang_portrait as AtlasTexture
	if normal == null:
		return SCARED
	var portrait := AtlasTexture.new()
	portrait.atlas = SCARED
	portrait.region = normal.region
	return portrait
