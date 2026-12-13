extends StoryDirector
## courtyard_03 的剧情编排骨架。
##
## 负责三个调查点触发的丽娘对白，并在关卡状态恢复完成后自动存档。
##
## 回程墙下（香炉回忆之后，再次经过灯谜那段墙，x≈6950；和 c01 西墙是同一面墙）：
##   1. 三块箱子碎片（c01 西墙、c02 路上、香炉回忆）在墙下拼成一只箱子，拼好即存档
##   2. 站上去 → 前半段记忆（母亲坐在墙头的背影）→「她……翻出去了？」
##   3. 一声咳嗽，箱子开裂；墙外巡夜的灯笼沿着墙头移过来
##   4. 神之力第一次**自动觉醒**：世界变慢（约 3 秒），玩家要趁这段时间
##      跳下箱子、躲进旁边的暗处（HideSpot）
##   5. 时间恢复：箱子塌掉，灯笼停在墙头往下照
##      · 躲好了 → 灯走远，写 FLAG_WALL_ATTEMPT_FINISHED，右闸门打开
##      · 没躲好 → 被家丁抓住的演出 → 送回关卡开头（箱子保持拼好，记忆不重放）
## 游廊（hallway_chase）才是「学会主动用神之力」的教学，这里只是第一次不自觉地用出来。
## 所有台词都是占位，终稿归用户。

const SPEAKER_LINIANG := "丽娘"
const FLAG_LANTERNS_CHANGED := &"courtyard_03.lanterns_changed"
const FLAG_INCENSE_MEMORY_FINISHED := &"courtyard_03.incense_memory_finished"
const FLAG_INCENSE_RETURN_PENDING := &"courtyard_03.incense_memory_return_pending"
const LANTERN_CHANGE_LOCK := &"lantern_change"
const INCENSE_MEMORY_LOCK := &"incense_memory"
const INCENSE_MEMORY_SCENE := "res://scenes/levels/courtyard_03_incense_memory.tscn"
const RETURN_DIALOGUE := "原来……\n竟也有人这样盼过我。"
const INVESTIGATION_01_TEXT := "我方才是不是……已经路过这里了？"
const INVESTIGATION_02_TEXT := "这个佛像是在盯着我看吗……"
const INVESTIGATION_03_TEXT := "似乎是某人的墓碑。"
## 从香炉记忆回来时玩家落回的横坐标。回忆是在灯笼区触发的，回来后要站到
## 这里继续往前，所以不沿用存档里的进入坐标。
const RETURN_POSITION_X := 4500.0
## 香炉记忆做完之前，画面右缘和玩家都停在这里：右边的院子先不给看。
## 回忆结束后闸门和挡墙一起撤掉。
const RIGHT_GATE_X := 7900

# --- 回程墙下：拼箱 → 记忆 → 神之力躲灯 ---
## 箱子已在墙下拼好。存档点：之后被抓或退出重进，都从「站上箱子」开始。
const FLAG_BOX_ASSEMBLED := &"courtyard_03.box_assembled"
## 回程墙下这一段整段过关（躲过了巡夜的灯）。右闸门等它。
const FLAG_WALL_ATTEMPT_FINISHED := &"courtyard_03.wall_attempt_finished"
## 会话级（不存档）：前半段记忆演过了，被抓回来再站上去不重放。
const FLAG_WALL_MEMORY_SEEN := &"courtyard_03.wall_memory_seen"
const WALL_LOCK := &"courtyard_03_wall_attempt"
const SPEAKER_GUARD := "家丁"
const BOX_FIRST_THOUGHT := "又是这面墙……\n三块木板，够拼回一只箱子了。"
const MEMORY_AFTER_THOUGHT := "她……翻出去了？"
const COUGH_TEXT := "木头里的药气呛上来——\n咳……咳咳！"
const CAUGHT_LINE := "“谁在那儿？！”"
const ESCAPED_THOUGHT := "外头有人守着……\n就算箱子没塌，我也翻不过去。"
## 站上箱子时脚底的高度（地面 y=560，箱子高 100）。
const BOX_TOP_Y := 459.0
## 巡夜灯笼：起点在箱子东侧多远、正常速度（世界时间，慢时间里跟着变慢）、
## 最后飘到箱子上方用多久、在墙头往下照多久。
const LANTERN_START_OFFSET := 650.0
const LANTERN_SPEED := 420.0
const LANTERN_ARRIVE_SECONDS := 0.6
const LANTERN_SEARCH_SECONDS := 1.0
## 箱子开裂时最多歪多少（弧度）。
const BOX_CRACK_TILT := 0.12
const SENT_BACK_BLACK_SECONDS := 0.6

