class_name ShadowPlayCollageLevel
extends Interior02Level
## interior_02 十幕皮影戏的正式关卡脚本：在十幕舞台上叠「拼贴」摆放（2026-11-14 从
## `tests/shadow_play_collage/` 原型移植）。
##
## 全部沿用 Interior02Level：十幕配置、妈妈 / 爸爸皮影、字幕、黑幕换幕、终幕。
## 本脚本只在每幕 `_apply_stage()` 之后叠一层摆放阶段：
##   素材栏升起（玩家锁住）→ 拖零件 → 全部摆好收栏 → 解锁开演。
## 各幕摆什么（2026-11-11 与用户确认的第一版）：
##   1 鱼（自由摆，靠近会跳）+ 船（吸附到妈妈脚下，摆好后船照常载着她走）
##   2 云、左右两块山石（自由摆）
##   3 树、石头、桥、爸爸……全部自由摆；块数最多，台上映着每块原位的投影作提示，
##     靠近投影松手会对齐（`placement_hints.gd`，2026-12-24 用户要求）
##   4 只摆月洞门（吸附回原位）
##   5 只摆灰衣（拖到妈妈身上 → 换 mom2；怀孕版素材待美术）；从这一幕起不能往左，
##     爸爸走到妈妈右前方带着她
##   6–9 只摆这一幕新套上的那层窗（PSD 的「门框」层，吸附回原位）
##   10 无可摆放，直接开演
## 零件图和布景都由 `tools/split_shadow_play_psd.py` 从美术的分层 PSD 导出到
## `assets/art/backgrounds/drama/acts/`（2026-12-23 换成重绘版）。
##
## 幕后（2026-11-12 确认）：
##   第 2–4 幕开演后右上角纸折起一角，点了翻到背面——只看得到妈妈的两只手
##   在轻轻摇（固定动画）；左上角折角再点翻回台前。
##   第 5 幕起第一次往左走满一秒：慢慢黑幕 → 亮起时已在幕后 → 三帧定格，爸爸的手
##   由远到近按在妈妈手上，妈妈的手不动了 →
##   幕后幕布上浮出爸爸的话“戏文里，没有回头这一折。” → 停三秒，黑幕渐变回到台前。
##   此后台前再没有折角，不能再回幕后。

const PLACEMENT_LOCK: StringName = &"collage_placement"
## 爸爸说的话：定格演完直接出现在幕后的幕布上（引号 = 是爸爸说的）。
const BACKTRACK_LINE: String = "“戏文里，没有回头这一折。”"
## 从第几幕（0 起）开始不能往左。
const NO_BACKTRACK_FROM: int = 4
const TRAY_HEIGHT: float = 230.0
const TRAY_THUMB: float = 190.0
## 皮影在书页摆放格里占多满（留点边给纸相角）。
const TRAY_SLOT_FILL: float = 0.92
const FISH_PREFIX: String = "a1_fish"
## 第一幕布景里固定的小鱼（清单里的图名），妈妈靠近时也翻动。
const FIXED_FISH: String = "small_fish"
## 第五幕换装前的红衣缩到和灰衣一样高（PSD 里第五幕的人比第四幕小一点）。
const RED_DRESS_SCALE: float = 0.92
const BACKSTAGE_LOCK: StringName = &"collage_backstage"
## 幕后层：在字幕 / 提示之上，在换幕黑幕（ScreenFade 95）之下。
const BACKSTAGE_LAYER: int = 35
const BGM_BUS: StringName = &"ShadowPlayBgm"
const OPEN_CUTOFF_HZ: float = 20500.0
## 第一幕操作教学：在字幕（30）之上、幕后层之下。
const LESSON_LAYER: int = 32
const FirstActLesson := preload("res://scripts/ui/shadow_play/first_act_lesson.gd")
const PlacementHints := preload("res://scripts/ui/shadow_play/placement_hints.gd")
## 从第几幕（0 起）开始台前有折角可以翻到幕后（第一幕没有）。
const PEEK_FROM: int = 1

enum Backstage { FRONT, FLIPPING, BACK, CUTSCENE }

## 每幕（0 起）：free = 自由摆放的零件；boat / gate / dress 各一块吸附零件；
## window = 清单里本幕的 frame（门框）当"窗"；hints = 自由零件的原位上映出投影。
const ACT_PIECES: Dictionary = {
	0: {"free": [&"a1_fish_1", &"a1_fish_2"], "boat": &"a1_boat"},
	1: {"free": [&"a2_cloud", &"a2_rock_left", &"a2_rock_right"]},
	2: {"free": [&"a3_tree", &"a3_rock_small", &"a3_bridge_far", &"a3_dad", &"a3_rock_tall",
		&"a3_bridge_near", &"a3_rocks_left", &"a3_arch", &"a3_rocks_right"], "hints": true},
	3: {"gate": &"a4_gate"},
	4: {"dress": &"a5_dress"},
	5: {"window": true},
	6: {"window": true},
	7: {"window": true},
	8: {"window": true},
}

