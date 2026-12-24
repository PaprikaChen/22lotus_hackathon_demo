extends Node2D
## 游廊追逐正式关（scenes/levels/hallway_chase.tscn）的接线冒烟测试。
##
## 只验证"关卡骨架接对了"：布局次序、地形起伏、相机边界、窗户触发、
## 击杀去重、开门收尾、黑幕全复位，以及陷阱 B（断桥渡河）的规则。机制本身的全量断言在 tests/chase_whitebox/，
## 这里不重复（基础系统不在正式关里测——tests/README.md）。
##
## headless 自动跑并退出（退出码 = 失败数）；开窗运行则直接加载关卡
## 当观察房用。瞬移玩家后等物理帧再查相位（Area 重叠要下一帧才算）。

const LEVEL_SCENE := "res://scenes/levels/hallway_chase.tscn"
const FLAG_GHOST_DEFEATED := &"hallway_chase.ghost_defeated"
const FLAG_ENTER_FADE := &"hallway_chase.enter_fade_pending"
const TEST_LOCK := &"test_hallway_chase"

var _level = null
var _body = null
var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	WorldTimeManager.reset_state()
	StoryFlagManager.clear_flag(FLAG_GHOST_DEFEATED)
	StoryFlagManager.clear_flag(&"hallway_chase.precepts_seen")
	StoryFlagManager.clear_flag(&"hallway_chase.window_encounter_seen")
	StoryFlagManager.clear_flag(&"hallway_chase.dream_fragment_taken")
	StoryFlagManager.clear_flag(FLAG_ENTER_FADE)
	var headless := DisplayServer.get_name() == "headless"
	if headless:
		await _test_enter_from_black()
		await _test_bgm_without_opening()
	var packed := load(LEVEL_SCENE) as PackedScene
	_level = packed.instantiate()
	add_child(_level)
	if headless:
		_run_self_test.call_deferred()


## 从 c03 墙下昏倒进来（带交接 Flag）：第一帧就黑、锁着输入、黑满约 2 秒 → 慢慢亮起 → 亮完丽娘才开口。
func _test_enter_from_black() -> void:
	await get_tree().process_frame  # 根节点还在挂子节点，等一帧再加关卡
	StoryFlagManager.set_flag(FLAG_ENTER_FADE)
	var level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	# 和 c03 一样，切关之前先记下黑的起点：关卡初始化花的时间也算在 2 秒里。
	level.get_node("StoryDirector").mark_black_start()
	var entered_at := Time.get_ticks_msec()
	add_child(level)
	var fade: ScreenFade = level.get_node("ScreenFade")
	var dialogue = level.get_node("DialogueBox")
	var player = level.get_node("Player")
	_check(fade.is_opaque(), "昏倒进来：第一帧就是黑的")
	await _wait_frames(3)
	_check(player.is_input_locked() and not dialogue.is_showing(), "黑着的时候锁输入、丽娘还没开口")
	while fade.is_opaque() and Time.get_ticks_msec() - entered_at < 5000:
		await get_tree().process_frame
	var black_ms := Time.get_ticks_msec() - entered_at
	_check(black_ms > 1950 and black_ms < 2200, "黑约 2 秒才开始亮（%d 毫秒）" % black_ms)
	var talked_early := false
	while fade.is_fading():
		talked_early = talked_early or dialogue.is_showing()
		await get_tree().process_frame
	var fade_ms := Time.get_ticks_msec() - entered_at - black_ms
	_check(fade_ms > 1800 and fade_ms < 2400 and not talked_early, "再用约 2 秒慢慢亮起，亮完之前不开口（%d 毫秒）" % fade_ms)
	await _wait_frames(2)
	_check(dialogue.is_showing() and dialogue.get_current_text().contains("在哪") and player.is_input_locked(),
		"亮完丽娘才说第一句")
	_check(not StoryFlagManager.has_flag(FLAG_ENTER_FADE), "亮完清掉交接 Flag")
	level.queue_free()
	await _wait_frames(3)


## 不演开场的进关（中途读档走同一条分支）：没有对白可等，配乐直接淡入。
func _test_bgm_without_opening() -> void:
	var level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	level.jump_tutorial_enabled = false
	add_child(level)
	await _wait_frames(3)
	var bgm: LevelBgm = level.get_node("Bgm")
	_check(not level.get_node("DialogueBox").is_showing() and bgm.playing, "不演开场时配乐直接淡入")
	level.queue_free()
	await _wait_frames(3)