signal wall_attempt_completed ## 回程墙下这一段过关、操作已交还（测试钩子）
signal crisis_started ## 神之力自动觉醒、玩家可以动了（测试钩子）
signal sent_back ## 没躲好被抓、已送回关卡开头（测试钩子）

@export var dialogue_box_path: NodePath
@export var screen_fade_path: NodePath
@export var white_fade_path: NodePath
@export var player_path: NodePath
@export var camera_path: NodePath = ^"../FollowCamera2D"
@export var right_gate_wall_path: NodePath = ^"../Bounds/GateWallRight"
@export var lantern_one_changed_texture: Texture2D
@export var lantern_two_changed_texture: Texture2D

@onready var _courtyard: CourtyardLevel = get_node(level_path) as CourtyardLevel
@onready var _dialogue: Node = get_node_or_null(dialogue_box_path)
@onready var _player: Node2D = get_node_or_null(player_path) as Node2D
@onready var _investigation_01: Interactable = get_node_or_null(^"../Props/InvestigationPoint01") as Interactable
@onready var _investigation_02: Interactable = get_node_or_null(^"../Props/InvestigationPoint02") as Interactable
@onready var _investigation_03: Interactable = get_node_or_null(^"../Props/InvestigationPoint03") as Interactable
@onready var _lantern_change_trigger: Interactable = get_node_or_null(^"../Props/LanternChangeTrigger") as Interactable
@onready var _lantern_clue_01: Interactable = get_node_or_null(^"../Props/LanternClue01") as Interactable
@onready var _lantern_clue_02: Interactable = get_node_or_null(^"../Props/LanternClue02") as Interactable
@onready var _lantern_clue_03: Interactable = get_node_or_null(^"../Props/LanternClue03") as Interactable
@onready var _incense_memory_trigger: Interactable = get_node_or_null(^"../Props/IncenseMemoryTrigger") as Interactable
@onready var _lantern_one_art: Sprite2D = get_node_or_null(^"../Lanterns/LanternOne/Art") as Sprite2D
@onready var _lantern_two_art: Sprite2D = get_node_or_null(^"../Lanterns/LanternTwo/Art") as Sprite2D
@onready var _screen_fade: ScreenFade = get_node_or_null(screen_fade_path) as ScreenFade
@onready var _white_fade: ScreenFade = get_node_or_null(white_fade_path) as ScreenFade
@onready var _camera: FollowCamera2D = get_node_or_null(camera_path) as FollowCamera2D
@onready var _right_gate_wall: StaticBody2D = get_node_or_null(right_gate_wall_path) as StaticBody2D
@onready var _box_spot: Interactable = get_node_or_null(^"../Props/WestWall/BoxSpot") as Interactable
@onready var _box_body: StaticBody2D = get_node_or_null(^"../Props/WestWall/BoxBody") as StaticBody2D
@onready var _box_assembled_visual: Node2D = \
	get_node_or_null(^"../Props/WestWall/BoxAssembled") as Node2D
@onready var _box_collapsed_visual: CanvasItem = \
	get_node_or_null(^"../Props/WestWall/BoxCollapsed") as CanvasItem
