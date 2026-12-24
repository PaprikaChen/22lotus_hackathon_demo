extends StoryDirector
## courtyard_03 香炉回忆 v2（试验关）的编排：三扇花窗各连一段窥视回忆。
##
## 2026-12-21 起替换原 `courtyard_03_incense_memory`（c03 的香炉入口进这一关），原关卡的
## 叙事全部搬过来，换了呈现方式：
##   · 开放顺序：香炉 → 木马 → 岁安绦（一扇窗 = 一个生辰）。三扇一直看得见：没轮到的
##     窗是灰的、不能调查；轮到的那扇恢复颜色、轻轻发亮；看过的照常亮着，可以再看（只看画）。
##     鱼群一直围在轮到的那扇窗下面绕圈引路，看完一扇就整圈游到下一扇窗下。
##   · 回忆对白只放下黑边字幕（`memory_line_player.gd`），按每页字数计时，
##     画面跟着台词动（小场景的 `peep_cues.gd`）；对白放完才出现「按 E 返回」。
##   · 旁白放在离开回忆的白幕上（NarrationOverlay，接在渐白后面，白接白）。
##   · 第一扇回来、丽娘转回正面时，成年丽娘对话框：“这声音……是我？”
##   · 再看已经看过的窗：只看画，不放对白和旁白。
## 台词按 2026-12-24 的《游戏文本整理》，和早先的童声录音已经对不上：真人录音取消，只放字幕
## （音频文件留着没删，也没接）。文案终稿归用户。
##
## 箱子碎片和离场（已接）：三扇窗都看过 → 鱼群在最后那扇（岁安绦）窗下绕一会儿，再领她
## 回最左边的木马窗下打转 → 丽娘走近，鱼群受惊散开，木板从水下浮上来（`fish_fragment_reveal.gd`，
## 浮稳时下黑边一句心声）→ 按 E / 点木板弹出盖子的画中画 → 再按一下收下 → 下黑边
## “把它收进了梦奁。”→ 白幕淡出，回主庭院（写完成 / 回程 Flag，和原关卡一样；回程
## 那句“原来……竟也有人这般，盼我平安…”由 courtyard_03 接）。已经收过这块时，三扇看完
## 直接淡出离场。
##
## 一段回忆的流程：
##   点窗 → 锁玩家、丽娘立刻换成背影、藏起交互提示 →
##   镜头快速拉近那扇窗（窗下 `CameraFocus` 标记，没有就用 EyeAnchor）→
##   拉近的后半段开始渐入纯白，镜头继续缓缓往里推 → 全白时换上回忆 → 从白里亮起 →
##   等玩家按离开键 → 渐白 → 收起回忆、镜头 / 背影 / 提示复位 → 亮起 → 解锁。
##
## 背影：`back_pose_texture` 拖一张图进来即可（按玩家帧的规格画：512×512 单格、
## 脚底位置和 idle 一致，显示时照抄玩家 Sprite 的缩放和偏移）。留空则不换造型，
## 其余转场照常。倒影会跟着换成背影。

const MemoryPeepView := preload("res://scripts/ui/memory_peep_view.gd")
const PEEP_LOCK := &"incense_memory_peep"
const LEAVE_LOCK := &"incense_memory_leave"
const FLAG_MEMORY_FINISHED := &"courtyard_03.incense_memory_finished"
const FLAG_RETURN_PENDING := &"courtyard_03.incense_memory_return_pending"
const FLAG_BOX_FRAGMENT_TAKEN := &"courtyard_03.box_fragment_taken"
const MEMORY_TRUNK_FRAGMENT := &"travel_trunk_fragment"
## 收下木板后下黑边的一句。
const FRAGMENT_TAKEN_TEXT := "把它收进了梦奁。"
## 木板浮稳时下黑边的心声。占位文案，终稿归用户。
const FRAGMENT_FOUND_TEXT := "水里……浮上来一块木板。"

