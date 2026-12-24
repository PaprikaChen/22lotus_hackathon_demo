extends StoryDirector
## 游廊初入幻境、试跳、匾额与廊中文字的独白。教学暂停及机关相位由关卡负责。

signal enter_finished ## 从 c03 昏倒进来：黑幕退完（测试钩子）

const STORY_LOCK := &"hallway_intro"
## 从 c03 墙下昏倒进来（黑着屏切过来）的交接 Flag：进关先黑着停住，再慢慢亮起，亮完才开口。
const FLAG_ENTER_FADE_PENDING := &"hallway_chase.enter_fade_pending"
## 一共黑多久（用户 2026-12-24 定）：从 c03 黑下来算起，切关加载的时间包含在内。
const ENTER_BLACK_SECONDS: float = 2.0
const ENTER_FADE_IN_SECONDS: float = 2.0
const WINDOW_SEEN := &"hallway_chase.window_encounter_seen"
@onready var _encounter: Cutscene = $"../WindowEncounter"
const TEXT_SEEN := &"hallway_chase.precepts_seen"
## 初见规训，先左一步再右一步。独白出现时便可自己走出去。
const PRECEPTS_STEPS := [
	[-1, 0.35, 0.32],
	[-1, 0.0, 0.22],
	[1, 0.35, 0.32],
	[1, 0.0, 0.3],
]
## 家丁的死亡演出一开始，配乐用多久慢慢淡到停。演出从开场到家丁散尽约 4.1 秒，默认正好散完就静。
@export_range(0.0, 15.0, 0.1, "suffix:s") var bgm_win_fade_seconds: float = 4.0

const LookAround := preload("res://scripts/narrative/look_around_sequence.gd")
const SCARED := preload("res://assets/art/sprites/liniang/liniang_portrait_scared.png")
@onready var _text_trigger: Area2D = $"../PreceptsTrigger"
@onready var _player: Player = $"../Player"
@onready var _dialogue: CanvasLayer = $"../DialogueBox"
@onready var _fade: ScreenFade = $"../ScreenFade"
## 关卡配乐。场景里关掉了进关自动播放：开场试跳落地后的对白读完，才慢慢淡入（时长在节点上调）。
@onready var _bgm: LevelBgm = $"../Bgm"

## 上一关黑下来的时刻（毫秒）；-1 = 不知道（读档进来），从进关算起。
static var _black_since_msec: int = -1


## c03 黑着屏切过来之前调：记下从这一刻开始黑，本关据此补足剩下的黑。
static func mark_black_start() -> void:
	_black_since_msec = Time.get_ticks_msec()


func _connect_actors() -> void:
	_level.connect(&"ghost_trapped_in_river", _on_ghost_trapped_in_river)
	_level.connect(&"window_reached", _on_window_reached)
	_level.connect(&"plaque_approached", _on_plaque_approached)
	_level.connect(&"chase_won", _on_chase_won)
	_text_trigger.body_entered.connect(_on_precepts_entered)


func _on_ghost_trapped_in_river() -> void:
	_dialogue.show_subtitle("河只能困它一时……引去匾额下，或许能拦住它！", 5.0)


## 死亡演出开始的那一刻发出。演出期间世界是暂停的，LevelBgm 的淡出不受影响；停了就不再响。
func _on_chase_won() -> void:
	_bgm.fade_out(bgm_win_fade_seconds)


func _restore_story_state() -> void:
	_apply_precepts()
	# 第一帧就要是黑的，不然切过来会先闪一下游廊。
	if StoryFlagManager.has_flag(FLAG_ENTER_FADE_PENDING):
		_fade.set_opaque(true)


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
	_level.begin_precepts()
	await LookAround.play(_player, PRECEPTS_STEPS, get_tree())
	_level.focus_on_precepts()
	_player.end_interaction(STORY_LOCK)
	_dialogue.show_subtitle("这些话……", 1.55)


func _on_story_ready() -> void:
	if StoryFlagManager.has_flag(_level.FLAG_GHOST_DEFEATED):
		return
	# 中途读档不把丽娘拉回开场，也不在危险地形上试跳。
	var plays_opening: bool = _level.jump_tutorial_enabled \
		and _player.global_position.is_equal_approx(_level.get_default_spawn_position())
	var enters_from_black := StoryFlagManager.has_flag(FLAG_ENTER_FADE_PENDING)
	if not plays_opening and not enters_from_black:
		_bgm.fade_in()  # 中途读档：开场早就演过了，配乐直接接上
		return
	_player.begin_interaction(STORY_LOCK)
	if enters_from_black:
		await _enter_from_black()
	if plays_opening:
		await _play_opening()
	_player.end_interaction(STORY_LOCK)
	_bgm.fade_in()


## 黑着停住 → 慢慢亮起。这里不另外存档：离开 c03 时那一档带着交接 Flag，
## 读回来照样从黑幕和开场演起。
func _enter_from_black() -> void:
	# 按真实时间等：加载那一下卡顿也算在黑里，计时器数不准。
	var since := _black_since_msec if _black_since_msec >= 0 else Time.get_ticks_msec()
	_black_since_msec = -1
	var until := since + int(ENTER_BLACK_SECONDS * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	await _fade.fade_in(ENTER_FADE_IN_SECONDS)
	StoryFlagManager.clear_flag(FLAG_ENTER_FADE_PENDING)
	enter_finished.emit()


func _play_opening() -> void:
	# 前两句受惊脸，"罢了"那句转回平静（默认立绘）。翻完一句立刻开下一句，同一帧里不闪框。
	_dialogue.show_text("我这是在哪？", _scared_portrait(), "丽娘")
	await _dialogue.closed
	while not _player.is_on_floor():
		await get_tree().physics_frame
	if _player.scripted_jump(0.8):
		await get_tree().physics_frame
		while not _player.is_on_floor() or _player.velocity.y < 0.0:
			await get_tree().physics_frame
	_dialogue.show_text("身体突然变得轻快了很多……", _scared_portrait(), "丽娘")
	await _dialogue.closed
	_dialogue.show_text("罢了，且往前头寻条出路罢。", null, "丽娘")
	await _dialogue.closed


func _on_plaque_approached() -> void:
	_player.begin_interaction(STORY_LOCK)
	_player.velocity.x = 0.0
	await _level.plaque_landed
	await get_tree().create_timer(0.18, false).timeout
	_dialogue.show_text("这匾额每落一回，便叫人吓得魂飞魄散……\n待它升起，若能借神之力定住片刻，兴许能过去。",
			_scared_portrait(), "丽娘")
	await _dialogue.closed
	_player.end_interaction(STORY_LOCK)
	_level.start_power_lesson()


## 只有第一次进窗区看变身；追逐失败沿用关卡原有的窗前重开。
func _on_window_reached() -> void:
	if _encounter.is_playing():
		return
	_dialogue.clear_subtitle()
	if StoryFlagManager.has_flag(WINDOW_SEEN):
		_level.start_window_chase()
		return
	_encounter.play()
	await _encounter.finished
	StoryFlagManager.set_flag(WINDOW_SEEN)
	_level.start_window_chase(true)
	_dialogue.show_subtitle.call_deferred("快逃！", 1.65, 38, Color("ff525a"), 4.0)


## 惊恐脸沿用默认立绘的裁切区域，和花窗现身那句一致。
func _scared_portrait() -> Texture2D:
	var normal := _dialogue.liniang_portrait as AtlasTexture
	if normal == null:
		return SCARED
	var portrait := AtlasTexture.new()
	portrait.atlas = SCARED
	portrait.region = normal.region
	return portrait
