extends StoryDirector
## courtyard_03 香炉回忆 v2（试验关）的编排：三扇花窗各连一段窥视回忆。
##
## 这是替换原 `courtyard_03_incense_memory` 之前的效果试验关，还没有对白和开放顺序：
## 三扇窗随时都能看、看几次都行。效果确认后替换原关卡时，对白、开放顺序
## （香炉 → 木马 → 岁安绦）也加在这里（参照 courtyard_03_incense_memory_story_director.gd），
## 关卡场景和窥视视图不需要知道这些。
##
## 箱子碎片和离场（已接）：三扇窗都看过一遍（不论顺序）→ 鱼群聚到水面上一点打转 →
## 丽娘走近，鱼群受惊散开，木板从水下浮上来（`fish_fragment_reveal.gd`）→ 按 E 弹出
## 盖子的画中画 → 再按一下收下 → 下黑边显示一句“收下了”→ 白幕淡出，回主庭院
## （写完成 / 回程 Flag，和原关卡一样）。已经收过这块时，三扇看完直接淡出离场。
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
## 收下木板后下黑边的一句。占位文案，终稿归用户。
const FRAGMENT_TAKEN_TEXT := "收下了一块木板。"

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
## 显示“收下了”那一句用的对话框（只用它的下黑边短句）。
@export var dialogue_box_path: NodePath

@export_group("Windows")
@export var incense_burner_window_path: NodePath
@export var wooden_horse_window_path: NodePath
@export var prayer_cloth_window_path: NodePath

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
@onready var _dialogue: Node = get_node_or_null(dialogue_box_path)

var _playing: bool = false
## 看过的花窗（不论顺序、次数）。三扇都看过就开始碎片 / 离场。
var _seen_windows: Dictionary = {}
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
	_connect_window(incense_burner_window_path, incense_burner_vignette)
	_connect_window(wooden_horse_window_path, wooden_horse_vignette)
	_connect_window(prayer_cloth_window_path, prayer_cloth_vignette)
	if _fragment_reveal != null and _fragment_reveal.has_signal(&"collected"):
		_fragment_reveal.connect(&"collected", _on_fragment_collected)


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


func _connect_window(path: NodePath, vignette: PackedScene) -> void:
	var window := get_node_or_null(path) as Interactable
	if window == null:
		push_warning("IncenseMemoryV2Director: 找不到花窗 '%s'。" % path)
		return
	window.interacted.connect(_on_window_interacted.bind(window, vignette))


func _on_window_interacted(player: Node, window: Interactable, vignette: PackedScene) -> void:
	if _playing or _peep == null or vignette == null:
		return
	_playing = true
	_begin_lock(player)
	var original_fade_color := _fade.color if _fade != null else Color.BLACK
	if _fade != null:
		_fade.color = memory_fade_color
	_set_back_pose(true)
	_set_prompt_hidden(true)

	await _zoom_and_whiten(window)
	_peep.open(vignette)
	await _fade_in()
	if not _peep.is_dismiss_requested():
		await _peep.dismiss_requested

	await _fade_out()
	_peep.close()
	_reset_camera()
	_set_back_pose(false)
	_set_prompt_hidden(false)
	await _fade_in()
	if _fade != null:
		_fade.color = original_fade_color
	_end_lock(player)
	_playing = false
	_seen_windows[window.name] = true
	if _seen_windows.size() >= 3:
		_start_finale()


## 三扇都看过：还没拿碎片就让鱼群引出木板；拿过了就直接离场。只跑一次。
func _start_finale() -> void:
	if _finale_started:
		return
	_finale_started = true
	if StoryFlagManager.has_flag(FLAG_BOX_FRAGMENT_TAKEN) or _fragment_reveal == null:
		_leave_memory()
		return
	_fragment_reveal.call(&"start")


## 画中画收下之后：记下碎片 → 下黑边一句 → 淡出离场。
func _on_fragment_collected(_player_node: Node) -> void:
	_begin_lock(_player, LEAVE_LOCK)
	# 木板就在木马花窗下面：收下后丽娘还站在窗的范围里，别让窗上的眼睛冒出来。
	_set_prompt_hidden(true)
	StoryFlagManager.set_flag(FLAG_BOX_FRAGMENT_TAKEN)
	MemoryManager.advance_memory(MEMORY_TRUNK_FRAGMENT)
	if _dialogue != null and _dialogue.has_method(&"show_subtitle") and taken_text_seconds > 0.0:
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
