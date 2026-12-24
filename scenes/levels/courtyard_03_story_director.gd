extends StoryDirector
## courtyard_03 的剧情编排骨架。
##
## 负责三个调查点触发的丽娘对白，并在关卡状态恢复完成后自动存档。
##
## 灯谜与借火（2026-12-23 用户改版）：三则灯谜各自独立，答对一则得一块照片碎片，三块拼成香炉；
## 火在墓碑前的蜡烛上借，借到就换持烛造型。两件事先后不限，都齐了才能点香炉进回忆。
##
## 回程墙下（香炉回忆之后，再次经过灯谜那段墙，x≈6950；和 c01 西墙是同一面墙）：
##   1. 墙下固定着箱子的底座 + 后板（`BoxSkeleton`，从进关起就看得见）；三块箱子碎片
##      （c01 西墙、c02 路上、香炉回忆）补上左右侧板和盖子，拼成一只箱子，拼好即存档
##   2. 站上去 → 前半段记忆（母亲坐在墙头的背影）→「她……翻出去了？」
##      从站上箱子起丽娘换成背影（`back_pose_texture`），扒墙、被发现、摔下去都是背影，黑下来才换回
##   3. 扒住墙沿想撑上去，撑不上去（她没练过武功），滑回箱子上；**箱子完好**
##   4. 蹬墙的声响惊动家丁：`Cutscenes/ServantCrowd`（`scripts/narrative/servant_crowd_cutscene.gd`）
##      闪一下就多一批家丁脑袋挤在花窗后面、越来越多 → 挤满后诡异版对话框「小姐，找到您了……」
##      （Boss 样式：黑团涌出、跟着心跳起伏、字一个个打颤，照搬游廊花窗家丁；同时放桀桀冷笑）
##      → 丽娘从箱子上摔下来 → 黑幕（演出停在全黑）
##   5. 黑着写 FLAG_WALL_ATTEMPT_FINISHED 和交接 Flag → 直接切到 hallway_chase（那边接着黑、再慢慢亮起）
## 没有失败状态（2026-12-15 定）。神之力的第一次出现在游廊教学，这里不再自动觉醒。
## 过场是可调参数的草稿（脑袋数量、顺序、闪烁频率、摔落归用户定）；“小姐”二字的马赛克先用「■■」顶着。
## 所有台词都是占位，终稿归用户。