func _run_self_test() -> void:
	await _wait_frames(3)
	_check(not _level.get_node("ScreenFade").is_opaque(), "没有交接 Flag：进关不黑屏")
	_check(_level.control_hint_text.contains("空格 跳跃") and _level.control_hint_text.contains("按住 Shift 神之力"),
		"左上角操作提示写了跳跃和神之力的按键")
	_body = _level.get_node("Player")
	var ghost = _level.get_node("Ghost")
	var trap_a = _level.get_node("TrapA")
	var trap_b = _level.get_node("TrapB")
	var door_shape: CollisionShape2D = _level.get_node("Geometry/LeftDoor/CollisionShape2D")
	var camera: Camera2D = _level.get_node("FollowCamera2D")

	var dialogue = _level.get_node("DialogueBox")
	var odd_fonts := _labels_not_in_game_font(_level)
	_check(odd_fonts.is_empty(), "追逐关所有文字都用汇文明朝体 %s" % [odd_fonts])
	var sprite := _body.get_node("PlayerVisual/Sprite") as AnimatedSprite2D
	_check(sprite.animation == &"chase_idle_right", "开场对白保持侧身待机")
	_check(dialogue.is_showing() and dialogue.get_current_text().contains("在哪")
		and _body.is_input_locked(), "开场丽娘先辨认游廊")
	var face: TextureRect = dialogue.get_node("Root/Portrait")
	var scared_face: Texture2D = _level.get_node("StoryDirector").SCARED
	_check(face.visible and face.texture is AtlasTexture and face.texture.atlas == scared_face,
		"开场第一句用受惊立绘")
	await _wait_frames(20)
	var origin: Vector2 = _body.global_position
	Input.action_press(&"jump")
	dialogue.advance()
	var jumps := 0
	var airborne := false
	for frame in 160:
		await get_tree().physics_frame
		if _body.get_state() == Player.State.JUMP and not airborne:
			jumps += 1
			airborne = true
		if _body.is_on_floor():
			airborne = false
		if dialogue.is_showing():
			break
	_check(jumps == 1 and _body.global_position.distance_to(origin) < 1.0,
		"丽娘原地试跳一次并落回原位")
	_check(dialogue.is_showing() and not dialogue.is_subtitle_active()
		and dialogue.get_current_text().contains("轻快") and _body.is_input_locked()
		and face.texture is AtlasTexture and face.texture.atlas == scared_face,
		"落地后丽娘在对话框里说身子轻快，仍是受惊脸")
	await _wait_frames(5)
	_check(_body.is_on_floor() and is_zero_approx(_body.velocity.y), "按住翻页空格不会额外起跳")
	Input.action_release(&"jump")
	await _wait_frames(2)
	dialogue.advance()
	_check(dialogue.is_showing() and dialogue.get_current_text().contains("出路")
		and face.texture == dialogue.liniang_portrait and _body.is_input_locked(),
		"「罢了」那句转回平静立绘")
	var bgm: LevelBgm = _level.get_node("Bgm")
	_check(not bgm.playing, "开场对白没读完之前没有配乐")
	dialogue.advance()
	await _wait_frames(2)
	_check(bgm.playing and bgm.is_fading() and bgm.volume_db < bgm.bgm_volume_db - 20.0,
		"落地后的对白读完，配乐从极轻慢慢淡入")
	_check(not dialogue.is_showing() and not _body.is_input_locked(), "开场三句读完才交还操作")
	Input.action_press(&"jump")
	await _wait_frames(2)
	Input.action_release(&"jump")
	_check(_body.velocity.y < 0.0, "松开后再次按空格可以正常跳跃")
	await _until(_body.is_on_floor, 60)
	await _wait_frames(15)

	# --- 1. 初始状态与布局 ---
	_check(_level._phase == 0, "进关处于教学段")
	_check(not door_shape.disabled, "左门初始锁死")
	_check(ghost.is_dormant() and not ghost.visible, "鬼魂初始蛰伏且隐藏")
	_check(_level._a_left > _level._spawn.position.x, "陷阱A在出生点右侧")
	_check(_level._b_left > _level._a_right, "陷阱B在A右侧")
	_check(_level._window_x > _level._b_right, "窗户在B右侧")
	_check(_level._length > _level._window_x, "右墙在窗户右侧")

	# --- 1a. 匾额、倒放循环、渐慢与线稿世界（灰盒表现）---
	var ambience = _level.get_node("Background/RewindAmbience")
	var line_art = _level.get_node("LineArtLayer")
	_check(trap_a.has_node("PlaqueVisual") and not trap_a.get_node("GateVisual").visible,
		"陷阱 A 画成匾额，方块闸门隐藏")
	_check(line_art.get_index() < _level.get_node("UI").get_index(), "线稿层在 UI 之下")
	# 正放慢、倒带快：周期时间映射到正放进度（默认周期 2、安全 0.5、预告 0.25、倒带尾 0.25）。
	trap_a.set_cycle_time(0.6)
	var ph0: float = ambience.get_phase()
	_check(not ambience.is_rewinding() and ph0 > 0.0 and ph0 < 0.2, "匾额砸下后环境开始正放（%.2f）" % ph0)
	await _wait_frames(20)
	_check(ambience.is_looping() and ambience.get_phase() > ph0, "环境在正放")
	trap_a.set_cycle_time(1.8)
	var ph_rw: float = ambience.get_phase()
	_check(ambience.is_rewinding() and ph_rw > 0.8, "周期末尾开始倒带（%.2f）" % ph_rw)
	trap_a.set_cycle_time(0.1)
	_check(ambience.is_rewinding() and ambience.get_phase() < ph_rw, "匾额升回时倒带接近起点")
	trap_a.set_cycle_time(0.3)
	_check(is_equal_approx(ambience.get_phase(), 0.0), "匾额挂着预告时停在起点")
	var fwd: float = ambience.get_forward_seconds()
	_check(fwd > 2.0 * (0.25 + 0.25), "正放比倒带慢一倍以上（正放 %.2f 秒）" % fwd)
	trap_a.set_cycle_time(1.0)
	WorldTimeManager.request_slow_time()
	_check(is_equal_approx(WorldTimeManager.get_active_time_remaining(), 4.0),
		"神之力满能量可用 4 秒")
	await _wait_frames(3)
	var t_early: float = trap_a.get_cycle_time()
	_check(t_early > 1.02, "刚开神之力匾额还在动，不是一下定住（%.3f）" % t_early)
	await _wait_frames(45)
	var t_late: float = trap_a.get_cycle_time()
	await _wait_frames(5)
	_check(is_equal_approx(trap_a.get_cycle_time(), t_late), "不到一秒匾额完全定住")
	_check(line_art.get_amount() > 0.99, "线稿世界已完全淡入")
	var ph1: float = ambience.get_phase()
	await _wait_frames(10)
	_check(is_equal_approx(ambience.get_phase(), ph1), "神之力下倒放循环暂停")
	var art := _level.get_node("Background/Art") as Node2D
	var candle: Node2D = _level.get_node("Candle")
	var mapped := true
	_check(is_zero_approx(candle.material.get_shader_parameter(&"nightmare"))
		and is_zero_approx(sprite.material.get_shader_parameter(&"nightmare")), "初遇前为暖橙烛火")
	for animation: StringName in sprite.sprite_frames.get_animation_names():
		if animation == &"idle" or animation == &"walk":
			continue
		for i: int in sprite.sprite_frames.get_frame_count(animation):
			var frame := sprite.sprite_frames.get_frame_texture(animation, i) as AtlasTexture
			var point: Vector2 = candle.flame_point(frame)
			mapped = mapped and point.is_finite() and point.x * (
				-1.0 if animation.ends_with("_left") else 1.0) > 60.0
	_check(mapped, "持烛动画两侧各帧都能找到火焰")
	var ink_wave: Vector4 = art.get_node("Mid/MidWall01").material.get_shader_parameter(&"dream_wave")
	_check(ink_wave.z > 0.99 and candle._source == sprite
		and sprite.material.get_shader_parameter(&"dream_wave") == ink_wave
		and candle.material.get_shader_parameter(&"dream_wave") == ink_wave
		and candle._cast.get_shader_parameter(&"dream_wave") == ink_wave,
		"线稿中烛火着色、光晕和环境投影随同一波前退场")
	_check(art.get_node("Mid/MidWall01").material.get_shader_parameter(&"candle")
		== art.get_node("Mid/MotherWallShadow").material.get_shader_parameter(&"candle"),
		"墙面和母亲投影共用烛光位置和强度")
	var profile: Texture2D = art.get_node("Mid/MidWall01").material.get_shader_parameter(&"floor_profile")
	_check(profile != null and profile.get_width() == ceili(_level._length)
		and art.get_node("Mid/MidWall02").material.get_shader_parameter(&"floor_profile") == profile
		and art.get_node("Main/MainGround04").material.get_shader_parameter(&"floor_profile") == profile,
		"两岸墙根与路面共用整段地形高度图")
	_check(art.get_node("Near/NearRailing01").material.get_shader_parameter(&"wall_rail") == true
		and art.get_node("Near/NearRailing04").material.get_shader_parameter(&"wall_rail") == true
		and art.get_node("Near/NearRailing02").material.shader == line_art.PAINT
		and art.get_node("Near/NearRailing03").material.shader == line_art.PAINT,
		"只弱化墙边栏杆，河中栏杆保留原来的双世界材质")
	_check(art.get_node("Beam/MidFallenPillar").material.get_shader_parameter(&"ink_haze") > 0.0
		and art.get_node("Main/MainGround03").material.get_shader_parameter(&"floor_profile") == null,
		"河后横木带薄雾，脚下斜梁保留原受光")
	var bound := 0
	for root: Node in [art, trap_b]:
		for map_sprite: Sprite2D in root.find_children("*", "Sprite2D", true, false):
			if map_sprite.texture == null or map_sprite.name == &"WindowServant":
				continue
			if map_sprite.material is ShaderMaterial and map_sprite.material.get_shader_parameter(&"ink_sheet") != null:
				bound += 1
	_check(bound == _level.InkLayout.MAP.size() - 1, "彩稿精灵逐个绑定线稿，佛头左右共用图（%d）" % bound)
	_check(art.get_node("FrontText/Text01").material.get_shader_parameter(&"ink_sheet").resource_path.ends_with("/line_art/text_07.png"),
		"滚动字列按画布位置对应")
	_check(_level._plaque.material.get_shader_parameter(&"ink_sheet") != null
		and _level._flower.material.get_shader_parameter(&"ink_sheet") != null, "匾额和浮游花使用对应线稿")
	_check(_body.get_node("PlayerVisual/Sprite").visible and _level.get_node_or_null("ColourKeeper") == null,
		"保留原彩色角色及其前景遮挡")
	WorldTimeManager.reset_state()
	await _wait_frames(30)
	_check(line_art.get_amount() == 0.0, "收招后颜色恢复")
	_check(candle.visible and sprite.material.get_shader_parameter(&"dream_wave").z == 0.0
		and candle.material.get_shader_parameter(&"dream_wave").z == 0.0
		and candle._cast.get_shader_parameter(&"dream_wave").z == 0.0, "收招后烛光恢复")
	_check(_level._plaque.material.get_shader_parameter(&"dream_wave").z == 0.0, "收招后机关也恢复彩稿")
	_check(not is_equal_approx(ambience.get_phase(), ph1), "收招后倒放循环继续")
	trap_a.reset_trap()
	await _check_plaque_hit_fairness(trap_a)
	await _check_boss_hitbox(ghost)
	_check(camera.limit_left == 0 and camera.limit_right == int(_level._length),
		"相机边界 = 布局全长")
	_check(absf(trap_a.global_position.x - (_level._a_left + _level._a_right) * 0.5) < 1.0,
		"陷阱A落位正确")
	_check(absf(trap_b.global_position.x - (_level._b_left + _level._b_right) * 0.5) < 1.0,
		"陷阱B落位正确")
	# 画面：正式美术在 Background/Art 下，灰盒的墙 / 地面色带 / 栏杆贴图都藏起来。
	_check(_level.get_node("Background/Art/Far").get_child_count() > 0
		and _level.get_node("Background/Art/Near").get_child_count() > 0
		and not _level.get_node("Background/FrontParallax/Railing").visible
		and not _level.get_node("Background/Wall").visible
		and not _level.get_node("Geometry/FloorVisual").visible,
		"正式美术就位，灰盒画面藏起来")
	_check(_body.jump_enabled and not _body.is_chase_mode(), "整关都能跳（教学段不开追逐模式）")
	var river_y: float = _level.get_floor_y_at((_level._b_left + _level._b_right) * 0.5)
	_check(is_equal_approx(river_y, _level.FLOOR_Y), "河在全关最低处")
	_check(_level.get_floor_y_at(_level._window_x) < river_y - 100.0, "花窗在高台上")
	var a_flat: bool = absf(_level.get_floor_y_at(_level._a_left)
		- _level.get_floor_y_at(_level._a_right)) < 3.0
	_check(a_flat and absf(trap_a.global_position.y
		- _level.get_floor_y_at(trap_a.global_position.x)) < 0.5, "陷阱A在平地上贴地")
	# 地面碰撞就是美术地面图层的上沿：每段一块碰撞，图上没画的地方（裂缝、河）是空的。
	var ground: Node = _level.get_node("Geometry/Ground")
	_check(ground.get_child_count() == _level.Route.GROUND_SEGMENTS.size(), "每段地面一块碰撞")
	var space: PhysicsDirectSpaceState2D = _level.get_world_2d().direct_space_state
	var probe := PhysicsRayQueryParameters2D.new()
	probe.collision_mask = 1
	var art_ok := true
	for seg: PackedVector2Array in _level.Route.GROUND_SEGMENTS:
		for k in range(1, seg.size()):
			var edge: Vector2 = seg[k] - seg[k - 1]
			if absf(edge.y) > absf(edge.x) * 0.5:
				continue # 陡边（崖壁、裂缝口）上下探不出上沿
			var mid: Vector2 = (seg[k - 1] + seg[k]) * 0.5
			probe.from = mid - Vector2(0.0, 2.0)
			probe.to = mid + Vector2(0.0, 2.0)
			var hit := space.intersect_ray(probe)
			if hit.get("collider") != ground or not (hit.position as Vector2).is_equal_approx(mid):
				art_ok = false
	_check(art_ok, "实际碰撞与关卡地面曲线吻合")
	var gap_x: float = (_level.Route.GROUND_SEGMENTS[0][-1].x
		+ _level.Route.GROUND_SEGMENTS[1][0].x) * 0.5
	probe.from = Vector2(gap_x, 420.0)
	probe.to = Vector2(gap_x, 760.0)
	_check(space.intersect_ray(probe).get("collider") != ground, "地面裂缝里没有碰撞")
	_check(_level.has_node("FlowerHazard"), "裂缝里有浮游花的判定区")
	var landed: bool = await _until(_body.is_on_floor, 60)
	_check(landed and absf(_body.global_position.y
		- _level.get_floor_y_at(_body.global_position.x)) < 2.0, "玩家站在起伏地面上")
	await _wait_frames(3)
	var idle_anim := String((_body.get_node("PlayerVisual/Sprite") as AnimatedSprite2D).animation)
	_check(not _body.is_chase_mode() and idle_anim.begins_with("chase_idle"),
		"教学段也用追逐战的侧身待机（%s）" % idle_anim)
	# 贴地倾斜：在出生那段地面（陷阱 A 引导区之前）找最陡的一处站上去，画面要朝坡的方向歪、不超过上限。
	var visual := _body.get_node("PlayerVisual") as PlayerVisual
	_check(visual.ground_tilt_enabled, "追逐关打开了贴地倾斜")
	var seg: PackedVector2Array = _level.Route.GROUND_SEGMENTS[0]
	var steep_x := 0.0
	var steep_slope := 0.0
	var sx := seg[0].x + 60.0
	while sx < minf(seg[-1].x, 580.0) - 60.0:
		var sl: float = (_level.get_floor_y_at(sx + 25.0) - _level.get_floor_y_at(sx - 25.0)) / 50.0
		if absf(sl) > absf(steep_slope):
			steep_slope = sl
			steep_x = sx
		sx += 10.0
	_place(steep_x)
	await _wait_frames(45)
	var tilt := visual.get_ground_tilt()
	_check(_body.is_on_floor() and absf(tilt) > 0.05 and signf(tilt) == signf(steep_slope)
		and absf(tilt) <= deg_to_rad(visual.ground_tilt_max_degrees) + 0.001,
		"站在斜坡上画面跟着坡歪（坡 %.2f，歪 %.1f°）" % [steep_slope, rad_to_deg(tilt)])
	_check(absf(visual.position.y - 30.5 * absf(tan(tilt))) < 0.01,
		"歪的时候画面往下压到坡面上")
	_place_at(_body.global_position + Vector2(0.0, -200.0))
	await _wait_frames(8)
	_check(absf(visual.get_ground_tilt()) < absf(tilt), "离地后慢慢回正")
	var upright: Vector2 = visual.ground_tilt_upright_zones[0]
	_check(upright.x < _level._a_left and upright.y > _level._a_right,
		"牌匾附近划为直立区（%.0f..%.0f）" % [upright.x, upright.y])
	_check(not visual._in_upright_zone(steep_x)
		and visual._in_upright_zone((_level._a_left + _level._a_right) * 0.5),
		"直立区判断：斜坡那处不在、牌匾正下方在")
	_place(_level._spawn.position.x)
	await _wait_frames(30)

	await _check_jump_windows()
	var hint = _level._tutorial_hint
	# --- 1b. 浮游花：跑跳能越过花冠，直接跑上去会触发演出 ---
	_place(540.0)
	await _until(_body.is_on_floor, 60)
	Input.action_press(&"move_right")
	var jump_pause := await _until(func() -> bool: return get_tree().paused, 40)
	_check(jump_pause and hint.visible and hint.text.contains("空格"), "裂隙边暂停并提示向右跳")
	var takeoff: Vector2 = _body.global_position
	await _wait_frames(12)
	_check(_body.global_position == takeoff, "读提示时不会滑进裂隙")
	Input.action_press(&"jump")
	await _wait_frames(2)
	Input.action_release(&"jump")
	_check(not get_tree().paused and _body.velocity.y < 0.0, "按下空格直接起跳")
	var cleared_flower: bool = await _until(func() -> bool:
		return _body.global_position.x > 720.0 and _body.is_on_floor(), 65)
	Input.action_release(&"move_right")
	_check(cleared_flower and not _level._is_resetting, "正常跑跳能越过第一处裂隙的花冠")
	if _level._is_resetting:
		await _level.run_reset

	var flower: Polygon2D = _level._flower
	var rest_tip_y: float = flower.polygon[0].y
	_place(540.0)
	await _until(_body.is_on_floor, 60)
	Input.action_press(&"move_right")
	var flower_hit: bool = await _until(func() -> bool: return _level._is_resetting, 45)
	Input.action_release(&"move_right")
	_check(flower_hit, "直接跑进裂隙碰到花会触发失败")
	if flower_hit:
		await _wait_frames(10)
		_check(flower.polygon[0].y < rest_tip_y - 10.0 and _body.is_input_locked(),
			"碰花后先锁输入并长高")
		await _level.run_reset
		await _wait_frames(2)
	_check(absf(_body.global_position.x - _level._spawn.position.x) < 2.0
		and is_equal_approx(flower.polygon[0].y, rest_tip_y), "碰花后回出生点，花恢复原状")

	# --- 1c. 匾额升起时暂停，实际按住 Shift 继续，不消耗阅读时间 ---
	_place(_level._a_left - 230.0)
	await _wait_frames(25)
	Input.action_press(&"move_right")
	var warned := await _until(dialogue.is_showing, 200)
	Input.action_release(&"move_right")
	_check(warned and dialogue.get_current_text().contains("匾额") and _body.is_input_locked()
		and _body.global_position.x < _level._a_left, "丽娘在匾额前停住，看到砸落后开口")
	_check(sprite.animation == &"chase_idle_right", "匾额对白保持侧身待机")
	var plaque_face: TextureRect = dialogue.get_node("Root/Portrait")
	_check(plaque_face.visible and plaque_face.texture is AtlasTexture
		and plaque_face.texture.atlas == _level.get_node("StoryDirector").SCARED
		and plaque_face.texture.region == dialogue.liniang_portrait.region, "魂飞魄散那句用惊恐立绘并沿用原裁切")
	await _wait_frames(12)
	dialogue.advance()
	_check(dialogue.get_current_text().contains("神之力"), "丽娘想到用神之力")
	dialogue.advance()
	var power_pause := await _until(func() -> bool: return get_tree().paused, 45)
	_check(power_pause and hint.visible and hint.text.contains("Shift") and not dialogue.is_showing(),
		"第一次接近匾额时暂停并提示神之力")
	_check(hint._meter == null and not _level.get_node("UI/EnergyPanel").visible,
		"定住匾额时只教施法，不显示蓄力教学")
	var phase_before: float = trap_a.get_cycle_time()
	await _wait_frames(12)
	_check(phase_before > 0.0 and not trap_a.is_dangerous() and is_equal_approx(phase_before, trap_a.get_cycle_time())
		and WorldTimeManager.is_slow_time_ready(), "阅读期间匾额停在上升段，能量未消耗")
	Input.action_press(&"slow_time")
	await _wait_frames(3)
	_check(not get_tree().paused and WorldTimeManager.is_slow_time_active()
		and not _body.is_input_locked(), "Shift 解锁并施展神之力")
	await _wait_frames(42)
	_check(not trap_a.is_dangerous() and _level._plaque._lift() > 0.99, "匾额渐停在安全高度")
	var spent: float = WorldTimeManager.get_energy_ratio()
	Input.action_release(&"slow_time")
	await _wait_frames(12)
	_check(not WorldTimeManager.is_slow_time_active(), "松开 Shift 后正常收力")
	_check(spent < 1.0 and WorldTimeManager.get_energy_ratio() > spent
		and WorldTimeManager.can_request_slow_time(), "按住消耗，松开恢复，未蓄满也能再用")
	_level._on_trap_player_hit(_body, trap_a)
	await _level.run_reset
	await _wait_frames(2)
	_check(absf(_body.global_position.x - _level._spawn.position.x) < 2.0,
		"没过A就失败回出生点")
	_check(not dialogue.is_showing() and not hint.visible, "重来时不在出生点弹提示")
	_place(_level._a_left - 150.0)
	await _wait_frames(25)
	_check(not get_tree().paused and hint.visible, "重试匾额仅提示，不再次暂停")
	trap_a.set_cycle_time(0.12)
	Input.action_press(&"slow_time")
	Input.action_press(&"move_right")
	var crossed := await _until(func() -> bool: return _level._passed_trap_a, 145)
	Input.action_release(&"move_right")
	_check(crossed and not get_tree().paused and hint._meter == _level.get_node("UI/EnergyPanel")
		and hint._meter.is_visible_in_tree() and hint.text.contains("松开"), "通过匾额后才单独提示松手回充")
	Input.action_release(&"slow_time")
	await _wait_frames(12)
	_check(hint.text.contains("不必蓄满") and not WorldTimeManager.is_slow_time_active(),
		"松手后才提示部分蓄力可用")
	await _wait_frames(180)
	_check(not hint.visible, "蓄力教学自动收起")
	var checkpoint_x: float = _level._b_left \
		- _level.TRAP_B_CHECKPOINT_LEAD_SECONDS * _body.move_speed
	_level._on_trap_player_hit(_body, trap_b)
	await _level.run_reset
	await _wait_frames(2)
	_check(absf(_body.global_position.x - checkpoint_x) < 2.0, "在B上失败回到B前")
	_check(not dialogue.is_showing(), "第一次在B上失败不提示")
	_level._on_trap_player_hit(_body, trap_b)
	await _level.run_reset
	await _wait_frames(2)
	_check(absf(_body.global_position.x - checkpoint_x) < 2.0, "再次在B上失败仍回B前")
	_check(not dialogue.is_showing(), "在B上失败两次也不显示教学提示")

	# --- 1d. 河：挡路不杀人；桩子只在神之力下浮出；倒梁一直能歇；落水回 B 前 ---
	var v: float = _body.move_speed
	var rest_range: Vector2 = trap_b.get_rest_range() + Vector2.ONE * trap_b.global_position.x
	var full_run_distance: float = WorldTimeManager.max_slow_duration * v
	_check(trap_b.get_span() > full_run_distance, "河宽超过一条能量（一口气过不去）")
	_check(rest_range.x - _level._b_left < full_run_distance
		and _level._b_right - rest_range.y < full_run_distance,
		"每组桩子一条能量过得完")
	_check(not trap_b.is_crossable() and trap_b.is_rest_stone_solid()
		and not trap_b.is_carving_visible(), "平时只看得见水和倒梁：没有桩子、墙上没有记号")
	var rest_mid: float = (rest_range.x + rest_range.y) * 0.5
	_check(trap_b.get_node_or_null("WallCarving") == null, "倒梁上方不生成印记")
	_place(_level._b_left - 60.0)
	await _wait_frames(3)
	_body.lock_input(TEST_LOCK)
	_body.set_scripted_direction(1.0)
	await _wait_frames(45)
	_check(_body.global_position.x < _level._b_left and _body.is_on_floor()
		and not _level._is_resetting, "没开神之力走到岸边被挡住，不会掉下去")
	await _wait_frames(ceili(_level.TRAP_B_BANK_HINT_SECONDS * Engine.physics_ticks_per_second))
	_check(not dialogue.is_showing(), "在岸边等够久也不显示教学提示")
	_body.set_scripted_direction(0.0)
	WorldTimeManager.request_slow_time()
	await _wait_frames(2)
	_check(trap_b.is_crossable() and trap_b.is_rest_stone_solid(), "开神之力后桩子浮出")
	_check(is_zero_approx(_level._post_scatter) and not _level._energy_panel.is_low_energy_warning_active(),
		"满能量过河时桩子完整，能量条未告急")
	_check(not trap_b.is_carving_visible(), "线稿世界不显示河中印记")
	var head: PackedVector2Array = _level.Route.HEAD_POST_TOPS[1]
	var head_x: float = (head[0].x + head[head.size() - 1].x) * 0.5
	_place_at(Vector2(head_x, _top_y(head, head_x) - 30.0))
	await _wait_frames(12)
	var on_head: bool = _body.is_on_floor()
	_check(on_head and absf(_body.global_position.y - _top_y(head, head_x, 30.0)) < 3.0
		and not _level._is_resetting, "神之力下能站在人头桩上")
	var lotus: PackedVector2Array = _level.get_lotus_post_tops()[0]
	var lotus_x: float = (lotus[0].x + lotus[lotus.size() - 1].x) * 0.5
	_place_at(Vector2(lotus_x, _top_y(lotus, lotus_x) - 30.0))
	# 从 30px 高处落下刚好要 12 帧上下，固定等 12 帧会差一点没落地；等它真正落稳。
	# 瞬移后头一两帧还带着上一处的 on_floor，先跳过。
	await _wait_frames(4)
	var on_lotus: bool = await _until(_body.is_on_floor, 40)
	_check(on_lotus and absf(_body.global_position.y - _top_y(lotus, lotus_x, 30.0)) < 3.0,
		"神之力下能站在莲花桩上")
	var ramp_x: float = rest_mid
	_place_at(Vector2(ramp_x, _ramp_y(ramp_x) - 30.0))
	await _wait_frames(12)
	WorldTimeManager.energy = 0.13
	await _wait_frames(2)
	_check(_level._post_scatter > 0.0 and _level._post_scatter < 1.0 and trap_b.is_crossable()
		and _level._energy_panel.is_low_energy_warning_active(),
		"能量不足时槽沿警示、桩脚散墨，落脚判定仍在")
	WorldTimeManager.stop_slow_time()
	await _wait_frames(20)
	_check(is_equal_approx(_level._post_scatter, 1.0)
		and not _level._energy_panel.is_low_energy_warning_active(), "收力后桩子散去，能量警示停止")
	_check(not trap_b.is_crossable() and trap_b.is_rest_stone_solid(), "神之力结束后倒梁还在")
	_check(not trap_b.is_carving_visible(), "收力后仍无印记")
	_body.set_scripted_direction(1.0)
	await _wait_frames(90)
	_check(not _level._is_resetting and _body.is_on_floor()
		and _body.global_position.x < rest_range.y, "倒梁上安全，走到上端被挡住")
	_body.set_scripted_direction(-1.0)
	await _wait_frames(150)
	_check(not _level._is_resetting and _body.is_on_floor()
		and _body.global_position.x > rest_range.x, "倒梁下端也被挡住")
	_body.set_scripted_direction(0.0)
	WorldTimeManager.reset_state()
	var deaths_before: int = _level._trap_b_deaths
	WorldTimeManager.request_slow_time()
	await _wait_frames(2)
	_place_at(Vector2(head_x, _top_y(head, head_x) - 30.0))
	await _wait_frames(12)
	WorldTimeManager.stop_slow_time()
	_body.unlock_input(TEST_LOCK)
	var fell: bool = await _until(func() -> bool: return _level._is_resetting, 120)
	_check(fell, "神之力在桩子上结束 = 落水失败")
	if fell:
		await _level.run_reset
		await _wait_frames(2)
	_check(absf(_body.global_position.x - checkpoint_x) < 2.0
		and _level._trap_b_deaths == deaths_before + 1, "落水回到B前，计一次失败")
	_check(not trap_b.is_crossable() and trap_b.is_rest_stone_solid(),
		"重来后河恢复原样（桩子沉着，倒梁还在）")

	# 让桩常驻，隔离能量耗尽的影响；桩子仍照常浮动。
	trap_b.settle()
	await _wait_frames(2)
	_check(is_zero_approx(_level._post_scatter), "河平静后常驻的桩子不会散墨")
	await _check_lotus_movement()
	trap_b.reset_trap()
	await _wait_frames(2)
	_check(await _run_ground_section(1380.0, 2640.0), "石像堆可全程贴地跑过")
	_check(await _run_ground_section(4810.0, 5530.0), "太湖石斜坡可贴地跑至文字前")
	var at_corridor_edge: float = _body.global_position.x
	Input.action_press(&"move_right")
	var stopped := await _until(_body.is_input_locked, 150)
	var trigger_x: float = _body.global_position.x
	Input.action_release(&"move_right")
	_check(stopped and trigger_x > at_corridor_edge + 100.0 and trigger_x < _level._window_x - 300.0,
		"走上右端游廊一小段才驻足，离花窗还远")
	await _check_precepts_steps(ghost, dialogue)
	_check(not dialogue.is_showing() and not _body.is_input_locked(), "走出包围，独白自动淡去")
	_check(await _run_ground_section(5500.0, 5750.0) and not dialogue.is_showing(),
		"折返再过游廊时独白不重复")

	# --- 1c. 家丁没死，出口不放行 ---
	var exit_gate = _level.get_node("ToCourtyard04")
	var early_left: Array[String] = []
	_level.level_left.connect(func(target: String) -> void: early_left.append(target))
	_check(not exit_gate.is_open(), "家丁没死出口锁着")
	_place(_level._length - _level.EXIT_INSET)
	await _wait_frames(5)
	_check(early_left.is_empty() and _level._phase == 0, "家丁没死走进出口也走不了")

	# --- 2. 窗户触发追逐 ---
	var sky = _level.get_node("Background/Art/Far/Sky")
	_check(sky.get_mood() == sky.MOOD_CALM and is_zero_approx(sky.get_blend()),
		"遇到家丁前天空是胭脂雾（C）")
	for water_path in sky.ink_water_paths:
		var calm_mat: ShaderMaterial = sky.get_node(water_path).material
		_check(calm_mat.get_shader_parameter(&"ink_blood_tear") == true
			and calm_mat.get_shader_parameter(&"ink_blood_color") == sky.INK_BLOOD_COLOR,
			"线稿里的佛泪和河水是血泪色 " + str(water_path))
	_place(_level._window_x - 10.0)
	await _check_window_encounter(ghost, dialogue, camera)
	var triggered: bool = await _until(func() -> bool: return _level._phase == 1)
	_check(triggered, "进窗区切到追逐段")
	_check(_level._precepts_scroll.reverse, "跑回游廊时规训文字反向")
	var first_start_x: float = _body.global_position.x
	_check(absf(first_start_x - (_level._window_x - 360.0)) < 2.0 and _body.get_facing() == -1,
		"首次追逐从花窗左侧 360 像素处朝左起跑")
	_check(_body.is_chase_mode() and _body.jump_enabled, "追逐段开追逐模式：能跳、换跑步动作")
	_check(not ghost.is_dormant(), "鬼魂被激活")
	var emerged: bool = await _until(ghost.is_chasing, 300)
	_check(emerged, "前摇结束进入追击")
	_check(sky.get_mood() == sky.MOOD_DREAD, "遇到家丁后天空换成青绿梦境（B）")
	for water_path in sky.ink_water_paths:
		var water_mat: ShaderMaterial = sky.get_node(water_path).material
		_check(water_mat.get_shader_parameter(&"ink_blood_tear") == true
			and water_mat.get_shader_parameter(&"ink_blood_color") == sky.INK_BLOOD_COLOR
			and water_mat.get_shader_parameter(&"ink_teal_water") != true,
			"遇见家丁后线稿泪和水仍是同一种血色 " + str(water_path))
	_check(sky.get_blend() > 0.0, "天空开始往 B 渐变")
	var flicker: Node = _level.get_node("LanternFlicker")
	var lanterns: Array = _level.get_node("Background/Art/Lanterns").get_children()
	# 这里不能干等灯笼暗下来：站着不动会被家丁抓到。闪烁的画面用 capture_lantern_flicker 看。
	_check(flicker.is_active() and flicker.is_processing(), "遇到家丁后灯笼开始闪")
	_check(is_zero_approx(camera.look_offset_x), "追逐时镜头不偏向家丁")
	_check(absf(ghost.global_position.y - _level.get_floor_y_at(ghost.global_position.x)) < 0.5,
		"家丁贴着起伏的地面飘")

	# --- 3. 黑幕全复位 ---
	_level._begin_full_reset()
	await _level.run_reset
	await _wait_frames(2)
	_check(_level._phase == 0, "复位回教学段")
	var dread_done: bool = await _until(func() -> bool: return is_equal_approx(sky.get_blend(), 1.0),
		ceili((sky.DREAD_FADE_SECONDS + 0.5) * Engine.physics_ticks_per_second))
	_check(sky.get_mood() == sky.MOOD_DREAD and dread_done, "复位后天空仍是 B，不变回 C")
	_check(is_equal_approx(sprite.material.get_shader_parameter(&"nightmare"), 1.0)
		and is_equal_approx(candle.material.get_shader_parameter(&"nightmare"), 1.0)
		and candle._receivers.all(func(mat: ShaderMaterial) -> bool:
			return is_equal_approx(mat.get_shader_parameter(&"nightmare"), 1.0)),
		"见过家丁后重试，火焰、光晕、场景反光和投影都保持妖粉配色")
	_check(not _body.is_chase_mode() and _body.jump_enabled, "复位后关掉追逐模式（整关仍能跳）")
	_check(ghost.is_dormant() and not ghost.visible, "复位后鬼魂回蛰伏")
	_check(not flicker.is_active() and lanterns.all(func(lantern: Sprite2D) -> bool:
		return lantern.modulate == Color.WHITE), "复位后灯笼常亮")
	_check(not door_shape.disabled, "复位后左门重新锁死")
	_check(trap_a.visible and is_equal_approx(trap_a.modulate.a, 1.0)
		and trap_a.process_mode == Node.PROCESS_MODE_INHERIT
		and not trap_b.is_settled() and trap_b.is_lethal_to_player()
		and not trap_b.is_crossable(), "复位后两个陷阱恢复")
	_check(absf(_body.global_position.x - _level._spawn.position.x) < 2.0,
		"复位后玩家回出生点")
	_check(is_zero_approx(_level._chase_time), "复位清掉追逐计时")

	# --- 4. 追逐中被抓：窗前重开 ---
	_place(_level._window_x - 10.0)
	triggered = await _until(func() -> bool: return _level._phase == 1)
	_check(triggered, "重新进窗区切到追逐段")
	_check(absf(_body.global_position.x - first_start_x) < 2.0 and _body.get_facing() == -1,
		"已看过花窗时跳过对白，起跑位置与首次相同")
	_level._on_trap_ghost_hit(ghost, trap_b)
	_check(ghost.get_hp() == 1, "重开前家丁已受伤")
	_check(not get_tree().paused, "受伤后仍能立即重开")
	var caught_before: int = _level._caught_count
	_body.face(1)
	_level._on_player_caught(_body)
	var in_blackout: bool = await _until(func() -> bool: return _level._phase == 0)
	_check(in_blackout and _level._is_resetting and ghost.is_dormant(),
		"黑幕期间鬼魂保持蛰伏")
	await _level.run_reset
	_check(_body.get_facing() == -1 and _body.velocity.is_zero_approx()
		and is_equal_approx(ghost._state_timer, ghost.emerge_duration),
		"被抓重开朝左静止，交还操作时保留完整前摇")
	await _wait_frames(2)
	_check(_level._phase == 1, "被抓后回到追逐段")
	_check(not ghost.is_dormant(), "被抓重开后鬼魂重新激活")
	_check(ghost.get_hp() == ghost.max_hp, "被抓重开后家丁血量恢复")
	_check(not ghost.get_node("Visual")._river_wounded, "被抓重开后清除家丁的河伤")
	_check(absf(_body.global_position.x - first_start_x) < 2.0, "被抓后回到首次起跑点")
	_check(not door_shape.disabled, "重开时左门保持锁死")
	_check(_level._counted_hits.is_empty(), "重开清空陷阱命中去重")
	_check(_level._caught_count == caught_before + 1, "被抓次数加一")

	# --- 5. 追逐中踩陷阱：同样窗前重开 ---
	var caught_after: int = _level._caught_count
	_level._on_trap_player_hit(_body, trap_b)
	await _level.run_reset
	await _wait_frames(2)
	_check(_level._phase == 1, "追逐中踩陷阱后回到追逐段")
	_check(absf(_body.global_position.x - first_start_x) < 2.0 and _body.get_facing() == -1,
		"追逐中踩陷阱后回到首次起跑点并朝左")
	_check(_level._caught_count == caught_after, "踩陷阱不计入被抓次数")

	# --- 6. 教学段踩陷阱：回最左端 ---
	_level._begin_full_reset()
	await _level.run_reset
	await _wait_frames(2)
	_level._on_trap_player_hit(_body, trap_a)
	await _level.run_reset
	await _wait_frames(2)
	_check(_level._phase == 0, "教学段踩陷阱后仍在教学段")
	_check(ghost.is_dormant(), "教学段踩陷阱后鬼魂蛰伏")
	_check(absf(_body.global_position.x - _level._spawn.position.x) < 2.0,
		"教学段踩陷阱后回出生点")

	# --- 7. 击杀链：两个陷阱各计一次，同陷阱去重；河里硬直更久 ---
	_place(_level._window_x - 10.0)
	triggered = await _until(func() -> bool: return _level._phase == 1)
	emerged = await _until(ghost.is_chasing, 300)
	_check(triggered and emerged, "第三次进窗区，家丁冒出开追")
	_level._on_trap_ghost_hit(ghost, trap_b)
	_check(ghost.get_hp() == 1, "第一次命中扣到 1 HP")
	_level._on_trap_ghost_hit(ghost, trap_b)
	_check(ghost.get_hp() == 1, "同一陷阱第二次命中被去重")
	_check(not get_tree().paused and not _body.is_input_locked() and ghost.get_node("Visual").is_hurt(),
		"首击受伤不中断操作")
	_check(dialogue.is_subtitle_active() and dialogue.get_current_text().begins_with("河只能困它一时"),
		"河里首击显示引向匾额的短句")
	dialogue.advance()
	await _wait_frames(18)
	_check(camera.zoom.x < _level.CAM_CHASE_ZOOM and _level._energy_panel.visible
		and dialogue.is_subtitle_active() and not dialogue.get_node("WorldDimmer").visible,
		"首击拉远，保留能量条，跳跃不翻页、不压暗游戏")
	var deepest: float = camera.zoom.x
	for i in 40:
		await get_tree().physics_frame
		deepest = minf(deepest, camera.zoom.x)
	_check(deepest < _level.HIT_ZOOM + 0.01 and deepest >= 0.74 - 0.001,
		"首击拉远的最低倍率守住 0.74")
	_check(_level._energy_panel.position.y > _level._bars.get_bar_height(),
		"首击黑边收拢时能量条完整留在游戏区")
	await _wait_frames(int(ghost.stun_duration * 60.0) - 3 - 40)
	_check(ghost.is_stunned(), "河里的硬直比普通硬直长（%.1fs > %.1fs）"
		% [trap_b.ghost_stun_seconds, ghost.stun_duration])
	var recovered: bool = await _until(ghost.is_chasing, 300)
	_check(recovered, "硬直结束恢复追击")
	var boss: Node2D = ghost.get_node("Visual")
	_check(boss.eye_states_at(0.0)[1] == 1, "首击后恢复追击仍留一组半睁的眼睛")
	# 收回比硬直慢一点：家丁刚起身时镜头还在往回收，没有一下弹回。
	_check(_level._hit_reveal > 0.0 and _level._hit_reveal < 1.0 and camera.zoom.x > deepest + 0.005
		and camera.zoom.x < _level.CAM_CHASE_ZOOM, "首击后镜头慢慢收回追逐倍率")
	var left: Array[String] = []
	_level.level_left.connect(func(target: String) -> void: left.append(target))
	# 先于家丁穿过匾额 = 胜负已定（2026-12-20 用户要求）：锁输入，走到匾额左边的平地停稳、
	# 向右回头，再自动进匾额击杀演出；这一拍里家丁停在匾额右边，不抓人。
	var stand_x: float = _level._kill_stand_x()
	_check(is_equal_approx(_level.get_floor_y_at(stand_x - 15.0), _level.get_floor_y_at(stand_x + 15.0)),
		"胜负已定的停步点在匾额左边的平地上")
	trap_a.set_physics_process(false) # 钉住匾额相位：放人那一帧别被砸
	_level._place_ghost_at(_level._a_right + 240.0)
	_place(_level._a_left - _level.PLAYER_CLEAR_MARGIN - 5.0)
	var claimed: bool = await _until(func() -> bool: return _level._victory_claimed, 10)
	_check(claimed and _body.get_input_lock_sources().has(_level.VICTORY_LOCK) and not ghost.is_dead(),
		"先于家丁穿过匾额：锁输入，胜负已定")
	var ghost_min_x := [INF]
	var caught_before_win: int = _level._caught_count
	var kill_started: bool = await _until(func() -> bool:
		if _level.is_ghost_hurt_scene_active():
			return true # 演出一开场就把家丁挪到匾下，只看开场前
		ghost_min_x[0] = minf(ghost_min_x[0], ghost.global_position.x)
		return false, 300)
	trap_a.set_physics_process(true)
	_check(kill_started, "停稳回头后自动进入匾额击杀演出")
	_check(absf(_body.global_position.x - stand_x) <= _level.VICTORY_MARK_TOLERANCE + 1.0
		and absf(_body.velocity.x) < 1.0 and _body.get_facing() == 1,
		"丽娘在替身站位停稳并向右回头（x %.1f，停步点 %.1f）" % [_body.global_position.x, stand_x])
	var stand_tilt: float = _body.get_node("PlayerVisual").get_ground_tilt()
	_check(_body.is_on_floor() and absf(_body.get_floor_normal().x) < 0.01 and absf(stand_tilt) < 0.03,
		"停步处地面法线竖直，丽娘直立（倾斜 %.3f）" % stand_tilt)
	_check(ghost_min_x[0] >= _level._ghost_hold_x - 12.0 and _level._caught_count == caught_before_win,
		"胜负已定后家丁停在匾额右边，不抓人（最左 %.0f）" % ghost_min_x[0])
	_check(ghost.is_dead(), "胜负已定后补上匾额那一击，家丁死亡")
	_check(ghost.visible and ghost.modulate.a > 0.99, "受伤演出期间家丁还没开始消散")
	_check(bgm.playing and bgm.is_fading() and bgm.volume_db > bgm.bgm_volume_db - 10.0,
		"死亡演出刚开始：配乐还在响（被抓重试没断过），开始慢慢淡出（%.1f dB）" % bgm.volume_db)
	_check(_level._phase == 2 and StoryFlagManager.has_flag(FLAG_GHOST_DEFEATED),
		"切到鬼死阶段并记下家丁已死")
	_check(not _body.is_chase_mode() and _body.jump_enabled, "家丁死后关掉追逐模式")
	_check(not _level.get_node("LanternFlicker").is_active(), "家丁死后灯笼不再闪")
	await _wait_frames(2) # set_deferred 落地
	_check(trap_a.process_mode == Node.PROCESS_MODE_DISABLED, "鬼死后闸门停用")
	_check(trap_b.is_settled() and trap_b.is_crossable() and not trap_b.is_lethal_to_player(),
		"鬼死后河平静下来：石头留下、水不再致命")
	_check(trap_a.visible and trap_a.get_node("GateVisual").position.y == 0.0,
		"鬼死后匾额停在落地的样子，不再升起")
	_check(not door_shape.disabled, "鬼死后左门仍锁死，只能往右走")
	_check(not _level._is_resetting, "鬼死后不直接黑屏")
	_check(not _level.get_node("Background/RewindAmbience").is_looping(), "鬼死后倒放循环停止")
	await _check_plaque_kill(ghost, trap_a)
	_check(not _body.is_input_locked(), "击杀演出放完才还输入")
	_check(not bgm.playing, "死亡演出放完，配乐已经停了")
	var faded: bool = await _until(func() -> bool: return not ghost.visible, 120)
	_check(faded, "受伤演出结束后家丁消散")
	var flower_gone: bool = await _until(_level._flower.is_vanished, 120)
	_check(flower_gone and _level._flower.modulate.a < 0.01, "家丁死后浮游花消失")
	_check(not _level._exit.is_open(), "捡碎片前右端出口不放行")
	_level._on_trap_player_hit(_body, trap_a)
	await _wait_frames(2)
	_check(_level._phase == 2, "家丁死后踩陷阱不再复位")
	# 家丁死后花没了：走进空裂缝黑屏放回右侧，不走全复位（2026-12-20 用户要求）。
	_place(540.0)
	await _until(_body.is_on_floor, 60)
	Input.action_press(&"move_right")
	var pit_hit: bool = await _until(func() -> bool: return _level._is_resetting, 60)
	Input.action_release(&"move_right")
	_check(pit_hit, "家丁死后走进空裂缝会复位")
	var pit_done: bool = await _until(func() -> bool: return not _level._is_resetting, 120)
	_check(pit_done and _body.global_position.distance_to(_level._crack_respawn) < 40.0
		and not _body.is_input_locked(), "掉进裂缝后黑屏放回裂缝右侧，恢复操作")
	_check(_level._phase == 2 and _level._flower.is_vanished() and trap_b.is_settled(),
		"掉进裂缝复位不还原家丁已死的状态")
	_place(780.0)
	await _until(_body.is_on_floor, 60)
	Input.action_press(&"move_left")
	await _wait_frames(70)
	Input.action_release(&"move_left")
	_check(not _level._is_resetting and _body.global_position.x < 600.0, "从右往左能直接走过裂缝，不误判")

	# --- 8. 收尾：走回匾额下捡碎片 → 金光 → 画中画确认收进梦奁 → 黑屏切去 courtyard_04 ---
	var dream_exit = _level.get_node("Background/DreamExit")
	var armed: bool = await _until(dream_exit.is_armed, 180)
	_check(armed and dream_exit.is_fragment_visible(), "匾额下浮现发光的碎片")
	var frag_x: float = dream_exit.get_fragment_position().x
	var plaque = trap_a.get_node("PlaqueVisual")
	_check(absf(frag_x - plaque.get_glow_piece_ground_point().x) < 1.0
		and frag_x > _level._a_left - 80.0 and frag_x < _level._a_right + 80.0,
		"发光碎片是匾身上的一块，就在匾额落地的地方")
	_check(plaque.is_down() and not plaque.is_glow_piece_taken(), "匾额落在地上，发光那块还在")
	_check(plaque.z_index == _body.z_index and trap_a.get_index() < _body.get_index(),
		"捡碎片时匾额画在丽娘后面")
	var fade = _level.get_node("ScreenFade")
	var light_frames: Array[int] = [0]
	var shadow = _level.get_node("Background/Art/Mid/MotherWallShadow")
	_place(frag_x - 200.0)
	await _wait_frames(3)
	_check(not plaque.is_glow_piece_taken(), "没走到碎片前不触发")
	_place(frag_x)
	var taken: bool = await _until(plaque.is_glow_piece_taken, 60)
	_check(taken, "走到碎片处即捡起，那块碎片从匾上缺掉")
	_check(_body.get_input_lock_sources().has(_level.LOCK_SOURCE), "捡起后锁输入")
	var view = _level.get_node("LastFragmentView")
	var opened: bool = await _until(func() -> bool:
		if dream_exit.is_light_showing():
			light_frames[0] += 1
		return view.is_open(), 200)
	_check(light_frames[0] > 0, "拾取碎片照亮空墙")
	_check(opened and view.is_shard_showing(), "金光淡去后弹出画中画：箱盖和缺的那一角")
	_check(dialogue.get_current_text() == _level.FRAGMENT_TEXT, "字幕说明是箱子上的最后一块碎片")
	await _wait_frames(90)
	_check(view.is_open() and dialogue.is_subtitle_active() and left.is_empty(), "不按就一直停在画中画")
	_check(not StoryFlagManager.has_flag(_level.FLAG_DREAM_FRAGMENT_TAKEN)
		and MemoryManager.get_current_stage(&"travel_trunk_fragment") != 3, "没确认前还没收进梦奁")
	Input.action_press(&"interact")
	await _wait_frames(3)
	Input.action_release(&"interact")
	_check(StoryFlagManager.has_flag(_level.FLAG_DREAM_FRAGMENT_TAKEN)
		and MemoryManager.get_current_stage(&"travel_trunk_fragment") == 3,
		"按 E 收下：梦奁【箱子碎片】到阶段 3")
	_check(dialogue.get_current_text() == _level.FRAGMENT_TAKEN_TEXT, "字幕说收进了梦奁")
	_check(not StoryFlagManager.has_flag(_level.FLAG_WAKE_PENDING), "碎片演出时还没交接醒来")
	var exited: bool = await _until(func() -> bool: return left.size() == 1, 400)
	_check(not view.is_open() and not dialogue.is_subtitle_active(), "离场前画中画和字幕都收掉")
	_check(not shadow.visible and shadow._gone, "碎片不起第二道母亲影子")
	_check(exited and left[0].ends_with("courtyard_04.tscn"), "黑屏后切去 courtyard_04")
	_check(not bgm.playing, "打败家丁之后到离关，配乐没有再响")
	_check(fade.is_opaque(), "切场景时屏幕是黑的")
	_check(StoryFlagManager.has_flag(_level.FLAG_WAKE_PENDING), "交接 Flag 已写下，醒来在下一关演")
	_check(_body.get_input_lock_sources().has(_level.LOCK_SOURCE),
		"离场时保持锁输入，不在本关醒来")
	StoryFlagManager.clear_flag(_level.FLAG_WAKE_PENDING)

	# --- 9. 读档 / 重进关卡：家丁已死，幻境不再出现 ---
	_level.queue_free()
	await _wait_frames(2)
	_level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	add_child(_level)
	var forwarded: Array[String] = []
	_level.level_left.connect(func(target: String) -> void: forwarded.append(target))
	ghost = _level.get_node("Ghost")
	_check(_level._phase == 2 and _level.get_node("ScreenFade").is_opaque(),
		"带着 Flag 进关：直接是家丁已死，屏幕黑着")
	var skipped: bool = await _until(func() -> bool: return forwarded.size() == 1, 30)
	_check(skipped and forwarded[0].ends_with("courtyard_04.tscn"), "带着 Flag 进关直接转去 courtyard_04")
	_check(ghost.is_dormant() and not ghost.visible, "重进关卡不重演追逐")
	_check(not _level.get_node("Bgm").playing, "黑屏转走时不起配乐")
	_check(not StoryFlagManager.has_flag(_level.FLAG_WAKE_PENDING), "重进关卡不会再演一次醒来")
	StoryFlagManager.clear_flag(FLAG_GHOST_DEFEATED)
	StoryFlagManager.clear_flag(&"hallway_chase.precepts_seen")
	StoryFlagManager.clear_flag(&"hallway_chase.window_encounter_seen")
	StoryFlagManager.clear_flag(_level.FLAG_DREAM_FRAGMENT_TAKEN)

	print("[TEST:hallway_chase] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


# --- 工具 ----------------------------------------------------------------------

## 驻足后先左一步、再右一步。独白不必翻页，玩家自己走出包围。
func _check_precepts_steps(ghost, dialogue) -> void:
	var column := _level.get_node("Background/Art/FrontText/Text01") as Sprite2D
	var start_x: float = _body.global_position.x
	var min_x := start_x
	var max_x_after_left := -INF
	var went_left := false
	var noticed := false
	for i in 240:
		await get_tree().physics_frame
		var x: float = _body.global_position.x
		min_x = minf(min_x, x)
		if min_x < start_x - 4.0:
			went_left = true
		if went_left:
			max_x_after_left = maxf(max_x_after_left, x)
		if dialogue.is_showing():
			noticed = true
			break
	_check(went_left and max_x_after_left > min_x + 4.0, "驻足后先向左一步再向右一步")
	_check(noticed and dialogue.get_current_text() == "这些话……" and not _body.is_input_locked()
		and dialogue.is_subtitle_active() and not get_tree().paused and ghost.is_dormant(),
		"左右走完自动独白，玩家已能移动，未惊动家丁")
	if not noticed:
		return
	var column_y := column.position.y
	await _wait_frames(15)
	_check(not is_equal_approx(column_y, column.position.y), "对白期间字列仍在下滚")
	var writing: Node2D = _level._precepts_scroll
	await _wait_frames(32)
	_check(writing.pressure > .95 and _level._camera.zoom.x > 1.04, "静候时轻推镜头")
	var sheet: Node2D = writing._sheets[0]
	_check(is_zero_approx(sheet.rotation) and sheet.position.x == column.position.x
		and sheet.material == column.material, "直立字列沿用彩稿和线稿材质")
	Input.action_press(&"move_right")
	await _wait_frames(28)
	Input.action_release(&"move_right")
	_check(_body.global_position.x > start_x + 115.0 and sheet.position.x == column.position.x,
		"丽娘跑开时字列保持原有横向位置")
	await _wait_frames(45)
	_check(is_zero_approx(writing.pressure) and is_equal_approx(_level._camera.zoom.x, 1.0)
		and _level._art.modulate == _level._art_tint, "花窗前光线和镜头复原")


func _check_window_encounter(ghost, dialogue, camera: Camera2D) -> void:
	var encounter = _level.get_node("WindowEncounter")
	var normal: Sprite2D = _level.get_node("Background/Art/Mid/WindowServant")
	var boss = ghost.get_node("Visual")
	var speaking := await _until(dialogue.is_showing, 150)
	_check(speaking and normal.visible and not ghost.visible and get_tree().paused
		and _body.is_input_locked() and ghost.is_dormant(), "窗后先出现正常家丁，世界暂停，家丁不追人")
	if not speaking:
		return
	await _wait_frames(18)
	_check(dialogue.get_current_text().begins_with("■■") and encounter._mask.is_visible_in_tree()
		and dialogue.advance_on_click, "姓名两字打码，支持点击继续")
	var text_label: Label = dialogue.get_node("Root/Panel/Margin/HBox/TextColumn/TextLabel")
	_check(dialogue.is_boss_style() and text_label.get_theme_color(&"font_color").v > 0.9,
		"家丁对白黑底白字")
	var speaker_label: Label = dialogue.get_node("Root/Panel/Margin/HBox/TextColumn/SpeakerLabel")
	var speaker_color := speaker_label.get_theme_color(&"font_color")
	var flesh: ColorRect = dialogue.get_node("Root/Panel/BossFrame")
	_check(speaker_color.r > 0.8 and speaker_color.r - maxf(speaker_color.g, speaker_color.b) > 0.4
		and speaker_color.b > speaker_color.g
		and flesh.visible and not dialogue.get_node("Root/Panel/SpeechFrame").visible,
		"家丁名字鲜红偏紫，对话框换成纯黑的蠕动黑团")
	dialogue.advance()
	_check(not encounter._mask.visible and dialogue.get_current_text() == "这一回……小的再不敢放您走了。", "马赛克只在首句，第二句显出畏惧")
	dialogue.advance()
	_check(dialogue.get_current_text().contains("打死"), "家丁说出畏惧老爷")
	await _wait_frames(88)
	_check(normal.material.get_shader_parameter(&"seep") > .7
		and flesh.material.get_shader_parameter(&"agitation") > 1.4, "末句引出领口溢墨、黑框鼓胀")
	_check(dialogue.is_line_trembling() and text_label.self_modulate.a == 0.0
		and dialogue.offset.is_zero_approx(), "家丁末句逐字颤动，对话框本身不动")
	dialogue.advance()
	_check(not dialogue.is_line_trembling() and text_label.self_modulate.a == 1.0
		and dialogue.offset.is_zero_approx(), "家丁说完立即复位")
	var hands_first := await _until(func() -> bool: return boss._window_progress > .22 and boss._window_progress < .28, 90)
	_check(hands_first and ghost.visible and normal.visible and boss._arm_meshes[6].modulate.a > 0.9
		and boss._arm_meshes[7].modulate.a < .01 and boss._body_meshes[0].modulate.a < 0.05,
		"第一只手单独穿过窗沿，躯干还没出来")
	var squeezed := await _until(func() -> bool: return boss._window_progress >= 0.6, 160)
	_check(squeezed and not normal.visible and boss.scale.x < 1.0 and boss.position.y < 0.0
		and not dialogue.is_showing() and ghost.is_dormant(), "躯干挤出窗框，追击仍未开启")
	var landed: bool = await _until(func() -> bool: return boss._window_progress > .93, 160)
	_check(landed and boss._bones[&"hat"].position.y < boss._hat_rest.y
		and boss.eye_states_at(0.0)[0] == 0, "落地时帽子弹起，第一组眼睛张开")
	var reaction := await _until(dialogue.is_showing, 240)
	var portrait: TextureRect = dialogue.get_node("Root/Portrait")
	_check(portrait.visible and portrait.texture.atlas == encounter.SHOCKED
		and portrait.texture.region == dialogue.liniang_portrait.region, "花窗丽娘使用震惊立绘并沿用原裁切")
	_check(not dialogue.is_boss_style(), "丽娘对白恢复常规对话框")
	_check(reaction and dialogue.get_current_text().contains("那是") and boss.scale.is_equal_approx(Vector2.ONE)
		and boss.position.is_zero_approx(), "恢复原有骨骼姿态后丽娘才开口")
	await _wait_frames(18)
	Input.action_press(&"jump")
	dialogue.advance()
	await _wait_frames(2)
	Input.action_release(&"jump")
	_check(not get_tree().paused and not dialogue.advance_on_click and not _body.is_input_locked()
		and _body.visible and not encounter.is_playing(), "确认震惊对白立即交还操作")
	_check(dialogue.is_subtitle_active() and dialogue.get_current_text() == "快逃！"
		and _body.velocity.y >= 0.0, "快逃字幕自动播，翻页的空格不触发跳跃")
	var escape_text: Color = text_label.get_theme_color(&"font_color")
	_check(text_label.get_theme_font_size(&"font_size") >= 36 and escape_text.r > 0.9
		and escape_text.g < 0.45 and dialogue.is_line_trembling(), "快逃字幕放大、鲜红、逐字颤动")
	_check(camera.offset.is_zero_approx(), "确认后镜头复位")
	await _wait_frames(10)
	_check(_level._precepts_scroll.reverse, "起跑时直立字列反向滚动")
	_check(boss.modulate.a > 0.99 and not ghost.is_dormant() and not ghost.is_chasing(),
		"家丁保持实体并留出起跑时间")


func _check_jump_windows() -> void:
	var floor_pos: Vector2 = _body.global_position
	# 保留上一帧地面接触，向上挪出间隙模拟踏空，避开花坑死亡触发器。
	_place_at(floor_pos - Vector2(0, 120))
	await _wait_physics(4)
	Input.action_press(&"jump")
	await _wait_physics(1)
	Input.action_release(&"jump")
	_check(_body.velocity.y < -500.0, "踩空后短时间内仍可起跳")
	await _wait_physics(1)
	Input.action_press(&"jump")
	await _wait_physics(1)
	Input.action_release(&"jump")
	_check(_body.velocity.y > -500.0, "起跳后不能利用宽限再次跳跃")
	await _wait_physics(60)
	_check(_body.is_on_floor(), "过早的按键不会在落地时触发")
	_place_at(floor_pos - Vector2(0, 120))
	await _wait_physics(20)
	_check(not _body.is_on_floor() and _body.velocity.y > 0.0, "落地前仍在下落")
	Input.action_press(&"jump")
	await _wait_physics(1)
	Input.action_release(&"jump")
	await _wait_physics(6)
	_check(_body.velocity.y < 0.0, "落地前轻点并松开也能接跳")
	await _wait_physics(48)


func _place_at(pos: Vector2) -> void:
	_body.global_position = pos
	_body.velocity = Vector2.ZERO


func _ramp_y(x: float) -> float:
	return _top_y(_level.Route.RAMP, x)


func _place(x: float) -> void:
	_body.global_position = Vector2(x, _level.get_floor_y_at(x) - 30.0)
	_body.velocity = Vector2.ZERO


## 从花心和外瓣落下，分别向两侧走，检查脚底是否被局部陡坎挡住。
func _check_lotus_movement() -> void:
	var tops: Array[PackedVector2Array] = _level.get_lotus_post_tops()
	for i in tops.size():
		var top := tops[i]
		var mid := (top[0].x + top[-1].x) * 0.5
		for direction: float in [-1.0, 1.0]:
			for distance: float in [0.0, 75.0]:
				var x := mid - direction * distance
				_place_at(Vector2(x, _top_y(top, mid) - 35.0))
				await _wait_frames(4)
				var landed := await _until(_body.is_on_floor, 35)
				if landed and distance == 0.0 and direction > 0.0:
					await _check_post_sink(i, top, x)
				if landed and distance == 0.0:
					Input.action_press(&"jump")
					await _wait_frames(3)
					Input.action_release(&"jump")
					landed = not _body.is_on_floor() and await _until(_body.is_on_floor, 60)
				var start: float = _body.global_position.x
				var action := &"move_right" if direction > 0.0 else &"move_left"
				Input.action_press(action)
				await _wait_frames(14)
				Input.action_release(action)
				var travel: float = (_body.global_position.x - start) * direction
				_check(landed and travel > 35.0 and _body.is_on_floor(),
					"莲花桩%d，距中心%.0f，向%s起步移动%.1fpx" % [
						i + 1, distance, "右" if direction > 0.0 else "左", travel])


## 踩上莲花桩：连人带桩沉一下再浮回原高，不触发落水；下沉途中起跳不变矮。
func _check_post_sink(index: int, top: PackedVector2Array, x: float) -> void:
	var rest_y := _top_y(top, x)
	var deepest := 0.0
	var stayed := true
	for frame in 72:
		await get_tree().physics_frame
		deepest = maxf(deepest, _body.global_position.y - rest_y)
		stayed = stayed and _body.is_on_floor()
	var settled_offset := absf(_body.global_position.y - rest_y)
	_check(stayed and deepest > 8.0 and deepest < 20.0 and settled_offset < 4.0
		and not _level._is_resetting,
		"莲花桩%d 踩下沉 %.1fpx 后浮回（余差 %.1fpx），人一直站稳" % [
			index + 1, deepest, settled_offset])
	_place_at(Vector2(x, rest_y - 35.0))
	await _wait_frames(4)
	await _until(_body.is_on_floor, 35)
	await _wait_frames(3)
	Input.action_press(&"jump")
	await _until(func() -> bool: return not _body.is_on_floor(), 5)
	var takeoff_speed: float = _body.velocity.y
	Input.action_release(&"jump")
	_check(takeoff_speed <= _body.jump_velocity + 1.0,
		"莲花桩%d 下沉途中起跳速度不打折（%.0f）" % [index + 1, takeoff_speed])
	await _until(_body.is_on_floor, 60)


func _run_ground_section(start_x: float, end_x: float) -> bool:
	_place(start_x)
	# 瞬移后的首帧仍可能带着上一段地面的 on_floor 状态。
	await _wait_frames(2)
	if not await _until(_body.is_on_floor, 60):
		return false
	Input.action_press(&"move_right")
	var reached: bool = await _until(func() -> bool:
		return _body.global_position.x >= end_x or not _body.is_on_floor(), 350)
	Input.action_release(&"move_right")
	return reached and _body.global_position.x >= end_x and _body.is_on_floor()


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:hallway_chase] %s  %s" % ["PASS" if condition else "FAIL", label])


