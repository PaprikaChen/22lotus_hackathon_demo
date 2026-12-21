extends StoryDirector
## courtyard_03 的剧情编排骨架。
##
## 负责三个调查点触发的丽娘对白，并在关卡状态恢复完成后自动存档。
##
## 回程墙下（香炉回忆之后，再次经过灯谜那段墙，x≈6950；和 c01 西墙是同一面墙）：
##   1. 墙下固定着箱子的底座 + 后板（`BoxSkeleton`，从进关起就看得见）；三块箱子碎片
##      （c01 西墙、c02 路上、香炉回忆）补上左右侧板和盖子，拼成一只箱子，拼好即存档
##   2. 站上去 → 前半段记忆（母亲坐在墙头的背影）→「她……翻出去了？」
##   3. 扒住墙沿想撑上去，撑不上去（她没练过武功），滑回箱子上；**箱子完好**
##   4. 蹬墙的声响惊动墙外家丁：家丁的脸从墙头上方浮上来，「■■，找到你了。」
##   5. 丽娘昏倒 → 黑屏 → 写 FLAG_WALL_ATTEMPT_FINISHED → 直接切到 hallway_chase
## 没有失败状态（2026-12-15 定）。神之力的第一次出现在游廊教学，这里不再自动觉醒。
## 家丁的脸是代码现画的占位多边形；“小姐”二字的马赛克先用「■■」顶着。
## 所有台词都是占位，终稿归用户。

const SPEAKER_LINIANG := "丽娘"
const FLAG_LANTERNS_CHANGED := &"courtyard_03.lanterns_changed"
const FLAG_INCENSE_MEMORY_FINISHED := &"courtyard_03.incense_memory_finished"
const FLAG_INCENSE_RETURN_PENDING := &"courtyard_03.incense_memory_return_pending"
const LANTERN_CHANGE_LOCK := &"lantern_change"
const INCENSE_MEMORY_LOCK := &"incense_memory"
const INCENSE_MEMORY_SCENE := "res://scenes/levels/courtyard_03_incense_memory_v2.tscn"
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
## 香炉回忆结束后，整排灯笼（两张灯笼长图）往右挪开多少，给墙下的箱子、站上去、
## 扒墙和家丁的脸腾出空间。解灯谜时灯笼还在原位。
const LANTERN_SETTLED_SHIFT_X := 450.0

# --- 回程墙下：拼箱 → 记忆 → 撑不上去 → 家丁的脸 → 昏倒进游廊 ---
## 箱子已在墙下拼好。存档点：之后被抓或退出重进，都从「站上箱子」开始。
const FLAG_BOX_ASSEMBLED := &"courtyard_03.box_assembled"
## 回程墙下这一段演完（昏倒、去游廊）。右闸门等它。
const FLAG_WALL_ATTEMPT_FINISHED := &"courtyard_03.wall_attempt_finished"
## 会话级（不存档）：前半段记忆演过了，同一次运行里再站上去不重放。
const FLAG_WALL_MEMORY_SEEN := &"courtyard_03.wall_memory_seen"
const WALL_LOCK := &"courtyard_03_wall_attempt"
const SPEAKER_GUARD := "家丁"
const BOX_FIRST_THOUGHT := "又是这面墙……\n三块木板，够拼回一只箱子了。"
const MEMORY_AFTER_THOUGHT := "她……翻出去了？"
## 撑不上去之后的心声（占位，台词归用户）。
const CLIMB_FAIL_THOUGHT := "撑不上去……\n胳膊一点力气都没有。"
## 家丁的脸浮上来时的台词。「■■」是“小姐”二字的马赛克占位。
const GUARD_FACE_LINE := "■■，找到你了。"
## 昏倒后去的噩梦关。
const NIGHTMARE_SCENE := "res://scenes/levels/hallway_chase.tscn"
## 站上箱子时脚底的高度（地面 y=560，箱子高 100）。
const BOX_TOP_Y := 459.0
## 扒墙：往上够多高、够上去用多久、发抖几下、滑回来用多久。
const CLIMB_REACH := 46.0
const CLIMB_UP_SECONDS := 0.45
const CLIMB_SHAKES := 6
const CLIMB_SLIDE_SECONDS := 0.25
## 家丁的脸：相对 WestWall 的位置（墙头上方、箱子正上方偏右），浮上来的距离和时长。
const GUARD_FACE_POS := Vector2(36.0, -262.0)
const GUARD_FACE_RISE := 60.0
const GUARD_FACE_SECONDS := 0.9
## 台词之后、昏倒之前的停顿；昏倒黑屏用时。
const FAINT_PAUSE := 0.4
const FAINT_FADE_SECONDS := 1.4