const RiddleView := preload("res://scripts/ui/lantern_riddle.gd")
const PuzzleView := preload("res://scripts/ui/lantern_puzzle.gd")
const Candle := preload("res://scripts/components/lantern_candle.gd")
const Dialogue := preload("res://scenes/ui/dialogue_box.gd")
const SPEAKER_LINIANG := "丽娘"
## 三则灯谜都解开、照片拼齐（沿用旧名；改版前它还兼表示「已持烛」）。
const FLAG_LANTERNS_CHANGED := &"courtyard_03.lanterns_changed"
## 每则灯谜各自的进度，顺序同 lantern_riddle_config.gd。
const RIDDLE_FLAGS: Array[StringName] = [
	&"courtyard_03.riddle_1_solved",
	&"courtyard_03.riddle_2_solved",
	&"courtyard_03.riddle_3_solved",
]
## 从墓前借到了火：回忆结束前一直持烛。
const FLAG_FIRE_BORROWED := &"courtyard_03.fire_borrowed"
const FLAG_INCENSE_MEMORY_FINISHED := &"courtyard_03.incense_memory_finished"
const FLAG_INCENSE_RETURN_PENDING := &"courtyard_03.incense_memory_return_pending"
const LANTERN_CHANGE_LOCK := &"lantern_change"
const BORROW_FIRE_LOCK := &"borrow_fire"
const INCENSE_MEMORY_LOCK := &"incense_memory"
const INCENSE_MEMORY_SCENE := "res://scenes/levels/courtyard_03_incense_memory_v2.tscn"
const RETURN_DIALOGUE := "原来……\n竟也有人这般，盼我平安…"
const INVESTIGATION_01_TEXT := "我方才是不是……已经来过这里了？"
## 第二次循环走过主门（画面里 x≈924–1176），看见门右边的草丛：下黑边字幕，不停住玩家（用户 2026-12-23 给定）。
const GATE_GRASS_TEXT := "这里的草好像更茂盛了。\n是我的错觉吗……"
## 从哪走到哪算“路过主门”：起点刚出主门调查点的交互范围（免得按 E 把字幕顶掉），终点在草丛尽头（读档落在更右边时不会补放）。
const GATE_GRASS_FROM_X := 1160.0
const GATE_GRASS_TO_X := 1700.0
## 停留时长：按走路速度，在 x1900 花窗家丁突脸之前收掉。
const GATE_GRASS_SECONDS := 2.4
const INVESTIGATION_02_TEXT := "这个佛像是在盯着我看吗……"
## 花窗后一排家丁突脸之后（只跟着突脸演一次）。
const SERVANT_WINDOWS_THOUGHT := "……\n还是小心点吧，别被发现了。"
## 人已经在花窗右边很远（旧存档从后面读进来，突脸补播时看不见）就不说。
const SERVANT_WINDOWS_THOUGHT_MAX_X := 2700.0
## 墓碑（用户 2026-12-22 定稿）：丽娘的对话框 → 碑文（下黑边字幕）→ 丽娘的对话框。
const INVESTIGATION_03_THOUGHTS := "刚刚这里好像没有墓碑，什么时候出现的？\n蜡烛也都自己点燃了……"
const INVESTIGATION_03_INSCRIPTION := "墓碑上的字不知为何已经看不清了，只能模糊辨认出“云游”二字。"
const INVESTIGATION_03_AFTER_THOUGHT := "云游，竟然已经死了吗……"
## 借火与香炉的台词（占位，终稿归用户）。
const BORROW_QUESTION := "墓前的蜡烛静静燃着。前方昏暗，要借一点火吗？"
const BORROW_OPTIONS: PackedStringArray = ["借火", "不借"]
const TOMB_CARRYING_TEXT := "火已经借到了。"
const BURNER_NO_FIRE_TEXT := "香炉是冷的……\n说不定点燃它便可看到字条上所说的“引魂入梦”\n但是该如何点燃它呢……？"
## c01 香炉灰里的字条可以不看；没看过就不提它。
const BURNER_NO_FIRE_NO_NOTE_TEXT := "香炉是冷的……\n但是该如何点燃它呢……？"
const FLAG_C01_INCENSE_NOTE_READ := &"courtyard_01.incense_note_read"
const BURNER_NO_PHOTO_TEXT := "火是有了……\n可这里摆着好几盏香炉，该点哪一盏呢？"
## 从回忆出来时落在帘边的香炉旁，继续往右走向灯谜墙。
const RETURN_POSITION_X := 4500.0
## 香炉记忆做完之前，画面右缘和玩家都停在这里：右边的院子先不给看。
## 回忆结束后闸门和挡墙一起撤掉。
const RIGHT_GATE_X := 7900
## 香炉回忆结束后，整排灯笼（两张灯笼长图）往右挪开多少，给墙下的箱子、站上去、
## 扒墙和被家丁发现的过场腾出空间。解灯谜时灯笼还在原位。
const LANTERN_SETTLED_SHIFT_X := 450.0