const GAME_FONT_PATH := "res://assets/fonts/汇文明朝体.otf"


## 关卡里每个文字控件实际取到的字体；不是游戏统一字体的列出节点路径。
func _labels_not_in_game_font(root: Node) -> Array[String]:
	var odd: Array[String] = []
	for node in root.find_children("*", "Control", true, false):
		if not (node is Label or node is RichTextLabel or node is Button or node is LineEdit):
			continue
		var font: Font = (node as Control).get_theme_font(&"font")
		if node is RichTextLabel:
			font = (node as Control).get_theme_font(&"normal_font")
		var base: Font = font
		while base is FontVariation and (base as FontVariation).base_font != null:
			base = (base as FontVariation).base_font
		if base == null or base.resource_path != GAME_FONT_PATH:
			odd.append("%s(%s)" % [root.get_path_to(node), base.resource_path if base != null else "null"])
	return odd


## 母亲影子的挣扎循环在 [t0, t1] 秒里往前走了多少格（跨过循环接缝照算）。
func _struggle_advance(shadow, t0: float, t1: float) -> float:
	var total := 0.0
	var last: float = shadow._struggle_frame(t0)
	var t := t0
	while t < t1:
		t = minf(t + 1.0 / 240.0, t1)
		var now: float = shadow._struggle_frame(t)
		total += fposmod(now - last, float(shadow.GRAB_FRAMES))
		last = now
	return total