signal guard_face_shown ## 家丁的脸浮上来了（测试钩子）
signal wall_attempt_completed ## 回程墙下演完、即将切到游廊（测试钩子）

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
## 底座 + 后板：固定在墙下，拼好之前一直看得见，提示“在这里拼箱子”。
## 拼箱界面里桌上那副底座 + 后板就是它；三块碎片补上左右侧板和盖子。
@onready var _box_skeleton_visual: CanvasItem = \
	get_node_or_null(^"../Props/WestWall/BoxSkeleton") as CanvasItem
@onready var _box_assembled_visual: Node2D = \
	get_node_or_null(^"../Props/WestWall/BoxAssembled") as Node2D
@onready var _box_collapsed_visual: CanvasItem = \
	get_node_or_null(^"../Props/WestWall/BoxCollapsed") as CanvasItem
@onready var _hide_spot: Area2D = get_node_or_null(^"../Props/WestWall/HideSpot") as Area2D
@onready var _watch_lantern: Node2D = get_node_or_null(^"../Props/WestWall/WatchLantern") as Node2D
@onready var _box_ui: Node = get_node_or_null(^"../BoxAssembly")
@onready var _wall_memory: Cutscene = get_node_or_null(^"../Cutscenes/WallMemory") as Cutscene

var _lantern_one_original_texture: Texture2D = null
var _lantern_two_original_texture: Texture2D = null
## 回程墙下这一段正在演（闸门，防重复触发）。
var _wall_attempt_running: bool = false
var _guard_face: Node2D = null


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
	var shift := LANTERN_SETTLED_SHIFT_X if settled else 0.0
	for art: Sprite2D in [_lantern_one_art, _lantern_two_art]:
		if art != null:
			art.position.x = shift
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


# --- 回程墙下：拼箱 → 记忆 → 撑不上去 → 家丁的脸 → 昏倒进游廊 ----------------------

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
	await _try_climb()
	await _say_and_wait(CLIMB_FAIL_THOUGHT, SPEAKER_LINIANG)
	await _show_guard_face()
	await _say_and_wait(GUARD_FACE_LINE, SPEAKER_GUARD)
	await get_tree().create_timer(FAINT_PAUSE).timeout
	await _faint_into_nightmare()


## 扒住墙沿往上够：人往上挪一点、胳膊发抖、脚尖蹬空，滑回箱顶。箱子不动。
## 占位：只用位移表达，没有专门的攀爬动作。
func _try_climb() -> void:
	if _player == null:
		return
	var top := Vector2(_player.global_position.x, BOX_TOP_Y)
	var tween := create_tween()
	tween.tween_property(_player, "global_position:y", BOX_TOP_Y - CLIMB_REACH, CLIMB_UP_SECONDS) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for i in CLIMB_SHAKES:
		var dy := 3.0 if i % 2 == 0 else -2.0
		tween.tween_property(_player, "global_position:y", BOX_TOP_Y - CLIMB_REACH + dy, 0.07)
	tween.tween_property(_player, "global_position", top, CLIMB_SLIDE_SECONDS) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished


## 家丁的脸从墙头上方浮上来（占位：灰白的脸 + 两个黑眼窝 + 一道嘴）。
func _show_guard_face() -> void:
	var wall := get_node_or_null(^"../Props/WestWall") as Node2D
	if wall == null:
		guard_face_shown.emit()
		return
	if _guard_face == null:
		_guard_face = _build_guard_face()
		wall.add_child(_guard_face)
	_guard_face.position = GUARD_FACE_POS + Vector2(0.0, GUARD_FACE_RISE)
	_guard_face.modulate.a = 0.0
	_guard_face.visible = true
	var tween := create_tween()
	tween.tween_property(_guard_face, "position", GUARD_FACE_POS, GUARD_FACE_SECONDS) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(_guard_face, "modulate:a", 1.0, GUARD_FACE_SECONDS * 0.7)
	await tween.finished
	guard_face_shown.emit()


func _build_guard_face() -> Node2D:
	var face := Node2D.new()
	face.name = "GuardFace"
	face.z_index = 3
	var head := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * float(i) / 24.0
		pts.append(Vector2(cos(a) * 30.0, sin(a) * 38.0))
	head.polygon = pts
	head.color = Color(0.74, 0.74, 0.70)
	face.add_child(head)
	for x: float in [-11.0, 11.0]:
		var eye := Polygon2D.new()
		eye.polygon = PackedVector2Array([Vector2(-6, -4), Vector2(6, -4), Vector2(5, 5), Vector2(-5, 5)])
		eye.position = Vector2(x, -6.0)
		eye.color = Color(0.03, 0.03, 0.05)
		face.add_child(eye)
	var mouth := Polygon2D.new()
	mouth.polygon = PackedVector2Array([Vector2(-9, 0), Vector2(9, 0), Vector2(7, 3), Vector2(-7, 3)])
	mouth.position = Vector2(0.0, 18.0)
	mouth.color = Color(0.1, 0.06, 0.06)
	face.add_child(mouth)
	return face


## 丽娘昏倒：慢慢黑屏 → 写完成 Flag → 切到游廊（母亲的噩梦）。没有失败分支。
func _faint_into_nightmare() -> void:
	if _screen_fade != null:
		await _screen_fade.fade_out(FAINT_FADE_SECONDS)
	StoryFlagManager.set_flag(FLAG_WALL_ATTEMPT_FINISHED)
	_wall_attempt_running = false
	wall_attempt_completed.emit()
	if _courtyard != null:
		_courtyard.go_to_next_level(NIGHTMARE_SCENE)


## c03 不能跳：箱子临时变成实体，把人直接摆到箱顶。
func _stand_on_box() -> void:
	if _box_body != null:
		_box_body.collision_layer = 1
	if _player != null and _box_body != null:
		if _player is CharacterBody2D:
			(_player as CharacterBody2D).velocity = Vector2.ZERO
		_player.global_position = Vector2(_box_body.global_position.x, BOX_TOP_Y)


## 墙下箱子的终态：能不能交互、拼好没有。箱子拼好后一直完好。幂等，读档恢复共用。
## 旧版（躲灯）留在场景里的 BoxCollapsed / HideSpot / WatchLantern 一律收起不用。
func _apply_wall_box() -> void:
	var memory_done := StoryFlagManager.has_flag(FLAG_INCENSE_MEMORY_FINISHED)
	var assembled := StoryFlagManager.has_flag(FLAG_BOX_ASSEMBLED)
	var finished := StoryFlagManager.has_flag(FLAG_WALL_ATTEMPT_FINISHED)
	_set_interactable_active(_box_spot, memory_done and not finished)
	if _wall_attempt_running:
		return
	if _box_body != null:
		_box_body.collision_layer = 0
	if _box_skeleton_visual != null:
		_box_skeleton_visual.visible = not assembled
	if _box_assembled_visual != null:
		_box_assembled_visual.visible = assembled
		_box_assembled_visual.rotation = 0.0
	if _box_collapsed_visual != null:
		_box_collapsed_visual.visible = false
	if _watch_lantern != null:
		_watch_lantern.visible = false
	if _hide_spot != null:
		_hide_spot.visible = false
		_hide_spot.set_deferred(&"monitoring", false)
	if _guard_face != null:
		_guard_face.visible = false


func _say_and_wait(text: String, speaker: String) -> void:
	if _dialogue == null or not _dialogue.has_method("show_text"):
		return
	_dialogue.call("show_text", text, null, speaker)
	await Signal(_dialogue, &"closed")