@onready var _hide_spot: Area2D = get_node_or_null(^"../Props/WestWall/HideSpot") as Area2D
@onready var _watch_lantern: Node2D = get_node_or_null(^"../Props/WestWall/WatchLantern") as Node2D
@onready var _box_ui: Node = get_node_or_null(^"../BoxAssembly")
@onready var _wall_memory: Cutscene = get_node_or_null(^"../Cutscenes/WallMemory") as Cutscene
@onready var _caught_cutscene: Cutscene = get_node_or_null(^"../Cutscenes/GuardCaught") as Cutscene
@onready var _slow_tint: CanvasLayer = get_node_or_null(^"../SlowTint") as CanvasLayer
@onready var _spawn_point: Node2D = get_node_or_null(^"../SpawnPoint") as Node2D

var _lantern_one_original_texture: Texture2D = null
var _lantern_two_original_texture: Texture2D = null
## 回程墙下这一段正在演（闸门，防重复触发）。
var _wall_attempt_running: bool = false
## 神之力觉醒中：灯笼和箱子开裂按慢时间走。
var _crisis_active: bool = false
var _crack_progress: float = 0.0


func _connect_actors() -> void:
	if _lantern_one_art != null:
		_lantern_one_original_texture = _lantern_one_art.texture
	if _lantern_two_art != null:
		_lantern_two_original_texture = _lantern_two_art.texture
	if _investigation_01 != null:
		_investigation_01.interacted.connect(_on_investigation_01)
	if _investigation_02 != null:
		_investigation_02.interacted.connect(_on_investigation_02)
	if _investigation_03 != null:
		_investigation_03.interacted.connect(_on_investigation_03)
	if _lantern_change_trigger != null:
		_lantern_change_trigger.interacted.connect(_on_lantern_change_triggered)
	if _incense_memory_trigger != null:
		_incense_memory_trigger.interacted.connect(_on_incense_memory_triggered)
	if _box_spot != null:
		_box_spot.interacted.connect(_on_box_used)
	if _box_ui != null:
		_box_ui.connect(&"assembled", _on_box_assembled)


func _restore_story_state() -> void:
	_apply_lantern_change()
	_apply_incense_memory_availability()
	_apply_wall_box()
	_apply_right_gate()


func _on_story_ready() -> void:
	if StoryFlagManager.has_flag(FLAG_INCENSE_RETURN_PENDING):
		_finish_incense_memory_return()
	elif _courtyard != null:
		_courtyard.autosave()


func _on_investigation_01(_player: Node) -> void:
	_show_liniang_dialogue(INVESTIGATION_01_TEXT)


func _on_investigation_02(_player: Node) -> void:
	_show_liniang_dialogue(INVESTIGATION_02_TEXT)


func _on_investigation_03(_player: Node) -> void:
	_show_liniang_dialogue(INVESTIGATION_03_TEXT)


func _on_lantern_change_triggered(player: Node) -> void:
	if StoryFlagManager.has_flag(FLAG_LANTERNS_CHANGED):
		return
	_lock_player(player)
	if _screen_fade != null:
		await _screen_fade.fade_out()
	StoryFlagManager.set_flag(FLAG_LANTERNS_CHANGED)
	_apply_lantern_change()
	_apply_incense_memory_availability()
	if _screen_fade != null:
		await _screen_fade.fade_in()
	_unlock_player(player)
	if _courtyard != null:
		_courtyard.autosave()


func _on_incense_memory_triggered(player: Node) -> void:
	if not StoryFlagManager.has_flag(FLAG_LANTERNS_CHANGED) \
			or StoryFlagManager.has_flag(FLAG_INCENSE_MEMORY_FINISHED):
		return
	_lock_player_with_source(player, INCENSE_MEMORY_LOCK)
	if _white_fade != null:
		await _white_fade.fade_out()
	if _courtyard == null or not _courtyard.go_to_temporary_scene(INCENSE_MEMORY_SCENE):
		if _white_fade != null:
			await _white_fade.fade_in()
		_unlock_player_with_source(player, INCENSE_MEMORY_LOCK)