func _until(cond: Callable, max_frames: int = 600) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return bool(cond.call())


func _wait_frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


## 折线 line 在 x 处的高度；half_width > 0 时取 [x - w, x + w] 里最高的一点
## （玩家碰撞箱是平底的，站在最高处）。
func _top_y(line: PackedVector2Array, x: float, half_width: float = 0.0) -> float:
	var best := INF
	for k in range(1, line.size()):
		var a := line[k - 1]
		var b := line[k]
		if b.x < x - half_width or a.x > x + half_width:
			continue
		for sx in [maxf(a.x, x - half_width), minf(b.x, x + half_width)]:
			var t := clampf((sx - a.x) / maxf(b.x - a.x, 0.001), 0.0, 1.0)
			best = minf(best, lerpf(a.y, b.y, t))
	return best


## 匾额缩放 / 层级 / 判定：判定轮廓跟着画面落下，画面没碰到就不算砸中（2026-12-18）。
## 陷阱相位手动钉住（停掉它的物理帧，不推进也不判定），只看匾额 HitArea 和玩家是否重叠。
func _check_plaque_hit_fairness(trap_a) -> void:
	var plaque = trap_a.get_node("PlaqueVisual")
	var hit: Area2D = plaque.get_hit_area()
	_check(is_equal_approx(plaque.scale.x, 0.85) and is_equal_approx(plaque.scale.y, 0.85),
		"匾额整体缩放 0.85")
	_check(trap_a.hit_area == hit and hit.get_parent() == plaque, "砸中判定用匾额自带的轮廓（同样缩放）")
	_check(plaque.z_index > _body.z_index
		and trap_a.get_index() < _level.get_node("Background").get_index(),
		"匾额画在人物之前，前景栏杆仍在匾额之前")
	var hang_world: float = plaque.HANG_HEIGHT * plaque.scale.y
	_check(hang_world > 240.0 + 1.0, "匾额最高点比原来（240）更高（%.0f）" % hang_world)
	var spawn_pos: Vector2 = _body.global_position
	trap_a.set_physics_process(false)
	var mid_x: float = trap_a.global_position.x
	var floor_y: float = trap_a.global_position.y
	var fall_from: float = trap_a.safe_duration
	var fall_to: float = trap_a.safe_duration + plaque.FALL_SECONDS
	# 自由落体：前半段时间落的距离只有全程的 1/4。
	trap_a.set_cycle_time(fall_from)
	var y0: float = plaque._lift()
	trap_a.set_cycle_time(fall_from + plaque.FALL_SECONDS * 0.5)
	var y_half: float = plaque._lift()
	_check(is_equal_approx(y0, 1.0) and absf(y_half - 0.75) < 0.01, "砸下由慢到快（半程时间只落了 1/4）")
	# 站在匾额正下方：刚开始落时（已是危险相位）匾额在头顶，不算砸中；落到底才算。
	var slams := [0]
	plaque.slammed.connect(func() -> void: slams[0] += 1)
	_body.velocity = Vector2.ZERO
	_body.global_position = Vector2(mid_x, floor_y)
	trap_a.set_cycle_time(fall_from)
	await _wait_physics(3)
	_check(trap_a.is_dangerous() and not hit.overlaps_body(_body), "匾额刚开始落、还在头顶时不算砸中")
	var first_hit_t := -1.0
	var steps := 30
	for i in steps + 1:
		var t: float = fall_from + (fall_to - fall_from) * float(i) / float(steps)
		trap_a.set_cycle_time(t)
		await _wait_physics(2)
		if hit.overlaps_body(_body):
			first_hit_t = t
			break
	trap_a.set_cycle_time(fall_to + 0.05)
	await _wait_physics(2)
	# 匾身最低点（右下角）离地 = lift × 挂起高度；人物高 222，最低点低于头顶才可能碰到。
	var lowest_at_hit: float = -1.0
	if first_hit_t >= 0.0:
		var u: float = (first_hit_t - fall_from) / plaque.FALL_SECONDS
		lowest_at_hit = (1.0 - u * u) * hang_world
	_check(first_hit_t >= 0.0 and lowest_at_hit < 222.0,
		"匾身落到人物头顶以下才算砸中（首次命中时匾底离地 %.0f）" % lowest_at_hit)
	_check(slams[0] == 1, "匾额落地那一刻发一次 slammed（震屏）")
	# 压在地上：匾身左右边缘以外不算，边缘以内（包括左端翘起的那头）算。
	var half: float = 179.0 * 0.85
	for case in [[-half - 45.0, false], [half + 45.0, false], [-half + 20.0, true],
			[half - 20.0, true], [0.0, true]]:
		_body.global_position = Vector2(mid_x + float(case[0]), floor_y)
		await _wait_physics(3)
		_check(hit.overlaps_body(_body) == bool(case[1]),
			"匾额落地时离中线 %.0f：%s" % [case[0], "砸中" if case[1] else "没碰到"])
	_body.global_position = spawn_pos
	await _wait_physics(3)
	_level._passed_trap_a = false # 上面站到匾额右边时会被算成"过了 A"
	trap_a.set_physics_process(true)
	trap_a.reset_trap()