## 第一幕开场的拖动 / 移动教学。
@export var first_act_lesson_enabled: bool = true
## 进皮影戏、戏台亮起后多久才出教学提示（秒）。
@export_range(0.0, 10.0, 0.1, "suffix:s") var first_act_lesson_delay: float = 2.0
@export_range(0.0, 2.0, 0.05) var board_timing_scale: float = 1.0
## 落点投影平时有多浓（拿起对应皮影时会自己亮起来）；离投影多近松手会对齐（画布像素）。
@export_range(0.0, 0.6, 0.01) var place_hint_alpha: float = 0.2
@export_range(0.0, 300.0, 5.0) var place_hint_snap_radius: float = 110.0
## 妈妈离鱼多近（世界像素）鱼开始跳。
@export var fish_wake_distance: float = 230.0
@export var fish_hop_height: float = 90.0
## 固定小鱼：多近开始翻动（世界像素；比妈妈的出场距离略远，开演就会翻）、
## 动作幅度是大鱼的几倍。
@export var fixed_fish_wake_distance: float = 330.0
@export_range(0.1, 1.0, 0.05) var fixed_fish_hop_ratio: float = 0.65
@export var fish_hop_duration: float = 0.55
## 妈妈换上灰衣后，爸爸从她身后摇晃着走到前面用多久（乘 board_timing_scale）。
## 1.4 秒约等于妈妈平时走路的速度。
@export var dad_overtake_duration: float = 1.4
## 开演时字幕淡入的时长。
@export_range(0.0, 3.0, 0.05) var caption_fade_duration: float = 0.6
## 幕后相关所有时长的倍率（测试设 0）。
@export_range(0.0, 3.0, 0.05) var backstage_timing_scale: float = 1.0
@export var flip_duration: float = 0.5
## 第五幕起按左的过场：进幕后、回台前的渐黑 / 渐亮各多久（慢）。
@export var cutscene_fade_duration: float = 1.4
## 亮起后先看妈妈的手摇一会儿，爸爸的手才出现。
@export var cutscene_lead_in: float = 1.2
## 定格每帧停多久。
@export var dad_frame_hold: float = 0.8
## 爸爸那句话淡入多久、整段演完后停多久黑幕回到台前。
@export var line_fade_duration: float = 1.0
@export var cutscene_return_delay: float = 3.0
## 去幕后时背景音乐变远变闷、回台前恢复清楚各用多久（秒）。
@export var bgm_muffle_fade: float = 0.8
@export var bgm_clear_fade: float = 1.0
## 幕后听到的音乐：只留多少赫兹以下（越小越闷）、比台前小几分贝、回声多少。
@export_range(200.0, 4000.0, 50.0) var backstage_cutoff_hz: float = 600.0
@export_range(0.0, 30.0, 0.5) var backstage_volume_drop_db: float = 9.0
@export_range(0.0, 1.0, 0.05) var backstage_reverb: float = 0.3
## 全部皮影摆上台后书淡出 / 有皮影拖回时淡入的时长（乘 board_timing_scale）。
@export var book_fade_duration: float = 0.4

var _book: BookTray = null
## 素材栏里的皮影，按书上摆放格的顺序。
var _book_pieces: Array[CollagePiece] = []
var _start_seal: StartSeal = null
var _book_tween: Tween = null
var _board: CollageBoard = null
## 本幕的落点投影；没有提示的幕为 null。
var _hints: PlacementHints = null
var _hint_shown: bool = false
## 第六至九幕摆窗前垫着的上一幕门框。
var _previous_frame: Sprite2D = null
var _ratchet: RatchetWall = null
var _fish_tweens: Dictionary = {}
var _fixed_fish: Sprite2D = null
var _fixed_fish_tween: Tween = null
var _caption_tween: Tween = null
var _playing: bool = false
var _backstage: ShadowBackstage = null
var _corner: PaperCorner = null
var _blackout: ColorRect = null
var _backstage_state: Backstage = Backstage.FRONT
var _bgm: LevelBgm = null
var _bgm_tween: Tween = null
var _lowpass: AudioEffectLowPassFilter = null
var _reverb: AudioEffectReverb = null
var _muffle: float = 0.0
## 第五幕起的幕后定格只演一次。
var _cutscene_done: bool = false
## 爸爸的站位：0 = 妈妈左后方，1 = 右前方。
var _dad_lead: float = 0.0
var _dad_lead_tween: Tween = null
## 不跟着妈妈往回走（不能回头的幕，到过场黑幕为止）、他站住的位置。
var _dad_stays: bool = false
var _dad_stay_x: float = -INF


func _ready() -> void:
	_ratchet = get_node_or_null(^"RatchetWall") as RatchetWall
	if _ratchet != null:
		_ratchet.backtrack_attempted.connect(_on_backtrack_attempted)
	_build_backstage()
	_bgm = get_node_or_null(^"Bgm") as LevelBgm
	_setup_bgm_bus()
	super._ready()
	if first_act_lesson_enabled and _current_stage == 0:
		_build_lesson()


## 第一幕教拖动和左右移动；学会或离开第一幕后它自己消失。
func _build_lesson() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "LessonLayer"
	layer.layer = LESSON_LAYER
	add_child(layer)
	var lesson: FirstActLesson = FirstActLesson.new()
	lesson.name = "Lesson"
	layer.add_child(lesson)
	lesson.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lesson.appear_delay = first_act_lesson_delay
	lesson.setup(self)


func _process(delta: float) -> void:
	super._process(delta)
	_update_fish()
	_hold_dad_facing()
	_clip_mom_rods()
	_sync_book_slots()


# --- 测试 / 调试用公共查询 ------------------------------------------------------

func get_board() -> CollageBoard:
	return _board


func get_placement_hints() -> PlacementHints:
	return _hints


func is_playing() -> bool:
	return _playing


func is_hint_shown() -> bool:
	return _hint_shown


func get_backstage() -> ShadowBackstage:
	return _backstage


func get_paper_corner() -> PaperCorner:
	return _corner


func get_backstage_state() -> Backstage:
	return _backstage_state