func _finish_incense_memory_return() -> void:
	# 趁白幕还全白先挪人：玩家看不到这一下瞬移，相机没开平滑也会跟着到位。
	_place_player_at_return_point()
	if _white_fade != null:
		_white_fade.set_opaque(true)
		await _white_fade.fade_in()
	StoryFlagManager.clear_flag(FLAG_INCENSE_RETURN_PENDING)
	_apply_right_gate()
	if _dialogue != null and _dialogue.has_method("show_text"):
		_dialogue.call("show_text", RETURN_DIALOGUE, null, SPEAKER_LINIANG)
		var closed_signal: Signal = Signal(_dialogue, &"closed")
		await closed_signal
	if _courtyard != null:
		_courtyard.autosave()


func _place_player_at_return_point() -> void:
	if _player == null:
		return
	# 只改横坐标：纵坐标沿用进入回忆时的地面高度，免得凭空猜一个 y。
	_player.global_position = Vector2(RETURN_POSITION_X, _player.global_position.y)
	if _player.has_method("set_spawn_point"):
		_player.call("set_spawn_point", _player.global_position)


## 幂等摆终态：现场演出和读档恢复共用；这里不播放黑屏。
##
## 灯笼区一共三态，全部由 Flag 决定，不留参数——省得调用方各自判断：
##   · 未调查        原版美术，只开「调查灯笼」；
##   · 已变          换版美术，开三个线索调查点；
##   · 香炉回忆结束  美术变回原版，灯笼区所有调查点一律关掉。
func _apply_lantern_change() -> void:
	var changed := StoryFlagManager.has_flag(FLAG_LANTERNS_CHANGED)
	# 回忆做完，灯笼区这条线就结束了：美术复原、调查点收摊。
	var settled := StoryFlagManager.has_flag(FLAG_INCENSE_MEMORY_FINISHED)
	var show_changed_art := changed and not settled
	if _lantern_one_art != null:
		_lantern_one_art.texture = lantern_one_changed_texture if show_changed_art else _lantern_one_original_texture
	if _lantern_two_art != null:
		_lantern_two_art.texture = lantern_two_changed_texture if show_changed_art else _lantern_two_original_texture
	var clues_active := changed and not settled
	_set_interactable_active(_lantern_change_trigger, not changed and not settled)
	_set_interactable_active(_lantern_clue_01, clues_active)
	_set_interactable_active(_lantern_clue_02, clues_active)
	_set_interactable_active(_lantern_clue_03, clues_active)


## 右侧闸门：香炉记忆做完、回程墙下那一段也过了之前，画面右缘停在
## RIGHT_GATE_X，同时用 Bounds 里的挡墙把人也拦住——相机只管画面，挡人是关卡
## 的事。幂等，读档恢复共用。
func _apply_right_gate() -> void:
	var gated := not (StoryFlagManager.has_flag(FLAG_INCENSE_MEMORY_FINISHED)
		and StoryFlagManager.has_flag(FLAG_WALL_ATTEMPT_FINISHED))
	if _camera != null:
		if gated:
			_camera.set_right_gate(RIGHT_GATE_X)
		else:
			_camera.release_right_gate()
	if _right_gate_wall != null:
		var collision := _right_gate_wall.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
		if collision != null:
			collision.set_deferred(&"disabled", not gated)


func _apply_incense_memory_availability() -> void:
	var available: bool = (
		StoryFlagManager.has_flag(FLAG_LANTERNS_CHANGED)
		and not StoryFlagManager.has_flag(FLAG_INCENSE_MEMORY_FINISHED))
	_set_interactable_active(_incense_memory_trigger, available)


func _set_interactable_active(interactable: Interactable, active: bool) -> void:
	if interactable == null:
		return
	interactable.visible = active
	interactable.monitoring = active
	interactable.monitorable = active
	var collision := interactable.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if collision != null:
		collision.set_deferred(&"disabled", not active)


func _lock_player(player: Node) -> void:
	_lock_player_with_source(player, LANTERN_CHANGE_LOCK)


func _unlock_player(player: Node) -> void:
	_unlock_player_with_source(player, LANTERN_CHANGE_LOCK)


func _lock_player_with_source(player: Node, source: StringName) -> void:
	if player != null and player.has_method("begin_interaction"):
		player.call("begin_interaction", source)