const CHILD_LINIANG := "幼年丽娘"
const CHILD_CHUNXIANG := "幼年春香"
const ADULT_LINIANG := "丽娘"
## 第一扇窗回来、转回正面时成年丽娘的回望。
const ADULT_ECHO_TEXT := "这声音……是我？"
## 三扇窗按故事顺序：香炉（她来了）→ 木马（她陪我）→ 岁安绦（她不来了）。
const WINDOW_COUNT := 3
## 离开回忆时白幕上的旁白，按故事顺序。空一行 = 翻一页。
const NARRATIONS: Array[String] = [
	"从两岁到四岁，这炉香总在丽娘生辰燃起。\n\n那段记忆里，总有一个模糊而亲切的面孔。",
	"三道刻痕，记下丽娘两岁、三岁、四岁的身高。\n\n有人陪她玩耍，也把未走完的山河讲给她听。",
	"那年生辰，那人没有留下姓名，也没有再许下来年。\n\n褪色的布条在风中轻轻摇曳，上面写着：\n\n“愿丽娘岁岁平安。”",
]

@export var player_path: NodePath
@export var fade_path: NodePath
@export var peep_view_path: NodePath
@export var camera_path: NodePath
@export var prompt_path: NodePath
## 关卡里的倒影节点（water_reflection.gd），换背影时让它映背影。
@export var reflection_path: NodePath
## 关卡里显示背影用的 AnimatedSprite2D（平时隐藏）。
@export var back_pose_path: NodePath

## 鱼群引出箱子碎片的组件（`fish_fragment_reveal.gd`）。
@export var fragment_reveal_path: NodePath
## 池塘鱼群（`pond_fish_school.gd`）：平时围在下一扇该看的窗下面引路。
@export var fish_school_path: NodePath
## 对话框：下黑边短句（字幕、心声）和成年丽娘的立绘对话都用它。
@export var dialogue_box_path: NodePath
## 回忆画面里的对白字幕（`memory_line_player.gd`）。
@export var line_player_path: NodePath
## 离开回忆时白幕上的旁白（NarrationOverlay）。
@export var narration_path: NodePath
## 关卡配乐（`level_bgm.gd`）。场景里关掉了进关自动播放：第一次点开第一扇窗时才渐入。
@export var bgm_path: NodePath
## 配乐渐入用多久（秒）。
@export_range(0.0, 15.0, 0.1, "suffix:s") var bgm_fade_in_seconds: float = 5.0
## 配音已取消，留空 = 仅放字幕。
@export var young_liniang_voices: Array[AudioStream] = []

@export_group("Windows")
@export var incense_burner_window_path: NodePath
@export var wooden_horse_window_path: NodePath
@export var prayer_cloth_window_path: NodePath
## 三扇窗在地图上的画（MapBack 里的 Sprite2D），用来做“没轮到 / 轮到 / 看过”的明暗。
@export var incense_burner_window_art_path: NodePath
@export var wooden_horse_window_art_path: NodePath
@export var prayer_cloth_window_art_path: NodePath
## 垫在墙后面、从窗洞里露出来的灰底（ColorRect，颜色在场景里调）：盖住窗洞后面的绿底，
## 只在那扇窗没轮到时显示。
@export var incense_burner_grey_pane_path: NodePath
@export var wooden_horse_grey_pane_path: NodePath
@export var prayer_cloth_grey_pane_path: NodePath

@export_group("Window Order Look")
## 没轮到的窗画（已去成灰色）盖在灰底上的不透明度（占位效果，样子由美术定）。
@export_range(0.0, 1.0, 0.01) var locked_window_alpha: float = 0.35
## 轮到的那扇窗发亮的幅度（modulate 超过 1 的部分）。
@export_range(0.0, 1.0, 0.01) var active_window_glow: float = 0.18
## 发亮一呼一吸的秒数。
@export_range(0.5, 8.0, 0.1) var active_window_glow_seconds: float = 2.6
## 窗在几种状态之间过渡的秒数。
@export_range(0.0, 3.0, 0.05) var window_state_fade_seconds: float = 0.8