# --- 回程墙下：拼箱 → 记忆 → 撑不上去 → 被家丁发现（花窗挤满家丁、摔下箱子）→ 黑幕进游廊 ---
## 箱子已在墙下拼好。存档点：之后被抓或退出重进，都从「站上箱子」开始。
const FLAG_BOX_ASSEMBLED := &"courtyard_03.box_assembled"
## 解灯谜、从香炉回忆出来之前，墙下的底座 + 后板还用不上：乘这个颜色压暗，别抢眼
## （用户 2026-12-21 要求；原图比周围墙面亮一倍，0.5 大致和墙齐平）。
const BOX_DORMANT_TINT := Color(0.5, 0.5, 0.5, 1.0)
## 回程墙下这一段演完（昏倒、去游廊）。右闸门等它。
const FLAG_WALL_ATTEMPT_FINISHED := &"courtyard_03.wall_attempt_finished"
## 会话级（不存档）：前半段记忆演过了，同一次运行里再站上去不重放。
const FLAG_WALL_MEMORY_SEEN := &"courtyard_03.wall_memory_seen"
const WALL_LOCK := &"courtyard_03_wall_attempt"
const SPEAKER_GUARD := "家丁"
const BOX_FIRST_THOUGHT := "又是这面墙……\n外面暂时没有人守着。\n已经找到三块木板了，应该够拼成一只箱子了。"
## 箱子拼好、第一次站上去之前。
const BOX_READY_THOUGHT := "终于拼好了，站上去试试能不能从这里翻出去。"
const MEMORY_AFTER_THOUGHT := "刚刚的画面…是这里的记忆吗\n她……翻出去了？"
## 看完记忆、伸手去扒墙沿之前。
const CLIMB_TRY_THOUGHT := "我也试试看罢……"
## 撑不上去之后的心声（占位，台词归用户）。
const CLIMB_FAIL_THOUGHT := "撑不上去……\n胳膊一点力气都没有。"
## 花窗挤满家丁之后的台词（之后丽娘摔下箱子）。2026-12-22 用户给定原文（原先“小姐”二字打马赛克「■■」）。
## 置空就不说，脑袋挤满直接摔。说话人“家丁”在 c03 场景的 DialogueBox.boss_speakers 里 → Boss 样式对话框。
const GUARD_FACE_LINE := "小姐，找到您了……"
## 那句话每个字打颤的幅度（像素）和快慢（同游廊花窗家丁第三句的默认值）。
const GUARD_LINE_TREMBLE := 2.4
const GUARD_LINE_TREMBLE_RATE := 14.0
## 昏倒后去的噩梦关。
const NIGHTMARE_SCENE := "res://scenes/levels/hallway_chase.tscn"
## 那一关的 Director：交接 Flag 和“从什么时候开始黑”都交给它，进关接着黑满 2 秒再慢慢亮起。
const NightmareDirector := preload("res://scenes/levels/hallway_chase_story_director.gd")
## 站上箱子时脚底的高度（地面 y=560；对着 `BoxAssembled` 那张图的箱面，和 BoxBody 碰撞顶 y=425 对齐）。
## 改这里要一起改 BoxBodyShape 和 ServantCrowd 的 `fall_offset.y`（摔到地上的距离）。
const BOX_TOP_Y := 424.0
## 扒墙：往上够多高、够上去用多久、发抖几下、滑回来用多久。
const CLIMB_REACH := 46.0
const CLIMB_UP_SECONDS := 0.45
const CLIMB_SHAKES := 6
const CLIMB_SLIDE_SECONDS := 0.25
## 过场节点缺失时的兜底：慢慢黑屏用时（过场本身停在全黑，就不再淡）。
const FAINT_FADE_SECONDS := 1.4

signal servant_crowd_filled ## 花窗里的家丁脑袋挤满了（测试钩子）
signal wall_attempt_completed ## 回程墙下演完、即将切到游廊（测试钩子）

@export var dialogue_box_path: NodePath
@export var screen_fade_path: NodePath
@export var white_fade_path: NodePath
@export var player_path: NodePath
@export var camera_path: NodePath = ^"../FollowCamera2D"
@export var right_gate_wall_path: NodePath = ^"../Bounds/GateWallRight"
@export var lantern_one_changed_texture: Texture2D
@export var lantern_two_changed_texture: Texture2D
## 回程墙下从站上箱子到摔下去，丽娘一直用这张背影（用户 2026-12-22）。按玩家帧规格画：
## 512×512 单格、脚底同 idle；照抄玩家 Sprite 的缩放偏移挂在 PlayerVisual 下面，摔落时跟着一起转。
## 留空 = 不换造型。注意：背影期间玩家 Sprite 是藏着的，过场里换的摔落帧（`fall_animation`）看不见。
@export var back_pose_texture: Texture2D
## 家丁说「小姐，找到您了……」时一起放的冷笑（CC0 录音，来源见 assets/audio/sfx/laugh/SOURCES.md）。留空不放。
@export var guard_laugh_sound: AudioStream
@export_range(-40.0, 12.0, 0.5, "suffix:dB") var guard_laugh_volume_db: float = 0.0