## 和鼠标点折角走同一条路（测试用）。
func press_paper_corner() -> void:
	_on_corner_pressed()


func get_hopping_fish() -> Array:
	var out: Array = []
	for piece: CollagePiece in _fish_tweens.keys():
		var tween: Tween = _fish_tweens[piece] as Tween
		if tween != null and tween.is_valid():
			out.append(piece.piece_id)
	return out


# --- Interior02Level 钩子 -------------------------------------------------------

func _apply_stage(index: int) -> void:
	super._apply_stage(index)
	_apply_base_overrides(index)
	_setup_fixed_fish()
	if _ratchet != null:
		_ratchet.armed = index >= NO_BACKTRACK_FROM
	_set_dad_leading(index > NO_BACKTRACK_FROM)
	_dad_stays = index >= NO_BACKTRACK_FROM and not _cutscene_done
	_start_placement(index)


func _clear_stage_visuals() -> void:
	_playing = false
	_book = null
	_previous_frame = null
	_fixed_fish = null
	_book_pieces.clear()
	_start_seal = null
	_hints = null
	_stop_all_fish()
	if _board != null:
		_board.queue_free()
		_board = null
	_update_corner()
	super._clear_stage_visuals()


# --- 摆放阶段 ---------------------------------------------------------------------

func _start_placement(index: int) -> void:
	var player: Player = _player as Player
	_playing = false
	_board = _build_board(index)
	if player != null:
		player.lock_input(PLACEMENT_LOCK)
	# 字幕等开演（玩家能走）时再出现，摆放阶段先藏起来。
	if _caption != null:
		_caption.visible = false
	print("[SHADOW_COLLAGE] act %d placement start" % (index + 1))
	_board.begin_placement()


func _on_placement_finished(_placements: Dictionary) -> void:
	var player: Player = _player as Player
	if player != null:
		player.unlock_input(PLACEMENT_LOCK)
		if _ratchet != null:
			_ratchet.reset_progress()
	_playing = true
	_reveal_caption()
	_update_corner()
	print("[SHADOW_COLLAGE] act %d placement done -> play" % (_current_stage + 1))


func _reveal_caption() -> void:
	if _caption == null or _caption.text.is_empty():
		return
	if _caption_tween != null and _caption_tween.is_valid():
		_caption_tween.kill()
	_caption.visible = true
	_caption.modulate.a = 0.0
	_caption_tween = create_tween()
	_caption_tween.tween_property(_caption, "modulate:a", 1.0, caption_fade_duration)


func _on_piece_placed(piece: CollagePiece, _slot: CollageSlot) -> void:
	var data: Dictionary = ShadowPlayConfig.get_stage(_current_stage)
	var spec: Dictionary = ACT_PIECES.get(_current_stage, {})
	if piece.piece_id == spec.get("boat", &""):
		piece.visible = false
		_apply_boat(data)
	elif piece.piece_id == spec.get("dress", &""):
		piece.visible = false
		_apply_player_art(data)
		_set_dad_leading(true, dad_overtake_duration * board_timing_scale)
	elif piece.piece_id == &"window" and _previous_frame != null:
		# 套上本幕的门框，上一幕的门框就收走。
		_previous_frame.visible = false


func _build_board(index: int) -> CollageBoard:
	var board: CollageBoard = CollageBoard.new()
	board.name = "CollageBoard"
	var canvas: Vector2 = ShadowPlayConfig.CANVAS_SIZE
	board.tray_shown_position = Vector2(0.0, canvas.y - TRAY_HEIGHT)
	board.tray_hidden_position = Vector2(0.0, canvas.y + TRAY_HEIGHT + 120.0)
	board.free_area = Rect2(Vector2.ZERO, Vector2(canvas.x, canvas.y - TRAY_HEIGHT))
	board.tray_slide_duration *= board_timing_scale
	board.snap_duration *= board_timing_scale
	board.finish_delay *= board_timing_scale
	_stage_visual.add_child(board)

	var tray: Node2D = Node2D.new()
	tray.name = "Tray"
	tray.z_index = 60
	board.add_child(tray)
	# 素材栏 = 一本摊开的线装书，皮影夹在书页上（浅色纸底：素材半透明，深底会发闷）。
	var book: BookTray = BookTray.new()
	book.name = "Book"
	tray.add_child(book)

	var spec: Dictionary = ACT_PIECES.get(index, {})
	var tray_pieces: Array[CollagePiece] = []
	for piece_id: StringName in spec.get("free", []):
		var piece: CollagePiece = _make_piece(piece_id)
		if piece != null:
			piece.free_place = true
			if bool(spec.get("hints", false)):
				piece.home_spot = piece.position
				piece.home_spot_radius = place_hint_snap_radius
			tray_pieces.append(piece)
	if spec.has("boat"):
		tray_pieces.append(_make_snap_piece(board, spec["boat"], _boat_slot_position(), 260.0))
	if spec.has("gate"):
		var gate: CollagePiece = _make_piece(spec["gate"])
		tray_pieces.append(_make_snap_piece(board, spec["gate"], gate.position, 320.0, gate))
	if spec.has("dress"):
		# 衣服要和穿上后的妈妈一样大（零件在画布坐标里，已乘过 _art_scale）。
		var dress: CollagePiece = _make_piece(spec["dress"])
		if dress != null:
			var k: float = float(ShadowPlayConfig.get_stage(index).get("player_scale", 1.0))
			(dress.get_node(^"Sprite") as Sprite2D).scale = Vector2.ONE * k
			_fit_piece(dress, dress.hit_size * k)
		tray_pieces.append(_make_snap_piece(board, spec["dress"], _mom_slot_position(), 200.0, dress))
	if bool(spec.get("window", false)):
		var window: CollagePiece = _make_window_piece(index)
		if window != null:
			tray_pieces.append(_make_snap_piece(board, &"window", window.position, 380.0, window))

	var present: Array[CollagePiece] = []
	for piece: CollagePiece in tray_pieces:
		if piece != null:
			present.append(piece)
	if bool(spec.get("hints", false)):
		_hints = PlacementHints.new()
		_hints.name = "PlacementHints"
		_hints.idle_alpha = place_hint_alpha
		board.add_child(_hints)
		_hints.setup(board, tray, present)
	_book = book
	_book_pieces = present
	book.setup(canvas.x, present.size())
	board.tray_cover = book.get_cover_rect()
	var slots: Array[Vector2] = book.get_slot_positions()
	var slot_size: Vector2 = book.get_slot_size()
	for i: int in present.size():
		var piece: CollagePiece = present[i]
		tray.add_child(piece)
		piece.position = slots[i]
		var fit: Vector2 = slot_size / piece.hit_size.max(Vector2.ONE)
		piece.tray_scale = minf(1.0, minf(fit.x, fit.y) * TRAY_SLOT_FILL)
	# 纸相角压在皮影上面才像"夹住"；零件拖走后相角留在书页上。
	var corners: Node2D = book.make_corner_overlay()
	corners.z_index = board.tray_piece_z + 1
	tray.add_child(corners)
	# 多于一块：全摆上台后不自动开演，书中缝上盖一方"开演"印，点了才开演；
	# 之前自由摆的皮影还能挪。只有一块：摆上就开演。
	board.require_confirm = present.size() > 1
	_start_seal = StartSeal.new()
	_start_seal.name = "StartSeal"
	_start_seal.position = Vector2(canvas.x * 0.5, book.book_top + book.book_height * 0.5) - StartSeal.SIZE * 0.5
	_start_seal.z_index = board.tray_piece_z + 2
	tray.add_child(_start_seal)
	_start_seal.pressed.connect(press_start_seal)
	board.ready_changed.connect(_on_board_ready_changed)
	board.placement_finished.connect(_on_placement_finished)
	board.piece_placed.connect(_on_piece_placed)
	return board