@export_group("Fish Guide")
## 鱼群围在下一扇该看的窗下面绕圈；看完一扇就整圈游到下一扇窗下。
@export var fish_guide_enabled: bool = true
## 从一扇窗下游到下一扇窗下的速度（世界 px/s）。
@export var fish_guide_speed: float = 170.0
## 绕圈的水深（世界 y）；负数 = 和木板（FishFragment）同一深度。
@export var fish_guide_y: float = -1.0

@export_group("Vignettes")
@export var incense_burner_vignette: PackedScene
@export var wooden_horse_vignette: PackedScene
@export var prayer_cloth_vignette: PackedScene

@export_group("Back Pose")
## 丽娘背影（单帧）。留空 = 不换造型。
@export var back_pose_texture: Texture2D

@export_group("Liniang Grade")
## 这一关给丽娘套的调色材质（玩家 Sprite 和背影都用它；倒影自己有一套）。
## 人物原画的黑在高饱和浅色场景里太重，用 `sprite_scene_grade.gdshader` 抬黑提亮。
## 留空 = 原画。只在这一关生效，不改玩家场景。
@export var liniang_material: Material

@export_group("Window Zoom")
## 快速拉近到的镜头缩放。
@export_range(1.0, 6.0, 0.05) var zoom_target: float = 2.4
## 快速拉近用时。
@export_range(0.05, 3.0, 0.05) var zoom_seconds: float = 0.7
## 渐白期间镜头再往里推多少（相对 zoom_target 的倍数，1 = 不推）。
@export_range(1.0, 2.0, 0.01) var zoom_creep: float = 1.12
## 从开始拉近到开始渐白的间隔（小于 zoom_seconds 就是拉近后半段已经开始泛白）。
@export_range(0.0, 3.0, 0.05) var white_delay: float = 0.45
## 渐入纯白用时。
@export_range(0.05, 4.0, 0.05) var white_seconds: float = 1.1
## 全白后停多久再换上回忆。
@export_range(0.0, 2.0, 0.05) var white_hold_seconds: float = 0.15
## 进出回忆用的幕布颜色。
@export var memory_fade_color: Color = Color(1, 1, 1, 1)

@export_group("Timing")
## 从白里亮起 / 离开回忆时渐白的单程秒数。
@export_range(0.0, 2.0, 0.05) var fade_seconds: float = 0.6
## 进关时从黑幕亮起的秒数。
@export_range(0.0, 3.0, 0.05) var opening_fade_seconds: float = 0.8
## 收下木板后那一句在下黑边停留的秒数，之后开始淡出离场。
@export_range(0.0, 5.0, 0.1) var taken_text_seconds: float = 1.8
## 离场淡入纯白的秒数。
@export_range(0.05, 4.0, 0.05) var leave_fade_seconds: float = 1.2

@onready var _player: Node = get_node_or_null(player_path)
@onready var _fade: ScreenFade = get_node_or_null(fade_path) as ScreenFade
@onready var _peep: MemoryPeepView = get_node_or_null(peep_view_path) as MemoryPeepView
@onready var _camera: Camera2D = get_node_or_null(camera_path) as Camera2D
@onready var _prompt: CanvasItem = get_node_or_null(prompt_path) as CanvasItem
@onready var _reflection: Node = get_node_or_null(reflection_path)
@onready var _back_pose: AnimatedSprite2D = get_node_or_null(back_pose_path) as AnimatedSprite2D
@onready var _fragment_reveal: Node = get_node_or_null(fragment_reveal_path)
@onready var _fish_school: Node2D = get_node_or_null(fish_school_path) as Node2D
@onready var _dialogue: Node = get_node_or_null(dialogue_box_path)
@onready var _line_player: Node = get_node_or_null(line_player_path)
@onready var _narration: Node = get_node_or_null(narration_path)
@onready var _bgm: LevelBgm = get_node_or_null(bgm_path) as LevelBgm