@onready var _courtyard: CourtyardLevel = get_node(level_path) as CourtyardLevel
@onready var _dialogue: Dialogue = get_node(dialogue_box_path) as Dialogue
@onready var _player: Node2D = get_node_or_null(player_path) as Node2D
@onready var _investigation_01: Interactable = get_node_or_null(^"../Props/InvestigationPoint01") as Interactable
@onready var _investigation_02: Interactable = get_node_or_null(^"../Props/InvestigationPoint02") as Interactable
@onready var _investigation_03: Interactable = get_node_or_null(^"../Props/InvestigationPoint03") as Interactable
@onready var _lantern_change_trigger: Interactable = get_node_or_null(^"../Props/LanternChangeTrigger") as Interactable
@onready var _riddle: RiddleView = $"../LanternRiddle/View"
@onready var _puzzle: PuzzleView = $"../LanternRiddle/Puzzle"
@onready var _candle: Candle = $"../LanternCandle"
@onready var _prompt: Control = $"../UI/InteractionPrompt"
@onready var _incense_memory_trigger: Interactable = get_node_or_null(^"../Props/IncenseMemoryTrigger") as Interactable
@onready var _lantern_one_art: Sprite2D = get_node_or_null(^"../Lanterns/LanternOne/Art") as Sprite2D
@onready var _lantern_two_art: Sprite2D = get_node_or_null(^"../Lanterns/LanternTwo/Art") as Sprite2D
## 第二次循环的红色人头灯笼 + 红光（PSD「灯笼」「灯笼光（移动」）：挂在灯笼长图下面，
## 跟着灯笼漂、跟着右挪。解灯谜前后都收着，香炉回忆结束（settled）才换上。
@onready var _settled_lantern_parts: Array[CanvasItem] = [
	get_node_or_null(^"../Lanterns/LanternOne/Art/HeadLanterns") as CanvasItem,
	get_node_or_null(^"../Lanterns/LanternOne/Art/RedGlows") as CanvasItem,
	get_node_or_null(^"../Lanterns/LanternTwo/Art/HeadLanterns") as CanvasItem,
	get_node_or_null(^"../Lanterns/LanternTwo/Art/RedGlows") as CanvasItem,
]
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
@onready var _servant_windows: Node = \
	get_node_or_null(^"../Background/Loop2Middle/WindowOpening/ServantPeekWindows")
@onready var _box_ui: Node = get_node_or_null(^"../BoxAssembly")
@onready var _wall_memory: Cutscene = get_node_or_null(^"../Cutscenes/WallMemory") as Cutscene
## 被家丁发现：闪烁 → 花窗挤满家丁 → 摔下箱子 → 黑幕。
@onready var _servant_crowd: Cutscene = get_node_or_null(^"../Cutscenes/ServantCrowd") as Cutscene

var _lantern_one_original_texture: Texture2D = null
## 背影（站上箱子时现建在 PlayerVisual 下，黑下来后删掉）。
var _back_pose: Sprite2D = null
var _back_pose_hid_sprite: bool = false
var _guard_laugh: AudioStreamPlayer = null
var _lantern_two_original_texture: Texture2D = null
## 回程墙下这一段正在演（闸门，防重复触发）。
var _wall_attempt_running: bool = false
var _riddle_busy := false
## 手里有火（借到了、回忆还没做完）。
var _carrying := false
## 照片拼齐了。
var _photo_done := false
## 字条已经从灯笼里垂下来（本次进关内，或读档时已解开过）。
var _slips_out := false
var _settled := false
var _saw_gate_grass := false
var _saw_ember := false
var _missed_lamps := false
var _wrong_way := false
var _search_time := 0.0
var _hint_step := 0