func _unlock_player_with_source(player: Node, source: StringName) -> void:
	if player != null and player.has_method("end_interaction"):
		player.call("end_interaction", source)


func _show_liniang_dialogue(text: String) -> void:
	if _dialogue != null and _dialogue.has_method("show_text"):
		_dialogue.call("show_text", text, null, SPEAKER_LINIANG)


# --- 回程墙下：拼箱 → 记忆 → 神之力躲灯 ------------------------------------------

func _process(delta: float) -> void:
	if not _crisis_active:
		return
	# 神之力只拖慢世界：灯笼和开裂按 get_scaled_delta 走，玩家照常跑。
	var world_delta := WorldTimeManager.get_scaled_delta(delta)
	if _watch_lantern != null and _box_body != null:
		var target_x := _box_body.position.x
		_watch_lantern.position.x = maxf(target_x, _watch_lantern.position.x - LANTERN_SPEED * world_delta)
	_crack_progress = minf(1.0, _crack_progress + world_delta)
	if _box_assembled_visual != null:
		_box_assembled_visual.rotation = -BOX_CRACK_TILT * _crack_progress


## 墙下那只箱子：没拼 → 一句念头 + 拼箱界面；拼好了 → 站上去。
func _on_box_used(_player: Node) -> void:
	if StoryFlagManager.has_flag(FLAG_WALL_ATTEMPT_FINISHED) or _wall_attempt_running:
		return
	if not StoryFlagManager.has_flag(FLAG_BOX_ASSEMBLED):
		if _box_ui == null or bool(_box_ui.call("is_open")):
			return
		await _say_and_wait(BOX_FIRST_THOUGHT, SPEAKER_LINIANG)
		_box_ui.call("open")
		return
	_run_wall_attempt()


func _on_box_assembled() -> void:
	if StoryFlagManager.has_flag(FLAG_BOX_ASSEMBLED):
		return
	StoryFlagManager.set_flag(FLAG_BOX_ASSEMBLED)
	_apply_wall_box()
	if _courtyard != null:
		_courtyard.autosave()


func _run_wall_attempt() -> void:
	_wall_attempt_running = true
	_lock_player_with_source(_player, WALL_LOCK)
	_stand_on_box()
	if not StoryFlagManager.has_flag(FLAG_WALL_MEMORY_SEEN):
		StoryFlagManager.set_flag(FLAG_WALL_MEMORY_SEEN, true, false)
		if _wall_memory != null:
			_wall_memory.play()
			await _wall_memory.finished
		await _say_and_wait(MEMORY_AFTER_THOUGHT, SPEAKER_LINIANG)
	await _say_and_wait(COUGH_TEXT, "")
	await _run_slow_time_escape()
	_collapse_box()
	var hidden := await _lantern_searches()
	if not hidden:
		await _say_and_wait(CAUGHT_LINE, SPEAKER_GUARD)
		await _caught_and_sent_back()
		return
	await _lantern_leaves()
	StoryFlagManager.set_flag(FLAG_WALL_ATTEMPT_FINISHED)
	_apply_wall_box()
	_apply_right_gate()
	if _courtyard != null:
		_courtyard.autosave()
	_show_liniang_dialogue(ESCAPED_THOUGHT)
	_unlock_player_with_source(_player, WALL_LOCK)
	_wall_attempt_running = false
	wall_attempt_completed.emit()


## 箱子开裂、灯笼亮起 → 神之力自动觉醒（世界变慢）→ 玩家趁慢时间自己跑 →
## 慢时间耗尽（约 3 秒）后收回操作。全程不弹对话框（对话框会锁人）。
func _run_slow_time_escape() -> void:
	_crack_progress = 0.0
	if _watch_lantern != null and _box_body != null:
		_watch_lantern.position.x = _box_body.position.x + LANTERN_START_OFFSET
		_watch_lantern.visible = true
	WorldTimeManager.reset_state()
	WorldTimeManager.request_slow_time()
	_crisis_active = true
	if _slow_tint != null:
		_slow_tint.visible = true
	_unlock_player_with_source(_player, WALL_LOCK)
	crisis_started.emit()
	if WorldTimeManager.is_slow_time_active():
		await WorldTimeManager.slow_time_ended
	_crisis_active = false
	if _slow_tint != null:
		_slow_tint.visible = false
	_lock_player_with_source(_player, WALL_LOCK)