## 第一幕开场：船先不出现，等玩家把船零件摆到脚下。
## 第五幕开场：妈妈还穿红衣（mom1），等灰衣摆上身再换 mom2。
## 第六至九幕：先垫着上一幕的门框，本幕的门框作为"窗"零件。
## （要玩家摆的布景本来就不在清单的 layers 里，不用再挖空底图。）
func _apply_base_overrides(index: int) -> void:
	var spec: Dictionary = ACT_PIECES.get(index, {})
	if spec.has("boat") and _boat_sprite != null:
		_boat_sprite.visible = false
	if spec.has("dress"):
		var red: Dictionary = ShadowPlayConfig.get_stage(index).duplicate()
		red["player_texture"] = ShadowPlayConfig.MOM1_PATH
		red["player_anchor"] = ShadowPlayConfig.MOM1_ANCHOR
		red["player_scale"] = RED_DRESS_SCALE
		_apply_player_art(red)
	var act_art: Dictionary = _get_act_art(index)
	if bool(spec.get("window", false)):
		_previous_frame = _add_scenery(_get_act_art(index - 1).get("frame", {}))
	elif act_art.has("frame"):
		_add_scenery(act_art["frame"])


# --- 妈妈身下的皮影操纵杆 ---------------------------------------------------------------

## 每套妈妈素材上杆子的挂点（裁好的单张人物图里的像素坐标）：
## 一根在颈后撑身子，两根在手上。
const MOM_ROD_POINTS: Dictionary = {
	ShadowPlayConfig.MOM1_PATH: [Vector2(76.0, 87.0), Vector2(138.0, 195.0), Vector2(12.0, 209.0)],
	ShadowPlayConfig.MOM2_PATH: [Vector2(94.5, 75.5), Vector2(145.0, 274.0), Vector2(14.0, 237.0)],
	ShadowPlayConfig.MOM2_SMALL_PATH: [Vector2(69.5, 55.5), Vector2(106.5, 201.0), Vector2(10.0, 174.0)],
}
## 杆子往下伸到素材坐标的这个 y（远低于画面底边，看起来是从台下伸上来的）。
const ROD_BOTTOM_Y: float = 1260.0
const ROD_COLOR: Color = Color(0.13, 0.09, 0.06, 0.92)
## 杆子在世界里的粗细（像素，不随人物缩放变细）。
const ROD_WORLD_WIDTH: float = 3.0


func _apply_player_art(data: Dictionary) -> void:
	super._apply_player_art(data)
	_update_mom_rods(String(data.get("player_texture", "")))


## 杆子挂在妈妈贴图下面（show_behind_parent），跟着她翻面、摆动。
func _update_mom_rods(texture_path: String) -> void:
	var sprite: Sprite2D = _puppet_actor.get_node_or_null(^"Sprite") as Sprite2D if _puppet_actor != null else null
	if sprite == null:
		return
	var old: Node = sprite.get_node_or_null(^"Rods")
	if old != null:
		sprite.remove_child(old)
		old.queue_free()
	var points: Array = MOM_ROD_POINTS.get(texture_path, [])
	if points.is_empty() or _current_stage == ShadowPlayConfig.get_stage_count() - 1:
		return # 终幕妈妈不带杆子
	var rods: Node2D = Node2D.new()
	rods.name = "Rods"
	rods.show_behind_parent = true
	sprite.add_child(rods)
	var width: float = ROD_WORLD_WIDTH / maxf(sprite.scale.x, 0.01)
	for i: int in points.size():
		var top: Vector2 = points[i]
		# 颈后那根往身后斜，两根手杆略微外撇，底端都在台下。
		var lean: float = -110.0 if i == 0 else (40.0 if top.x > points[0].x else -60.0)
		var line: Line2D = Line2D.new()
		line.name = "Rod%d" % i
		line.width = width
		line.default_color = ROD_COLOR
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.points = PackedVector2Array([top, Vector2(top.x + lean, ROD_BOTTOM_Y)])
		line.set_meta(&"lean_per_y", lean / (ROD_BOTTOM_Y - top.y))
		rods.add_child(line)
	_clip_mom_rods()