var _playing: bool = false
## 看过的花窗（按顺序看完一段才算；同一扇再看不重复算）。三扇都看过就开始碎片 / 离场。
var _seen_windows: Dictionary = {}
## 按故事顺序已经看完几扇（0..3）；下一扇该看的就是 _windows[_story_step]。
var _story_step: int = 0
## 故事顺序的三扇窗和它们在地图上的画。
var _windows: Array[Interactable] = []
var _window_arts: Array[CanvasItem] = []
var _window_grey_panes: Array[CanvasItem] = []
var _window_tweens: Array[Tween] = []
var _glow_time: float = 0.0
var _finale_started: bool = false
var _leaving: bool = false
var _camera_home_position: Vector2 = Vector2.ZERO
var _camera_home_zoom: Vector2 = Vector2.ONE
var _camera_tween: Tween = null
var _back_pose_frames: SpriteFrames = null
var _back_pose_frames_texture: Texture2D = null
var _back_pose_shown: bool = false


func _connect_actors() -> void:
	if _camera != null:
		_camera_home_position = _camera.position
		_camera_home_zoom = _camera.zoom
	if _back_pose != null:
		_back_pose.visible = false
	_apply_liniang_material()
	_connect_window(incense_burner_window_path, incense_burner_vignette, incense_burner_window_art_path,
		incense_burner_grey_pane_path)
	_connect_window(wooden_horse_window_path, wooden_horse_vignette, wooden_horse_window_art_path,
		wooden_horse_grey_pane_path)
	_connect_window(prayer_cloth_window_path, prayer_cloth_vignette, prayer_cloth_window_art_path,
		prayer_cloth_grey_pane_path)
	if _fragment_reveal != null and _fragment_reveal.has_signal(&"collected"):
		_fragment_reveal.connect(&"collected", _on_fragment_collected)
	if _fragment_reveal != null and _fragment_reveal.has_signal(&"revealed"):
		_fragment_reveal.connect(&"revealed", _on_fragment_revealed)


func _restore_story_state() -> void:
	_apply_window_order(true)


func _process(delta: float) -> void:
	# 轮到的那扇窗一呼一吸地发亮。
	if _story_step >= _windows.size() or _leaving:
		return
	var art := _window_arts[_story_step]
	if art == null or (_window_tweens[_story_step] != null and _window_tweens[_story_step].is_running()):
		return
	_glow_time += delta
	var w := TAU / maxf(active_window_glow_seconds, 0.1)
	var g := 1.0 + active_window_glow * (0.5 - 0.5 * cos(_glow_time * w))
	art.modulate = Color(g, g, g, 1.0)


func _on_story_ready() -> void:
	if _fade == null:
		return
	_begin_lock(_player)
	_fade.set_opaque(true)
	await _fade.fade_in(opening_fade_seconds)
	_end_lock(_player)


## 是否正在播放某段回忆（含进出转场）。
func is_playing() -> bool:
	return _playing


## 现在是否显示着背影（测试用）。
func is_back_pose_shown() -> bool:
	return _back_pose_shown


## 看过几扇花窗（测试用）。
func get_seen_window_count() -> int:
	return _seen_windows.size()


## 下一扇该看的窗（看完三扇后是 null）。
func get_next_window() -> Interactable:
	return _windows[_story_step] if _story_step < _windows.size() else null


## 按故事顺序已经看完几扇。
func get_story_step() -> int:
	return _story_step


## 是否已经在淡出离场（测试用）。
func is_leaving() -> bool:
	return _leaving


## 某扇窗拉近时镜头要对准的世界坐标（已按画面边界夹好）。
func get_window_focus(window: Node2D, zoom: float) -> Vector2:
	var focus := window.global_position
	var marker := window.get_node_or_null("CameraFocus") as Node2D
	if marker == null:
		marker = window.get_node_or_null("EyeAnchor") as Node2D
	if marker != null:
		focus = marker.global_position
	return _clamp_camera(focus, zoom)


func _connect_window(path: NodePath, vignette: PackedScene, art_path: NodePath,
		grey_pane_path: NodePath) -> void:
	var window := get_node_or_null(path) as Interactable
	if window == null:
		push_warning("IncenseMemoryV2Director: 找不到花窗 '%s'。" % path)
		return
	_windows.append(window)
	_window_arts.append(get_node_or_null(art_path) as CanvasItem)
	_window_grey_panes.append(get_node_or_null(grey_pane_path) as CanvasItem)
	_window_tweens.append(null)
	window.interacted.connect(_on_window_interacted.bind(window, vignette))