## 击杀自动放完，不需要翻页。
func _check_plaque_kill(ghost, trap_a) -> void:
	var plaque = trap_a.get_node("PlaqueVisual")
	var boss = ghost.get_node("Visual")
	var peak := 0.0
	var crushed_before_hit := false
	var noticed_plaque := false
	var deadline := Time.get_ticks_msec() + 3000 # 演出走真实时间，按毫秒等
	while Time.get_ticks_msec() < deadline:
		peak = maxf(peak, plaque.scripted_lift)
		noticed_plaque = noticed_plaque or (boss.plaque_notice > 0.9 and plaque.scripted_lift > 0.99)
		if boss.crush > 0.3 and not boss.is_hurt():
			crushed_before_hit = true
		if boss.is_hurt():
			break
		await get_tree().process_frame
	_check(is_equal_approx(peak, 1.0), "击毙：匾额从最高处落下（%.2f）" % peak)
	_check(noticed_plaque, "击毙：家丁先抬脸看见悬挂的匾额")
	_check(plaque.z_index > _body.z_index, "击毙演出里匾额仍画在人物之前，盖住家丁")
	_check(crushed_before_hit, "击毙：匾额往下压的同时家丁被压扁")
	var body_center_x: float = ghost.global_position.x + _level.HURT_CAMERA_FOCUS.x * ghost.get_facing()
	_check(absf(body_center_x - trap_a.global_position.x) < 1.0, "击毙：家丁被挪到匾额正下方")
	var rest: float = plaque.scripted_lift
	_check(rest > 0.05 and rest < 0.9 and boss.crush > 0.95,
		"击毙：匾额停在压扁的家丁头顶上（离地比例 %.2f），家丁压扁" % rest)
	var head_x: float = ghost.global_position.x + _level.BOSS_HEAD_X * ghost.get_facing()
	var plaque_bottom: float = rest * plaque.get_hang_height() + plaque.get_bottom_height_at(head_x)
	var head_top: float = (trap_a.global_position.y - ghost.global_position.y) \
		+ _level._boss_top_height() * boss.get_crush_height_ratio(1.0)
	var overlap: float = head_top - plaque_bottom
	_check(overlap > 5.0 and overlap < 40.0, "击毙：匾额压进头顶一小截（%.1fpx）" % overlap)
	var bars = _level.get_node("FrameBars")
	_check(get_tree().paused and not _body.visible and not _level.get_node("UI").visible
		and not _level.get_node("LineArtLayer").visible and bars.gameplay_height < 648.0,
		"击杀时上下收框，隐藏真实玩家和界面")
	var actor: AnimatedSprite2D = _level._kill_actor
	_check(is_equal_approx(actor.material.get_shader_parameter(&"nightmare"), 1.0),
		"匾额镜头中的丽娘保留妖粉烛火")
	var candle: Node2D = _level.get_node("Candle")
	_check(candle.visible and candle._source == actor and candle.global_position.distance_to(
		actor.to_global(actor.offset + Vector2(104, -89))) < 0.01, "终击时烛火切到替身手中")
	var shadow = _level.get_node("Background/Art/Mid/MotherWallShadow")
	_check(is_instance_valid(actor) and actor.visible and actor.global_position.x < plaque.global_position.x
		and absf(actor.global_position.x - _level._kill_stand_x()) < 0.01
		and absf(actor.global_position.x - _body.global_position.x) <= _level.VICTORY_MARK_TOLERANCE + 1.0,
		"击杀时丽娘替身站在匾额左侧的停步点，正好接在停稳的丽娘身上")
	var shot: Camera2D = get_viewport().get_camera_2d()
	_check(shot != null and shot.name == &"PlaqueKillCamera" and ghost.is_visible_in_tree(),
		"固定机位启用，家丁在终击前保持可见")
	_check(not _level.get_node("DialogueBox").is_showing(), "击杀无字幕")
	_check(not shadow._detached and shadow._stand_in == actor
		and shadow._look.get_shader_parameter(&"silhouette") == shadow.GRAB_SHEET
		and is_zero_approx(shadow._grab_frame)
		and shadow._look.get_shader_parameter(&"frame_start") == Vector2.ZERO,
		"终击换成 PSD 关键帧图集，扣住前停在第 1 张")
	var hem: Vector4 = shadow._look.get_shader_parameter(&"hem")
	var hem_contact: Vector2 = shadow.to_global(Vector2(0.0, hem.y))
	_check(absf(hem_contact.y - _level.get_floor_y_at(hem_contact.x) - shadow.GROUND_OVERLAP) < 1.0,
		"墙影裙摆延伸到投影落点的地面")
	var grip := await _until(func() -> bool: return shadow._detached, 100)
	_check(grip and actor.visible, "家丁扣腰后影子脱离跟随，丽娘仍在原处")
	var tweening := await _until(func() -> bool:
		return shadow._grab_frame > 0.0 and shadow._grab_frame < float(shadow.GRAB_STEPS), 60)
	_check(tweening, "扣住后影子从 PSD 第 1 张往第 2 张补间")
	var last_key := float((shadow.GRAB_KEY_COUNT - 1) * shadow.GRAB_STEPS)
	var reached_last := await _until(func() -> bool: return shadow._grab_frame >= last_key, 120)
	var looped := false
	if reached_last:
		looped = await _until(func() -> bool: return shadow._grab_frame < float(shadow.GRAB_STEPS), 120)
	_check(looped, "反复挣扎：播到 PSD 第 4 张后接回第 1 张再来")
	var scene_end: float = _level.KILL_REACH_SECONDS + _level.KILL_DISSOLVE_SECONDS
	var early := _struggle_advance(shadow, shadow.GRIP_SECONDS, shadow.GRIP_SECONDS + 0.6)
	var late := _struggle_advance(shadow, scene_end - 0.6, scene_end)
	_check(late > early * 1.8,
		"前两圈慢、后面越挣越快（扣住后 0.6 秒走 %.0f 格，散完前 0.6 秒走 %.0f 格）" % [early, late])
	var hand_gap: float = boss.get_plaque_grip().distance_to(shadow.waist())
	_check(hand_gap < 8.0, "家丁的手扣在 PSD 参考层画的腰上，不再拖走影子（差 %.1fpx）" % hand_gap)
	var dissolving := await _until(func() -> bool:
		return float(shadow._look.get_shader_parameter(&"dissolve")) > 0.25, 180)
	var bgm: LevelBgm = _level.get_node("Bgm")
	_check(bgm.playing and bgm.is_fading() and bgm.volume_db < bgm.bgm_volume_db - 20.0,
		"家丁散墨时配乐已经很轻，还没断（%.1f dB）" % bgm.volume_db)
	_check(dissolving and boss._ink_material != null and is_equal_approx(
		float(shadow._look.get_shader_parameter(&"dissolve")),
		float(boss._ink_material.get_shader_parameter(&"dissolve"))), "家丁和影子用同一进度散去")
	var frame_at_dissolve: float = shadow._grab_frame
	var still_struggling := await _until(func() -> bool:
		return absf(shadow._grab_frame - frame_at_dissolve) > 1.0, 30)
	_check(still_struggling, "散墨时影子还在挣扎")
	var done := await _until(func() -> bool: return not _level.is_ghost_hurt_scene_active(), 300)
	_check(done and not get_tree().paused and _body.visible and _level.get_node("UI").visible
		and is_equal_approx(bars.gameplay_height, 648.0)
		and _level.get_node("FollowCamera2D").offset == Vector2.ZERO, "自动恢复画面和游戏")
	_check(plaque.scripted_lift < 0.0 and plaque.is_down(), "击毙演出后匾额落回地上")
	_check(not ghost.visible and boss._ink_material.get_shader_parameter(&"dissolve") >= 0.99,
		"家丁散成墨后才结束击杀演出")
	_check(not shadow.visible and shadow._gone and _level._kill_actor == null,
		"家丁和影子一起退场，移除演出替身")
	_check(candle._source == _body.get_node("PlayerVisual/Sprite"), "影子消散后烛火交还玩家")