## 杆子底端截在戏台画布的下边缘，不伸进画面外的黑边。妈妈会上下摆动，所以每帧算。
func _clip_mom_rods() -> void:
	var sprite: Sprite2D = _puppet_actor.get_node_or_null(^"Sprite") as Sprite2D if _puppet_actor != null else null
	var rods: Node = sprite.get_node_or_null(^"Rods") if sprite != null else null
	if rods == null or _stage_visual == null:
		return
	var bottom: Vector2 = _stage_visual.to_global(Vector2(0.0, ShadowPlayConfig.CANVAS_SIZE.y))
	for child: Node in rods.get_children():
		var line: Line2D = child as Line2D
		if line == null or line.get_point_count() < 2:
			continue
		var top: Vector2 = line.get_point_position(0)
		var top_global: Vector2 = sprite.to_global(top)
		var end_y: float = sprite.to_local(Vector2(top_global.x, bottom.y)).y
		var k: float = float(line.get_meta(&"lean_per_y", 0.0))
		line.set_point_position(1, Vector2(top.x + k * (end_y - top.y), end_y))


func get_mom_rod_count() -> int:
	var sprite: Sprite2D = _puppet_actor.get_node_or_null(^"Sprite") as Sprite2D if _puppet_actor != null else null
	var rods: Node = sprite.get_node_or_null(^"Rods") if sprite != null else null
	return rods.get_child_count() if rods != null else 0


# --- 零件构建 ---------------------------------------------------------------------

## 用清单里的裁图建一块零件：原点在裁剪框中心，position = 它在画布上的原位。
func _make_piece(piece_id: StringName) -> CollagePiece:
	var info: Dictionary = _manifest.get("pieces", {}).get(String(piece_id), {})
	if info.is_empty():
		push_error("ShadowPlayCollageLevel: 清单里没有零件 %s" % piece_id)
		return null
	return _make_piece_from(piece_id, info)


func _make_piece_from(piece_id: StringName, info: Dictionary) -> CollagePiece:
	var rect: Rect2 = entry_rect(info)
	var piece: CollagePiece = CollagePiece.new()
	piece.name = String(piece_id)
	piece.piece_id = piece_id
	piece.position = rect.get_center()
	# 和同一幕的固定布景用同一套前后：Middle / Front 的 z + 它在 PSD 里的层序。
	var layer: Node2D = _middle if String(info.get("plane", "")) == "middle" else _front
	piece.z_index = layer.z_index + int(info.get("order", 0))
	var sprite: Sprite2D = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.texture = _load_texture(String(info["path"]))
	piece.add_child(sprite)
	_fit_piece(piece, rect.size)
	return piece


## 第六至九幕的"窗"：本幕的门框层。
func _make_window_piece(index: int) -> CollagePiece:
	var info: Dictionary = _get_act_art(index).get("frame", {})
	if info.is_empty():
		push_error("ShadowPlayCollageLevel: 清单里第 %d 幕没有门框" % (index + 1))
		return null
	return _make_piece_from(&"window", info)


## 吸附零件：落点在 `slot_pos`（画布坐标），只收这一块。
func _make_snap_piece(board: CollageBoard, piece_id: StringName, slot_pos: Vector2,
		radius: float, existing: CollagePiece = null) -> CollagePiece:
	var piece: CollagePiece = existing if existing != null else _make_piece(piece_id)
	if piece == null:
		return null
	var slot: CollageSlot = CollageSlot.new()
	slot.name = "Slot_%s" % piece_id
	slot.slot_id = StringName("slot_%s" % piece_id)
	slot.accepts = [piece.piece_id]
	slot.snap_radius = radius
	slot.position = slot_pos
	board.add_child(slot)
	return piece


func _fit_piece(piece: CollagePiece, size: Vector2) -> void:
	piece.hit_size = size
	piece.tray_scale = minf(1.0, TRAY_THUMB / maxf(size.x, size.y))


## 船零件的落点 = 船在妈妈脚下显示时的位置（换算到画布坐标）。
func _boat_slot_position() -> Vector2:
	var info: Dictionary = _manifest.get("pieces", {}).get("a1_boat", {})
	if info.is_empty() or _boat_sprite == null:
		return Vector2.ZERO
	return _stage_visual.to_local(_boat_sprite.to_global(entry_rect(info).size * 0.5))


func _on_board_ready_changed(ready: bool) -> void:
	if _start_seal == null:
		return
	# 全摆上台：书淡出、只留"开演"印，书不再回来（皮影也不能再收回书里，
	# 开演前只能在台上挪）。拖动中印照样留着。
	if not ready:
		return
	if _board != null and not _board.is_tray_closed():
		_board.close_tray()
		_fade_book(false)
	if not _start_seal.visible:
		_start_seal.appear()