func _on_window_interacted(player: Node, window: Interactable, vignette: PackedScene) -> void:
	if _playing or _peep == null or vignette == null:
		return
	var step := _windows.find(window)
	if step < 0 or step > _story_step:
		return
	# 第一次看这一段：放对白、旁白；再看：只看画。
	var first_time := step == _story_step
	if step == 0:
		_start_bgm()
	_playing = true
	_begin_lock(player)
	var original_fade_color := _fade.color if _fade != null else Color.BLACK
	if _fade != null:
		_fade.color = memory_fade_color
	_set_back_pose(true)
	_set_prompt_hidden(true)

	await _zoom_and_whiten(window)
	_peep.open(vignette)
	if first_time and _line_player != null:
		_peep.call(&"set_dismiss_enabled", false)
	await _fade_in()
	if first_time and _line_player != null:
		await _line_player.call(&"play", _lines_for(step), _peep.get_content())
		_peep.call(&"set_dismiss_enabled", true)
	if not _peep.is_dismiss_requested():
		await _peep.dismiss_requested

	await _fade_out()
	_peep.close()
	_reset_camera()
	_set_back_pose(false)
	if first_time:
		await _show_narration(NARRATIONS[step] if step < NARRATIONS.size() else "")
	else:
		await _fade_in()
	if _fade != null:
		_fade.color = original_fade_color
	if first_time and step == 0:
		await _show_dialogue(ADULT_ECHO_TEXT, ADULT_LINIANG)
	_set_prompt_hidden(false)
	_end_lock(player)
	_playing = false
	_seen_windows[window.name] = true
	if first_time:
		_story_step += 1
		_apply_window_order()
	if _story_step >= WINDOW_COUNT:
		_start_finale()


## 配乐从点开第一扇窗开始渐入（进关时是静的）。已经在放就不动，免得再看时音量被重拉一遍。
func _start_bgm() -> void:
	if _bgm != null and not _bgm.playing:
		_bgm.fade_in(bgm_fade_in_seconds)


## 配乐是否已经开始（测试用）。
func is_bgm_started() -> bool:
	return _bgm != null and _bgm.playing


## 三段回忆的对白（见文件头）。配音序号对应 young_liniang_voices。
func _lines_for(step: int) -> Array:
	match step:
		0:
			return [
				_line(CHILD_LINIANG, "春香，你说人死了还会回来吗？", 0),
				_line(CHILD_CHUNXIANG, "我娘说人死了会化成星星，星星好远，应当是不会回来了。"),
				_line(CHILD_LINIANG, "可这香一点，她就来了。\n\n香灭了，就又不见了。", 1),
			]
		1:
			return [
				_line(CHILD_CHUNXIANG, "她都陪你做了些什么？"),
				_line(CHILD_LINIANG, "她量我有多高，陪我骑小马。\n\n还同我讲江州的雨，岷山的雪。", 2, &"ride"),
				_line(CHILD_CHUNXIANG, "你知道她是谁吗？", -1, &"still"),
				_line("", "幼年丽娘想了很久。"),
				_line(CHILD_LINIANG, "我不知道。", 3),
				_line(CHILD_LINIANG, "可她认得我。", 4, &"soft", 0.7),
			]
		2:
			return [
				_line(CHILD_CHUNXIANG, "明年她还会来吗？"),
				_line(CHILD_LINIANG, "不来了。", 5, &"gust"),
				_line(CHILD_CHUNXIANG, "怎得不来了？"),
				_line(CHILD_LINIANG,
					"她说，小孩子不能老在梦里待着。\n\n她还说，无论是否能相见，\n\n我好好的，她就放心了。", 6),
			]
	return []


func _line(speaker: String, text: String, voice_index: int = -1,
		cue: StringName = &"", pause: float = 0.0) -> Dictionary:
	var line := {"speaker": speaker, "text": text, "cue": cue, "pause": pause}
	if voice_index >= 0 and voice_index < young_liniang_voices.size():
		line["voice"] = young_liniang_voices[voice_index]
	return line