func _connect_actors() -> void:
	_riddle.setup($"../Background/Back".texture, $"../Background/Middle".texture)
	_puzzle.riddle_solved.connect(_on_riddle_solved)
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
	if _servant_windows != null:
		_servant_windows.connect(&"scare_finished", _on_servant_windows_finished)


func _restore_story_state() -> void:
	_apply_lantern_change()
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


## 突脸完丽娘定一定神。正在看别的就等那段说完。
func _on_servant_windows_finished() -> void:
	if _player.global_position.x > SERVANT_WINDOWS_THOUGHT_MAX_X:
		return
	while _dialogue.is_showing() and not _dialogue.is_subtitle_active():
		await _dialogue.closed
	_show_liniang_dialogue(SERVANT_WINDOWS_THOUGHT)


func _on_investigation_03(_actor: Node) -> void:
	if _riddle_busy:
		return
	if _carrying:
		_show_liniang_dialogue(TOMB_CARRYING_TEXT)
		return
	_riddle_busy = true
	if not _investigation_03.is_revisit() or _settled:
		await _say_and_wait(INVESTIGATION_03_THOUGHTS, SPEAKER_LINIANG)
		await _say_and_wait(INVESTIGATION_03_INSCRIPTION, "")
		await _say_and_wait(INVESTIGATION_03_AFTER_THOUGHT, SPEAKER_LINIANG)
	if not _settled and await _dialogue.ask(BORROW_QUESTION, BORROW_OPTIONS) == 0:
		await _borrow_fire()
	_riddle_busy = false


func _borrow_fire() -> void:
	_lock_player_with_source(_player, BORROW_FIRE_LOCK)
	_prompt.modulate.a = 0.0
	await _candle.borrow_fire(_investigation_03.global_position + Vector2(-60, -107))
	StoryFlagManager.set_flag(FLAG_FIRE_BORROWED)
	_apply_lantern_change()
	_courtyard.autosave()
	_unlock_player_with_source(_player, BORROW_FIRE_LOCK)
	_prompt.modulate.a = 1.0


func _on_lantern_change_triggered(_actor: Node) -> void:
	if _riddle_busy or StoryFlagManager.has_flag(FLAG_INCENSE_MEMORY_FINISHED):
		return
	_begin_riddle(LANTERN_CHANGE_LOCK)
	var was_done := _photo_done
	var first_look := not _slips_out
	if first_look:
		_slips_out = true
		_show_lanterns(true, false)
		await _candle.unfold()
	_puzzle.open(_solved_riddles())
	await _puzzle.closed
	if first_look:
		await _candle.settle_slips()
	if _photo_done and not was_done:
		_dialogue.show_subtitle("这盏香炉……莫不是前路那个", 4.0)
	await _end_riddle(LANTERN_CHANGE_LOCK)


## 解开一则就存一次；碎片还没点收也不会丢。
func _on_riddle_solved(index: int) -> void:
	StoryFlagManager.set_flag(RIDDLE_FLAGS[index])
	if not false in _solved_riddles():
		StoryFlagManager.set_flag(FLAG_LANTERNS_CHANGED)
	_apply_lantern_change()
	_courtyard.autosave()


func _solved_riddles() -> Array[bool]:
	var solved: Array[bool] = []
	for flag: StringName in RIDDLE_FLAGS:
		solved.append(StoryFlagManager.has_flag(flag) or StoryFlagManager.has_flag(FLAG_LANTERNS_CHANGED))
	return solved


func _begin_riddle(source: StringName) -> void:
	_riddle_busy = true
	_dialogue.clear_subtitle()
	_lock_player_with_source(_player, source)
	_prompt.modulate.a = 0.0


func _end_riddle(source: StringName) -> void:
	_riddle.close()
	# 等检测器在锁内吃到收笺的按键沿，避免原地又调查一次。
	await get_tree().physics_frame
	await get_tree().physics_frame
	_unlock_player_with_source(_player, source)
	_prompt.modulate.a = 1.0
	_riddle_busy = false