## 灯笼飘到箱子上方往下照一会儿。返回玩家是不是躲在暗处。
func _lantern_searches() -> bool:
	if _watch_lantern != null and _box_body != null:
		var tween := create_tween()
		tween.tween_property(_watch_lantern, "position:x", _box_body.position.x, LANTERN_ARRIVE_SECONDS)
		await tween.finished
	await get_tree().create_timer(LANTERN_SEARCH_SECONDS).timeout
	return _hide_spot != null and _player != null and _hide_spot.overlaps_body(_player)


func _lantern_leaves() -> void:
	if _watch_lantern == null:
		return
	var tween := create_tween()
	tween.tween_property(_watch_lantern, "position:x", _watch_lantern.position.x - 700.0, 1.2)
	tween.parallel().tween_property(_watch_lantern, "modulate:a", 0.0, 1.2)
	await tween.finished
	_watch_lantern.visible = false
	_watch_lantern.modulate.a = 1.0


## c03 不能跳：箱子临时变成实体，把人直接摆到箱顶。
func _stand_on_box() -> void:
	if _box_body != null:
		_box_body.collision_layer = 1
	if _player != null and _box_body != null:
		if _player is CharacterBody2D:
			(_player as CharacterBody2D).velocity = Vector2.ZERO
		_player.global_position = Vector2(_box_body.global_position.x, BOX_TOP_Y)


func _collapse_box() -> void:
	if _box_body != null:
		_box_body.collision_layer = 0
	if _box_assembled_visual != null:
		_box_assembled_visual.visible = false
		_box_assembled_visual.rotation = 0.0
	if _box_collapsed_visual != null:
		_box_collapsed_visual.visible = true


## 没躲好：家丁冲过来把人抓走（演出停在全黑）→ 趁黑送回关卡开头、箱子摆回
## 拼好的样子 → 亮起、还输入。走回墙下再站上去就能重来（记忆不重放）。
func _caught_and_sent_back() -> void:
	if _caught_cutscene != null:
		_caught_cutscene.play()
		await _caught_cutscene.finished
	elif _screen_fade != null:
		await _screen_fade.fade_out(0.6)
	if _player != null:
		if _player is CharacterBody2D:
			(_player as CharacterBody2D).velocity = Vector2.ZERO
		if _spawn_point != null:
			_player.global_position = _spawn_point.global_position
	_wall_attempt_running = false
	_apply_wall_box()
	await get_tree().create_timer(SENT_BACK_BLACK_SECONDS).timeout
	if _screen_fade != null:
		await _screen_fade.fade_in(0.8)
	_unlock_player_with_source(_player, WALL_LOCK)
	sent_back.emit()


## 墙下箱子的终态：能不能交互、拼好 / 塌了、灯笼收起。幂等，读档恢复共用。
func _apply_wall_box() -> void:
	var memory_done := StoryFlagManager.has_flag(FLAG_INCENSE_MEMORY_FINISHED)
	var assembled := StoryFlagManager.has_flag(FLAG_BOX_ASSEMBLED)
	var finished := StoryFlagManager.has_flag(FLAG_WALL_ATTEMPT_FINISHED)
	_set_interactable_active(_box_spot, memory_done and not finished)
	if _wall_attempt_running:
		return
	if _box_body != null:
		_box_body.collision_layer = 0
	if _box_assembled_visual != null:
		_box_assembled_visual.visible = assembled and not finished
		_box_assembled_visual.rotation = 0.0
	if _box_collapsed_visual != null:
		_box_collapsed_visual.visible = finished
	if _watch_lantern != null:
		_watch_lantern.visible = false


func _say_and_wait(text: String, speaker: String) -> void:
	if _dialogue == null or not _dialogue.has_method("show_text"):
		return
	_dialogue.call("show_text", text, null, speaker)
	await Signal(_dialogue, &"closed")