## 渐白之后接旁白白幕：先在全白下点亮旁白的白底，再撤掉渐白（白接白看不出），
## 放完旁白，旁白白幕自己淡出露出水院。没有旁白时照常从白里亮起。
func _show_narration(text: String) -> void:
	if _narration == null or text.strip_edges().is_empty():
		await _fade_in()
		return
	await _narration.call(&"begin_session")
	if _fade != null:
		_fade.set_opaque(false)
	await _narration.call(&"show_line", text)
	await _narration.call(&"end_session")


## 立绘对话框说一句，等玩家关掉。
func _show_dialogue(text: String, speaker: String) -> void:
	if _dialogue == null or not _dialogue.has_method(&"show_text"):
		return
	_dialogue.call(&"show_text", text, null, speaker)
	await Signal(_dialogue, &"closed")


## 按 _story_step 摆好三扇窗：看过的照常亮、可以再看；轮到的可以调查、轻轻发亮；
## 没轮到的是灰的（窗画去色 + 窗洞垫灰底）、不能调查。`instant` 时不做过渡（进关 / 读档）。
func _apply_window_order(instant: bool = false) -> void:
	for i in _windows.size():
		var enabled := i <= _story_step
		_set_window_enabled(_windows[i], enabled)
		var art := _window_arts[i]
		if art == null:
			continue
		var target := Color(1, 1, 1, 1.0 if enabled else locked_window_alpha)
		var grey := 0.0 if enabled else 1.0
		var pane := _window_grey_panes[i]
		if _window_tweens[i] != null and _window_tweens[i].is_valid():
			_window_tweens[i].kill()
		_window_tweens[i] = null
		if instant or window_state_fade_seconds <= 0.0:
			art.modulate = target
			if art.material != null:
				art.set_indexed(^"material:shader_parameter/grey", grey)
			if pane != null:
				pane.modulate.a = grey
		else:
			var tween := create_tween().set_parallel()
			tween.tween_property(art, "modulate", target, window_state_fade_seconds)
			if art.material != null:
				tween.tween_property(art, "material:shader_parameter/grey", grey, window_state_fade_seconds)
			if pane != null:
				tween.tween_property(pane, "modulate:a", grey, window_state_fade_seconds)
			_window_tweens[i] = tween
	_glow_time = 0.0
	_update_fish_guide(instant)
	_refresh_player_detector()


## 重新让鱼群围到下一扇该看的窗下（测试把鱼放开之后用）。
func refresh_fish_guide() -> void:
	_update_fish_guide(true)


## 鱼群围到下一扇该看的窗下绕圈：还没聚就直接游过去聚，已经聚着就整圈平移过去。
## 三扇都看完后不动，交给碎片组件从这里领去木板。
func _update_fish_guide(instant: bool) -> void:
	if not fish_guide_enabled or _fish_school == null or not _fish_school.has_method(&"gather_at"):
		return
	if _story_step >= _windows.size() or _windows[_story_step] == null:
		return
	var target := get_fish_guide_point()
	var local := _fish_school.to_local(target)
	var gathering := bool(_fish_school.call(&"is_gathering"))
	if instant or not gathering or not _fish_school.has_method(&"glide_gather_to"):
		_fish_school.call(&"gather_at", local)
		return
	var from: Vector2 = _fish_school.to_global(_fish_school.call(&"get_gather_point"))
	_fish_school.call(&"glide_gather_to", local, from.distance_to(target) / maxf(fish_guide_speed, 1.0))


## 下一扇窗下鱼群绕圈的位置（世界坐标）；看完三扇后是木板的位置。
func get_fish_guide_point() -> Vector2:
	var y := fish_guide_y
	var reveal_2d := _fragment_reveal as Node2D
	if y < 0.0:
		y = reveal_2d.global_position.y if reveal_2d != null else 548.0
	if _story_step >= _windows.size() or _windows[_story_step] == null:
		return reveal_2d.global_position if reveal_2d != null else Vector2.ZERO
	return Vector2(_windows[_story_step].global_position.x, y)