func _on_incense_memory_triggered(_actor: Node) -> void:
	if _riddle_busy or StoryFlagManager.has_flag(FLAG_INCENSE_MEMORY_FINISHED):
		return
	if not _carrying:
		_show_liniang_dialogue(BURNER_NO_FIRE_TEXT if StoryFlagManager.has_flag(FLAG_C01_INCENSE_NOTE_READ)
			else BURNER_NO_FIRE_NO_NOTE_TEXT)
		return
	if not _photo_done:
		_show_liniang_dialogue(BURNER_NO_PHOTO_TEXT)
		return
	_begin_riddle(INCENSE_MEMORY_LOCK)
	_riddle.open_vessels()
	while true:
		var choice := await _riddle.choose()
		match choice:
			-1:
				await _end_riddle(INCENSE_MEMORY_LOCK)
				return
			RiddleView.Vessel.BURNER:
				break
			RiddleView.Vessel.POT:
				_dialogue.show_subtitle("照片上的不是这只罐子。", 2.6)
			RiddleView.Vessel.VASES:
				_dialogue.show_subtitle("照片上的不是花瓶。", 2.6)
	_dialogue.clear_subtitle()
	var origin := _candle.get_canvas_transform() * _candle.wick_position()
	await _riddle.ignite(_riddle.get_global_transform_with_canvas().affine_inverse() * origin)
	await _white_fade.fade_out(0.9)
	if not _courtyard.go_to_temporary_scene(INCENSE_MEMORY_SCENE):
		_riddle.close()
		await _white_fade.fade_in()
		await _end_riddle(INCENSE_MEMORY_LOCK)


func _process(delta: float) -> void:
	if _riddle_busy or _settled or _player == null or _player.call(&"is_input_locked"):
		return
	var x := _player.global_position.x
	if (not _saw_gate_grass and x >= GATE_GRASS_FROM_X and x < GATE_GRASS_TO_X
			and not _dialogue.is_showing()):
		_saw_gate_grass = true
		_dialogue.show_subtitle(GATE_GRASS_TEXT, GATE_GRASS_SECONDS)
	if not _saw_ember and not _carrying and x >= 4040.0 and x < 4460.0:
		_saw_ember = true
		_candle.foreshadow()
	if not _photo_done:
		if not _missed_lamps and x > 7330.0:
			_missed_lamps = true
			_dialogue.show_subtitle("那几盏灯笼……嘴里似乎还衔着什么。", 3.6)
		return
	if _carrying and not _wrong_way and x > 7330.0:
		_wrong_way = true
		_candle.flutter()
		_dialogue.clear_subtitle()
		_dialogue.show_subtitle("既已有火，倒不如回去瞧瞧", 3.6)
	if _dialogue.is_showing():
		return
	# 照片齐了还在转悠：先提醒去墓前借火，有了火再提醒香炉在哪。
	_search_time += delta
	if not _carrying:
		if _hint_step == 0 and _search_time >= 25.0:
			_hint_step = 1
			_dialogue.show_subtitle("要点香炉，得先有火……方才那座墓前，好像燃着蜡烛。", 4.0)
	elif _hint_step < 2 and _search_time >= 48.0:
		_hint_step = 2
		_dialogue.show_subtitle("照片上那只香炉，就在方才那面墙底下……", 4.0)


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


## 灯谜、照片、持烛三样的终态，幂等，现场和读档共用；回忆结束优先。
func _apply_lantern_change() -> void:
	_settled = StoryFlagManager.has_flag(FLAG_INCENSE_MEMORY_FINISHED)
	_photo_done = StoryFlagManager.has_flag(FLAG_LANTERNS_CHANGED)
	_carrying = StoryFlagManager.has_flag(FLAG_FIRE_BORROWED) and not _settled
	_slips_out = _slips_out or true in _solved_riddles()
	_show_lanterns(_slips_out and not _settled, _settled)
	_set_interactable_active(_lantern_change_trigger, not _settled)
	_set_interactable_active(_incense_memory_trigger, not _settled)
	_incense_memory_trigger.set_content_revision(1 if _carrying and _photo_done else 0)
	_candle.apply_candle(_carrying)