## 家丁 boss 换进关卡：骨骼画面 + 身体多边形 + 跟着骨骼动的手部圆；
## 用玩家自己的碰撞形状做查询，碰到身体 / 手才算，离开轮廓不算。
func _check_boss_hitbox(ghost) -> void:
	var visual = ghost.get_node("Visual")
	_check(visual.has_method("get_hand_hit_points"), "家丁画面换成骨骼 boss")
	_check(not visual.crawl_enabled, "关卡里 boss 不自己爬，位置由追击逻辑定")
	var body_shape: CollisionPolygon2D = ghost.get_node("BodyShape")
	_check(body_shape.polygon.size() > 20, "身体碰撞是按剪影描的多边形")
	var hands: Array = ghost._hand_shapes
	_check(hands.size() == 10, "十只手各有一个碰撞圆（%d）" % hands.size())
	await _wait_physics(2)
	var points: PackedVector2Array = visual.get_hand_hit_points()
	var max_err := 0.0
	for i in hands.size():
		max_err = maxf(max_err, (hands[i] as Node2D).global_position.distance_to(points[i]))
	# 骨骼在 _process 里动、碰撞在物理帧里跟，最多差一帧的位移。
	_check(max_err < 6.0, "手部碰撞跟着掌心走（偏差 %.2f）" % max_err)
	var player_shape: CollisionShape2D = _body.get_node("CollisionShape2D")
	var origin: Vector2 = ghost.global_position
	# 身体中心、最前面那只手 → 命中；身体右后方很远、身体正上方很高 → 不命中。
	var front := points[0]
	for p in points:
		if p.x < front.x:
			front = p
	var player_half_h: float = 0.0
	if player_shape.shape is CapsuleShape2D:
		player_half_h = (player_shape.shape as CapsuleShape2D).height * 0.5
	elif player_shape.shape is RectangleShape2D:
		player_half_h = (player_shape.shape as RectangleShape2D).size.y * 0.5
	_check(_ghost_overlaps(ghost, player_shape, origin + Vector2(-40, -200)), "碰到身体算抓住")
	_check(_ghost_overlaps(ghost, player_shape, front), "碰到最前面的手算抓住")
	_check(not _ghost_overlaps(ghost, player_shape, front + Vector2(-60, 0)), "离最前面的手 60px 不算")
	_check(not _ghost_overlaps(ghost, player_shape, origin + Vector2(0, -369 - player_half_h - 30)),
		"在 boss 头顶上方不算")
	ghost._set_facing(-1.0)
	_check(visual.scale.x < 0.0 and body_shape.scale.x < 0.0, "往右追时画面和身体碰撞一起镜像")
	await _wait_physics(2)
	points = visual.get_hand_hit_points()
	max_err = 0.0
	for i in hands.size():
		max_err = maxf(max_err, (hands[i] as Node2D).global_position.distance_to(points[i]))
	_check(max_err < 6.0, "镜像后手部碰撞仍跟着掌心（偏差 %.2f）" % max_err)
	ghost._set_facing(1.0)
	_check(visual.scale.x > 0.0 and body_shape.scale.x > 0.0, "转回朝左")


func _ghost_overlaps(ghost, player_shape: CollisionShape2D, at: Vector2) -> bool:
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = player_shape.shape
	q.transform = Transform2D(0.0, at)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.collision_mask = 0xFFFFFFFF
	for hit in get_world_2d().direct_space_state.intersect_shape(q, 64):
		if hit.collider == ghost:
			return true
	return false


func _wait_physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