func _set_window_enabled(window: Interactable, enabled: bool) -> void:
	if window == null:
		return
	window.set_deferred(&"monitoring", enabled)
	window.set_deferred(&"monitorable", enabled)
	var shape := window.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if shape != null:
		shape.set_deferred(&"disabled", not enabled)


## 碰撞开关不一定补发 area_entered / exited：等两帧物理让玩家的交互检测重新对一次。
func _refresh_player_detector() -> void:
	if not is_inside_tree():
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	var detector := _player.get_node_or_null(^"InteractionDetector") if _player != null else null
	if detector != null and detector.has_method(&"refresh_overlaps"):
		detector.call(&"refresh_overlaps")


## 三扇都看过：还没拿碎片就让鱼群引出木板；拿过了就直接离场。只跑一次。
func _start_finale() -> void:
	if _finale_started:
		return
	_finale_started = true
	if StoryFlagManager.has_flag(FLAG_BOX_FRAGMENT_TAKEN) or _fragment_reveal == null:
		_leave_memory()
		return
	_fragment_reveal.call(&"start")


## 木板浮稳：下黑边一句心声（丽娘不锁，可以直接走过去）。
func _on_fragment_revealed() -> void:
	if _dialogue != null and _dialogue.has_method(&"show_subtitle"):
		_dialogue.call(&"show_subtitle", FRAGMENT_FOUND_TEXT, 2.4)


## 画中画收下之后：记下碎片 → 下黑边一句 → 淡出离场。
func _on_fragment_collected(_player_node: Node) -> void:
	_begin_lock(_player, LEAVE_LOCK)
	# 木板就在木马花窗下面：收下后丽娘还站在窗的范围里，别让窗上的眼睛冒出来。
	_set_prompt_hidden(true)
	StoryFlagManager.set_flag(FLAG_BOX_FRAGMENT_TAKEN)
	MemoryManager.advance_memory(MEMORY_TRUNK_FRAGMENT)
	if _dialogue != null and _dialogue.has_method(&"show_subtitle") and taken_text_seconds > 0.0:
		# 浮上来那句可能还挂着；show_subtitle 在面板开着时不换字，先清掉。
		_dialogue.call(&"clear_subtitle")
		_dialogue.call(&"show_subtitle", FRAGMENT_TAKEN_TEXT, taken_text_seconds)
	if taken_text_seconds > 0.0:
		await get_tree().create_timer(taken_text_seconds).timeout
	_leave_memory()


## 写完成 / 回程 Flag，淡入纯白，回主庭院（和原关卡一样；回程对白由 courtyard_03 接）。
func _leave_memory() -> void:
	if _leaving:
		return
	_leaving = true
	_begin_lock(_player, LEAVE_LOCK)
	_set_prompt_hidden(true)
	StoryFlagManager.set_flag(FLAG_MEMORY_FINISHED)
	StoryFlagManager.set_flag(FLAG_RETURN_PENDING)
	if _fade != null:
		_fade.color = memory_fade_color
		await _fade.fade_out(leave_fade_seconds)
	if _level != null and _level.has_method(&"return_to_courtyard") \
			and bool(_level.call(&"return_to_courtyard")):
		return
	# 没法切场景（比如单独跑这一关的测试）：亮回来、还玩家操作。
	_leaving = false
	if _fade != null:
		await _fade.fade_in(leave_fade_seconds)
	_set_prompt_hidden(false)
	_end_lock(_player, LEAVE_LOCK)