func _fade_book(show: bool) -> void:
	if _board == null:
		return
	if _book_tween != null and _book_tween.is_valid():
		_book_tween.kill()
	var targets: Array[CanvasItem] = []
	for path: NodePath in [^"Tray/Book", ^"Tray/Corners"]:
		var item: CanvasItem = _board.get_node_or_null(path) as CanvasItem
		if item != null:
			targets.append(item)
	var duration: float = book_fade_duration * board_timing_scale
	for item: CanvasItem in targets:
		if show:
			item.visible = true
		if duration <= 0.0:
			item.modulate.a = 1.0 if show else 0.0
			item.visible = show
	if duration <= 0.0 or targets.is_empty():
		return
	_book_tween = create_tween().set_parallel(true)
	for item: CanvasItem in targets:
		_book_tween.tween_property(item, "modulate:a", 1.0 if show else 0.0, duration)
	if not show:
		_book_tween.chain().tween_callback(func() -> void:
			for item: CanvasItem in targets:
				if is_instance_valid(item):
					item.visible = false)


func is_book_shown() -> bool:
	var book: CanvasItem = _board.get_node_or_null(^"Tray/Book") as CanvasItem if _board != null else null
	return book != null and book.visible


## 点"开演"印（测试也走这里）。返回是否真的开演了。
func press_start_seal() -> bool:
	if _board == null or not _board.confirm_placement():
		return false
	if _start_seal != null:
		_start_seal.disappear()
	return true


func get_start_seal() -> StartSeal:
	return _start_seal


func get_book_tray() -> BookTray:
	return _book


## 皮影在书里 ↔ 这一格（投影 + 相角）显示；拿出书就整格不显示。
func _sync_book_slots() -> void:
	if _book == null or _board == null:
		return
	var tray: Node = _board.get_node_or_null(^"Tray")
	for i: int in _book_pieces.size():
		var piece: CollagePiece = _book_pieces[i]
		_book.set_slot_filled(i, is_instance_valid(piece) and piece.get_parent() == tray)


## 灰衣的落点 = 穿上后灰衣图在妈妈脚点上的位置（中心，画布坐标）。
func _mom_slot_position() -> Vector2:
	var sprite: Sprite2D = _puppet_actor.get_node_or_null(^"Sprite") as Sprite2D if _puppet_actor != null else null
	if sprite == null:
		return Vector2.ZERO
	var foot: Vector2 = _stage_visual.to_local(sprite.to_global(ShadowPlayConfig.MOM1_ANCHOR))
	var info: Dictionary = _manifest.get("pieces", {}).get("a5_dress", {})
	return foot + entry_rect(info).size * 0.5 - ShadowPlayConfig.MOM2_ANCHOR


# --- 鱼：妈妈走近就跳 -------------------------------------------------------------

func _update_fish() -> void:
	if _board == null or not _playing:
		return
	var player_x: float = (_player as Node2D).global_position.x
	for piece: CollagePiece in _board.get_pieces():
		if not String(piece.piece_id).begins_with(FISH_PREFIX) or not piece.is_placed():
			continue
		var near: bool = absf(piece.global_position.x - player_x) <= fish_wake_distance
		var tween: Tween = _fish_tweens.get(piece, null) as Tween
		var hopping: bool = tween != null and tween.is_valid()
		if near and not hopping:
			_fish_tweens[piece] = _start_hop(piece)
		elif not near and hopping:
			tween.kill()
			_fish_tweens.erase(piece)
			_settle(piece)


	if _fixed_fish != null and not is_fixed_fish_hopping() \
			and absf(_fixed_fish.global_position.x - player_x) <= fixed_fish_wake_distance:
		# 一次只翻一轮：妈妈走远时把这一轮翻完再停，不会突然弹回原位。
		_fixed_fish_tween = _start_hop(_fixed_fish, fixed_fish_hop_ratio, false)


func is_fixed_fish_hopping() -> bool:
	return _fixed_fish_tween != null and _fixed_fish_tween.is_valid()


## 布景图默认以左上角为原点；小鱼要绕自己的中心翻，把原点挪到中心（画面位置不变）。
func _setup_fixed_fish() -> void:
	_fixed_fish = _middle.get_node_or_null(NodePath(FIXED_FISH)) as Sprite2D if _middle != null else null
	if _fixed_fish != null:
		_fixed_fish.position += _fixed_fish.texture.get_size() * 0.5
		_fixed_fish.centered = true