func _show_lanterns(show_changed_art: bool, settled: bool) -> void:
	# 回忆结束后原版长图整张撤掉（贴图置空；Backdrop 只在进树时算 scale，不受影响），
	# 由子节点里的人头灯笼和红光顶上。
	if _lantern_one_art != null:
		_lantern_one_art.texture = null if settled else (
				lantern_one_changed_texture if show_changed_art else _lantern_one_original_texture)
	if _lantern_two_art != null:
		_lantern_two_art.texture = null if settled else (
				lantern_two_changed_texture if show_changed_art else _lantern_two_original_texture)
	for part: CanvasItem in _settled_lantern_parts:
		if part != null:
			part.visible = settled
	var shift := LANTERN_SETTLED_SHIFT_X if settled else 0.0
	for art: Sprite2D in [_lantern_one_art, _lantern_two_art]:
		if art != null:
			art.position.x = shift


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


func _set_interactable_active(interactable: Interactable, active: bool) -> void:
	if interactable == null:
		return
	interactable.visible = active
	interactable.monitoring = active
	interactable.monitorable = active
	var collision := interactable.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if collision != null:
		collision.set_deferred(&"disabled", not active)


func _lock_player_with_source(player: Node, source: StringName) -> void:
	if player != null and player.has_method("begin_interaction"):
		player.call("begin_interaction", source)


func _unlock_player_with_source(player: Node, source: StringName) -> void:
	if player != null and player.has_method("end_interaction"):
		player.call("end_interaction", source)


func _show_liniang_dialogue(text: String) -> void:
	if _dialogue != null and _dialogue.has_method("show_text"):
		_dialogue.call("show_text", text, null, SPEAKER_LINIANG)


# --- 回程墙下：拼箱 → 记忆 → 撑不上去 → 被家丁发现 → 黑幕进游廊 -------------------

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
	_prompt.modulate.a = 0.0  # 人站在箱子的交互区里：整段演出别让提示眼睛挂在她身上
	if not StoryFlagManager.has_flag(FLAG_WALL_MEMORY_SEEN):
		await _say_and_wait(BOX_READY_THOUGHT, SPEAKER_LINIANG)
	_stand_on_box()
	_set_back_pose(true)
	if not StoryFlagManager.has_flag(FLAG_WALL_MEMORY_SEEN):
		StoryFlagManager.set_flag(FLAG_WALL_MEMORY_SEEN, true, false)
		if _wall_memory != null:
			_wall_memory.play()
			await _wall_memory.finished
		await _say_and_wait(MEMORY_AFTER_THOUGHT, SPEAKER_LINIANG)
	await _say_and_wait(CLIMB_TRY_THOUGHT, SPEAKER_LINIANG)
	await _try_climb()
	await _say_and_wait(CLIMB_FAIL_THOUGHT, SPEAKER_LINIANG)
	await _play_servant_crowd()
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


## 被家丁发现的过场：闪烁 → 花窗挤满家丁 →（台词）→ 丽娘摔下箱子 → 黑幕。演完停在全黑。
## 台词由这里放：过场挤满后发 `crowd_filled` 停住等，说完调 `release()` 接着摔。
func _play_servant_crowd() -> void:
	if _servant_crowd == null:
		push_warning("courtyard_03: 没有 Cutscenes/ServantCrowd，跳过被家丁发现的过场。")
		servant_crowd_filled.emit()
		await _say_guard_line()
		return
	var has_line := not GUARD_FACE_LINE.is_empty()
	_servant_crowd.set(&"wait_for_release", has_line)
	_servant_crowd.play()
	await Signal(_servant_crowd, &"crowd_filled")
	servant_crowd_filled.emit()
	if has_line:
		await _say_guard_line()
		_servant_crowd.call(&"release")
	if _servant_crowd.is_playing():
		await _servant_crowd.finished


## 诡异版对话框：Boss 样式的黑团涌出，字一个个打颤，黑团按心跳节奏起伏、越说越躁（照搬游廊花窗家丁
## 第三句的动法），同时放冷笑。翻页关框后黑团强度复原。
func _say_guard_line() -> void:
	if _dialogue == null or GUARD_FACE_LINE.is_empty():
		return
	_dialogue.show_text(GUARD_FACE_LINE, null, SPEAKER_GUARD)
	_dialogue.tremble_current_line(GUARD_LINE_TREMBLE, GUARD_LINE_TREMBLE_RATE)
	_play_guard_laugh()
	_animate_guard_line()
	await _dialogue.closed
	_dialogue.set_boss_agitation(1.0)