## 镜头快速拉近窗户；拉近后半段开始渐白，白的过程中镜头继续缓缓推进。
func _zoom_and_whiten(window: Node2D) -> void:
	if _camera != null:
		_kill_camera_tween()
		var near := zoom_target
		var far := zoom_target * zoom_creep
		var focus_near := get_window_focus(window, near)
		var focus_far := get_window_focus(window, far)
		_camera_tween = create_tween()
		_camera_tween.tween_property(_camera, "zoom", Vector2(near, near), zoom_seconds) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_camera_tween.parallel().tween_property(_camera, "position", focus_near, zoom_seconds) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		var creep_seconds := maxf(white_delay + white_seconds + white_hold_seconds - zoom_seconds, 0.05)
		_camera_tween.tween_property(_camera, "zoom", Vector2(far, far), creep_seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_camera_tween.parallel().tween_property(_camera, "position", focus_far, creep_seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if white_delay > 0.0:
		await get_tree().create_timer(white_delay).timeout
	if _fade != null:
		await _fade.fade_out(white_seconds)
	if white_hold_seconds > 0.0:
		await get_tree().create_timer(white_hold_seconds).timeout
	_kill_camera_tween()


## 把镜头中心夹在地图里：拉近后画面（黑边之间的 1472×648 游戏区）不露出地图外面。
func _clamp_camera(focus: Vector2, zoom: float) -> Vector2:
	var half := Vector2(736.0, 324.0) / maxf(zoom, 0.001)
	var lo := _camera_home_position - Vector2(736.0, 324.0) + half
	var hi := _camera_home_position + Vector2(736.0, 324.0) - half
	return Vector2(clampf(focus.x, lo.x, hi.x), clampf(focus.y, lo.y, hi.y))


func _reset_camera() -> void:
	_kill_camera_tween()
	if _camera != null:
		_camera.zoom = _camera_home_zoom
		_camera.position = _camera_home_position


func _kill_camera_tween() -> void:
	if _camera_tween != null and _camera_tween.is_valid():
		_camera_tween.kill()
	_camera_tween = null


## 换成 / 换回背影：藏起玩家 Sprite，背影摆在丽娘脚下，倒影改映背影。
func _set_back_pose(shown: bool) -> void:
	var sprite := _player_sprite()
	if not shown:
		if _back_pose_shown:
			if _back_pose != null:
				_back_pose.visible = false
			if sprite != null:
				sprite.visible = true
			if _reflection != null and _reflection.has_method("set_source") and sprite != null:
				_reflection.call("set_source", sprite)
		_back_pose_shown = false
		return
	if _back_pose == null or back_pose_texture == null or sprite == null:
		return
	if _back_pose_frames == null or _back_pose_frames_texture != back_pose_texture:
		_back_pose_frames = SpriteFrames.new()
		_back_pose_frames.add_frame(&"default", back_pose_texture)
		_back_pose_frames_texture = back_pose_texture
	_back_pose.sprite_frames = _back_pose_frames
	_back_pose.animation = &"default"
	_back_pose.frame = 0
	_back_pose.centered = sprite.centered
	_back_pose.offset = sprite.offset
	_back_pose.flip_h = false
	_back_pose.global_transform = sprite.global_transform
	_back_pose.scale = Vector2(absf(_back_pose.scale.x), absf(_back_pose.scale.y))
	_back_pose.visible = true
	sprite.visible = false
	if _reflection != null and _reflection.has_method("set_source"):
		_reflection.call("set_source", _back_pose)
	_back_pose_shown = true


## 给丽娘（玩家 Sprite 和背影）套上本关的调色。
func _apply_liniang_material() -> void:
	if liniang_material == null:
		return
	var sprite := _player_sprite()
	if sprite != null:
		sprite.material = liniang_material
	if _back_pose != null:
		_back_pose.material = liniang_material


func _player_sprite() -> AnimatedSprite2D:
	if _player == null:
		return null
	return _player.get_node_or_null("PlayerVisual/Sprite") as AnimatedSprite2D


## 交互提示（窗上的眼睛）在转场期间藏起来，回来再显示。
func _set_prompt_hidden(hidden: bool) -> void:
	if _prompt != null:
		_prompt.modulate.a = 0.0 if hidden else 1.0


func _fade_out() -> void:
	if _fade != null:
		await _fade.fade_out(fade_seconds)


func _fade_in() -> void:
	if _fade != null:
		await _fade.fade_in(fade_seconds)


func _begin_lock(player: Node, source: StringName = PEEP_LOCK) -> void:
	if player != null and player.has_method("begin_interaction"):
		player.begin_interaction(source)


func _end_lock(player: Node, source: StringName = PEEP_LOCK) -> void:
	if player != null and player.has_method("end_interaction"):
		player.end_interaction(source)