## 一跳一落一翻身：鱼在原位附近来回跃出水面。looped = 一直循环，否则只来一轮。
func _start_hop(piece: Node2D, ratio: float = 1.0, looped: bool = true) -> Tween:
	var base: Vector2 = piece.position
	piece.set_meta(&"hop_base", base)
	var half: float = fish_hop_duration * 0.5
	var tween: Tween = piece.create_tween()
	if looped:
		tween.set_loops()
	var height: float = fish_hop_height * ratio
	var side: float = 50.0 * ratio
	tween.tween_property(piece, "position", base + Vector2(-side, -height), half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(piece, "rotation", deg_to_rad(-18.0), half)
	tween.tween_property(piece, "position", base, half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(piece, "rotation", deg_to_rad(12.0), half)
	tween.tween_property(piece, "scale:x", -1.0, 0.12)
	tween.tween_property(piece, "position", base + Vector2(side, -height * 0.75), half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(piece, "rotation", deg_to_rad(18.0), half)
	tween.tween_property(piece, "position", base, half) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(piece, "rotation", deg_to_rad(-12.0), half)
	tween.tween_property(piece, "scale:x", 1.0, 0.12)
	if not looped:
		tween.parallel().tween_property(piece, "rotation", 0.0, 0.12)
	return tween


func _settle(piece: CollagePiece) -> void:
	piece.position = piece.get_meta(&"hop_base", piece.position)
	piece.rotation = 0.0
	piece.scale = Vector2.ONE


func _stop_all_fish() -> void:
	for piece: CollagePiece in _fish_tweens.keys():
		var tween: Tween = _fish_tweens[piece] as Tween
		if tween != null and tween.is_valid():
			tween.kill()
	_fish_tweens.clear()


# --- 不能回头 -----------------------------------------------------------------------

## 妈妈换上灰衣之后，爸爸从她左后方走到右前方：从她带着他变成他带着她
## （之后有爸爸的幕都这样）。
func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	var player: Node2D = _player as Node2D
	if player == null or _dad_pivot == null or not _dad_pivot.visible:
		return
	var x: float = player.global_position.x + lerpf(-_dad_distance, _dad_distance, _dad_lead)
	# 过场前妈妈往回走时他站在原地；她走回来、追上原来的间距后再一起往前。
	var held: bool = _dad_stays and x < _dad_stay_x
	if held:
		x = _dad_stay_x
	_dad_stay_x = x
	_dad_actor.standing = held
	_dad_pivot.global_position.x = x


func _set_dad_leading(leading: bool, duration: float = 0.0) -> void:
	if _dad_lead_tween != null and _dad_lead_tween.is_valid():
		_dad_lead_tween.kill()
	if _dad_actor != null:
		_dad_actor.walking = duration > 0.0
	var target: float = 1.0 if leading else 0.0
	if duration <= 0.0:
		_dad_lead = target
		_dad_stay_x = -INF # 直接换位，不受"站在原地"限制
		return
	_dad_lead_tween = create_tween()
	_dad_lead_tween.tween_property(self, "_dad_lead", target, duration)
	_dad_lead_tween.tween_callback(func() -> void: _dad_actor.walking = false)


func is_dad_leading() -> bool:
	var player: Node2D = _player as Node2D
	return _dad_pivot != null and player != null and _dad_pivot.global_position.x > player.global_position.x


## 爸爸永远朝右：他的皮影本来跟着玩家的 direction_changed 翻面，这里每帧压回来
## （渲染前生效，不会闪一下）。左右转身的只有妈妈。
func _hold_dad_facing() -> void:
	if _dad_actor != null:
		_dad_actor.scale.x = 1.0


## 第五幕起第一次往左走满一秒：进幕后演定格，爸爸那句话出现在幕后的幕布上。
func _on_backtrack_attempted(_count: int) -> void:
	if _cutscene_done or _backstage_state != Backstage.FRONT:
		return
	_cutscene_done = true
	_play_hand_cutscene()


# --- 幕后：妈妈的手 / 爸爸的手 ---------------------------------------------------------

func _build_backstage() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "BackstageLayer"
	layer.layer = BACKSTAGE_LAYER
	add_child(layer)
	_backstage = ShadowBackstage.new()
	_backstage.name = "Backstage"
	layer.add_child(_backstage)
	_corner = PaperCorner.new()
	_corner.name = "PaperCorner"
	_corner.visible = false
	layer.add_child(_corner)
	_corner.pressed.connect(_on_corner_pressed)
	_blackout = ColorRect.new()
	_blackout.name = "Blackout"
	_blackout.color = Color.BLACK
	_blackout.modulate.a = 0.0
	_blackout.visible = false
	_blackout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blackout.size = get_viewport().get_visible_rect().size
	layer.add_child(_blackout)


## 折角什么时候在：自己翻到背面时一直在（用来翻回去；定格演出自动翻回，没有）；台前只在第 1–4 幕开演后、
## 玩家没被别的东西锁住时。
func _update_corner() -> void:
	if _corner == null:
		return
	match _backstage_state:
		Backstage.BACK:
			_corner.left_side = true
			_corner.hint_text = "翻回台前"
			_corner.visible = true
		Backstage.FRONT:
			_corner.left_side = false
			_corner.hint_text = "翻到幕后"
			_corner.visible = _can_peek()
		_:
			_corner.visible = false


## 只有第 2–4 幕开演后可以翻。第五幕起台前不再有折角（爸爸的手那段定格演完
## 后也不能再回幕后）；终幕（没有出口、妈妈被锁住）同样不给翻。
func _can_peek() -> bool:
	if not _playing or _current_stage < PEEK_FROM:
		return false
	if not bool(ShadowPlayConfig.get_stage(_current_stage).get("has_exit", true)):
		return false
	return _current_stage < NO_BACKTRACK_FROM


func _on_corner_pressed() -> void:
	match _backstage_state:
		Backstage.FRONT:
			var player: Player = _player as Player
			if _can_peek() and (player == null or not player.is_input_locked()):
				_flip_to_back()
		Backstage.BACK:
			_flip_to_front()


func _flip_to_back() -> void:
	_backstage_state = Backstage.FLIPPING
	_update_corner()
	_lock_backstage(true)
	_muffle_bgm(true)
	_backstage.reset()
	_backstage.start_sway()
	print("[SHADOW_COLLAGE] flip -> backstage")
	await _backstage.open_flip(flip_duration * backstage_timing_scale)
	_backstage_state = Backstage.BACK
	_update_corner()


func _flip_to_front() -> void:
	_backstage_state = Backstage.FLIPPING
	_update_corner()
	await _backstage.close_flip(flip_duration * backstage_timing_scale)
	_backstage.reset()
	_backstage_state = Backstage.FRONT
	_lock_backstage(false)
	_muffle_bgm(false)
	_update_corner()
	print("[SHADOW_COLLAGE] flip -> front")


## 慢慢黑 → 亮起已在幕后（妈妈的手在摇）→ 三帧定格爸爸的手按上来 →
## 妈妈的手停住 → 幕布上浮出爸爸那句话 → 停三秒，黑幕渐变回到台前。
func _play_hand_cutscene() -> void:
	_backstage_state = Backstage.CUTSCENE
	_update_corner()
	_lock_backstage(true)
	_muffle_bgm(true)
	print("[SHADOW_COLLAGE] backtrack -> hand cutscene")
	var k: float = backstage_timing_scale
	await _fade_blackout(1.0, cutscene_fade_duration * k)
	# 全黑时让爸爸回到妈妈身前，回台前时两人又在一起。
	_dad_stays = false
	_backstage.reset()
	_backstage.start_sway()
	_backstage.set_open(true)
	await _fade_blackout(0.0, cutscene_fade_duration * k)
	await _wait(cutscene_lead_in * k)
	await _backstage.play_dad_frames(dad_frame_hold * k)
	_hint_shown = true
	await _backstage.show_line(BACKTRACK_LINE, line_fade_duration * k)
	print("[SHADOW_COLLAGE] hand cutscene done")
	await _wait(cutscene_return_delay * k)
	# 和进来时一样用黑幕：全黑时撤掉幕后，再慢慢亮回台前。
	await _fade_blackout(1.0, cutscene_fade_duration * k)
	_backstage.set_open(false)
	_backstage.reset()
	_muffle_bgm(false)
	await _fade_blackout(0.0, cutscene_fade_duration * k)
	_backstage_state = Backstage.FRONT
	_lock_backstage(false)
	_update_corner()
	print("[SHADOW_COLLAGE] hand cutscene -> front")


func _fade_blackout(alpha: float, duration: float) -> void:
	_blackout.visible = true
	if duration <= 0.0:
		_blackout.modulate.a = alpha
	else:
		var tween: Tween = create_tween()
		tween.tween_property(_blackout, "modulate:a", alpha, duration) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tween.finished
	_blackout.visible = alpha > 0.0


func _wait(seconds: float) -> void:
	if seconds > 0.0:
		# 开着暂停菜单时不计时，免得在菜单后面自己翻回去。
		await get_tree().create_timer(seconds, false).timeout
	else:
		await get_tree().process_frame


func _lock_backstage(locked: bool) -> void:
	var player: Player = _player as Player
	if player == null:
		return
	if locked:
		player.lock_input(BACKSTAGE_LOCK)
	else:
		player.unlock_input(BACKSTAGE_LOCK)


# --- 幕后时的背景音乐 -----------------------------------------------------------------

## 音乐走一条单独的总线（运行时建，不动项目的总线布局），上面挂低通 + 混响：
## 翻到幕后时滤掉高频、压低、带一点空旷的回声，听起来像隔着幕布从远处传来。
func _setup_bgm_bus() -> void:
	if _bgm == null:
		return
	var bus: int = AudioServer.get_bus_index(BGM_BUS)
	if bus < 0:
		bus = AudioServer.bus_count
		AudioServer.add_bus(bus)
		AudioServer.set_bus_name(bus, BGM_BUS)
		AudioServer.set_bus_send(bus, &"Master")
		AudioServer.add_bus_effect(bus, AudioEffectLowPassFilter.new())
		var reverb: AudioEffectReverb = AudioEffectReverb.new()
		reverb.room_size = 0.75
		reverb.damping = 0.8
		AudioServer.add_bus_effect(bus, reverb)
	_lowpass = AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter
	_reverb = AudioServer.get_bus_effect(bus, 1) as AudioEffectReverb
	_bgm.bus = BGM_BUS
	_set_muffle(0.0, false)


## 0 = 台前（原声），1 = 幕后（又远又闷）。音乐一直在放，不暂停。
func _set_muffle(amount: float, with_volume: bool = true) -> void:
	_muffle = amount
	var bus: int = AudioServer.get_bus_index(BGM_BUS)
	if bus < 0 or _lowpass == null or _reverb == null:
		return
	for effect: int in 2:
		AudioServer.set_bus_effect_enabled(bus, effect, amount > 0.0)
	# 频率按对数走，听感才均匀。
	_lowpass.cutoff_hz = OPEN_CUTOFF_HZ * pow(backstage_cutoff_hz / OPEN_CUTOFF_HZ, amount)
	_reverb.wet = backstage_reverb * amount
	_reverb.dry = 1.0 - 0.4 * amount
	if with_volume:
		_bgm.volume_db = _bgm.bgm_volume_db - backstage_volume_drop_db * amount


func _muffle_bgm(muffled: bool) -> void:
	if _bgm == null or not _bgm.playing:
		return
	_take_over_bgm_volume()
	var target: float = 1.0 if muffled else 0.0
	var seconds: float = (bgm_muffle_fade if muffled else bgm_clear_fade) * backstage_timing_scale
	if seconds <= 0.0:
		_set_muffle(target)
		return
	_bgm_tween = create_tween()
	_bgm_tween.tween_method(_set_muffle, _muffle, target, seconds)


## 进关时 LevelBgm 自己的渐入可能还没跑完，先停掉它，免得两个 Tween 抢音量。
func _take_over_bgm_volume() -> void:
	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
	if _bgm.is_fading():
		_bgm.call(&"_kill_tween")


func is_bgm_muffled() -> bool:
	return _muffle >= 1.0