## 黑团起伏：底子 1.17，0.76–1.38 秒间再涨 0.4（像墨往外渗），叠一个约 1.06 秒一跳的心跳。
func _animate_guard_line() -> void:
	var start := Time.get_ticks_msec()
	while is_inside_tree() and _dialogue.is_showing() and _dialogue.get_current_text() == GUARD_FACE_LINE:
		var t := (Time.get_ticks_msec() - start) * 0.001
		var pulse := pow(0.5 + 0.5 * sin(t * TAU / 1.06), 3.0)
		_dialogue.set_boss_agitation(1.17 + 0.40 * smoothstep(0.76, 1.38, t) + 0.34 * pulse)
		await get_tree().process_frame


func _play_guard_laugh() -> void:
	if guard_laugh_sound == null:
		return
	if _guard_laugh == null:
		_guard_laugh = AudioStreamPlayer.new()
		_guard_laugh.name = "GuardLaugh"
		add_child(_guard_laugh)
	_guard_laugh.stream = guard_laugh_sound
	_guard_laugh.volume_db = guard_laugh_volume_db
	_guard_laugh.play()


## 黑着写完成 Flag → 切到游廊（母亲的噩梦）。没有失败分支。
## 过场已经停在全黑就不再淡；没有过场时自己慢慢黑下去。
func _faint_into_nightmare() -> void:
	if _screen_fade != null and not _screen_fade.is_opaque():
		await _screen_fade.fade_out(FAINT_FADE_SECONDS)
	NightmareDirector.mark_black_start()
	_set_back_pose(false)
	StoryFlagManager.set_flag(FLAG_WALL_ATTEMPT_FINISHED)
	StoryFlagManager.set_flag(NightmareDirector.FLAG_ENTER_FADE_PENDING)
	_wall_attempt_running = false
	_prompt.modulate.a = 1.0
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


## 换成 / 换回背影：背影挂在玩家 Sprite 旁边（同一个 PlayerVisual 下、同样的缩放偏移），藏起 Sprite。
func _set_back_pose(shown: bool) -> void:
	var sprite := _player.get_node_or_null(^"PlayerVisual/Sprite") as AnimatedSprite2D \
		if _player != null else null
	if not shown:
		if _back_pose != null:
			_back_pose.queue_free()
			_back_pose = null
		if _back_pose_hid_sprite and sprite != null:
			sprite.visible = true
		_back_pose_hid_sprite = false
		return
	if _back_pose != null or back_pose_texture == null or sprite == null:
		return
	_back_pose = Sprite2D.new()
	_back_pose.name = "BackPose"
	_back_pose.texture = back_pose_texture
	_back_pose.centered = sprite.centered
	_back_pose.offset = sprite.offset
	_back_pose.position = sprite.position
	_back_pose.scale = Vector2(absf(sprite.scale.x), absf(sprite.scale.y))
	_back_pose.material = sprite.material
	_back_pose.modulate = sprite.modulate
	_back_pose.self_modulate = sprite.self_modulate
	var visual := sprite.get_parent()
	visual.add_child(_back_pose)
	visual.move_child(_back_pose, sprite.get_index() + 1)
	_back_pose_hid_sprite = sprite.visible
	sprite.visible = false


## 现在是不是背影（测试 / 调试用）。
func is_back_pose_shown() -> bool:
	return _back_pose != null and _back_pose.visible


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
		_box_skeleton_visual.self_modulate = Color.WHITE if memory_done else BOX_DORMANT_TINT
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


func _say_and_wait(text: String, speaker: String) -> void:
	if _dialogue == null or not _dialogue.has_method("show_text"):
		return
	_dialogue.call("show_text", text, null, speaker)
	await Signal(_dialogue, &"closed")
