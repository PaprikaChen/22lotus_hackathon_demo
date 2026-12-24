extends Node
## 坠墙真相 + 灵堂的冒烟测试：PSD 25 帧按顺序放完（第 24 帧是黑屏）；开头重放假回忆；第一次故障时音乐
## 卡住、褪色后断掉、再也不响（自己放的、从外面接过来的都一样）；墙空了才有闷响；灵堂停下来等 `release()`；六声木鱼灭六点烛光；提前读图不越积越多；
## 放完 / 中途跳过 / 等台词时跳过都全部放掉。自动退出（退出码 = 失败数）。
## 开窗跑并带 `-- --out=<目录>`：按原速放，每一步存一张截图，灵堂多存几张。

const SCRIPT := preload("res://scripts/narrative/mother_wall_truth_cutscene.gd")

var _pass_count := 0
var _fail_count := 0
var _out := ""
var _frames_seen: Array[int] = []
var _fell_after: int = -1
var _music_at: Dictionary = {}
var _step_msec: Dictionary = {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	_run.call_deferred()


func _run() -> void:
	await _frames(5)
	var windowed := DisplayServer.get_name() != "headless"
	var truth: Cutscene = SCRIPT.new()
	truth.lock_player = false
	truth.wait_for_release = true
	add_child(truth)
	truth.playback_speed = 1.0 if windowed else 8.0
	truth.frame_shown.connect(_on_frame.bind(truth))
	truth.body_fell.connect(func() -> void: _fell_after = _frames_seen[-1])
	var state := {"done": false, "mourning": false, "held": 0, "slow": 0.0}
	truth.finished.connect(func() -> void: state.done = true)
	truth.mourning_shown.connect(func() -> void: state.mourning = true)
	var start := Time.get_ticks_msec()
	truth.play()
	while not state.mourning and Time.get_ticks_msec() - start < 60000:
		await get_tree().process_frame
		state.held = maxi(state.held, truth.get_held_texture_count())
		state.slow = maxf(state.slow, get_process_delta_time())
	_check(state.mourning, "放到灵堂，发 mourning_shown")
	_check(truth.get_lit_flame_count() == 6, "灵堂六点烛光都亮着")
	_check((truth.get(&"_bell") as AudioStreamPlayer).playing, "灵堂出现时钟响了，余音还在")
	_check((truth.get(&"_stage") as Node).has_node(^"PaperCoins"), "灵堂里飘着纸钱")
	var censer: Node = truth.get(&"_stage").get_node(^"Censer")
	_check((censer.get(&"unlit_texture") as Texture2D).resource_path.ends_with("interior_01/room/censer.png")
		and not censer.call(&"is_graded") and censer.call(&"is_smoking"), "灵堂里是和主屋同一只黑白香炉，冒着烟")
	var coins: CanvasItem = truth.get(&"_stage").get_node(^"PaperCoins")
	_check(coins.get_index() > censer.get_index() and coins.modulate == Color.WHITE, "纸钱飘在香炉前面，烛都亮着时是原来的颜色")
	await _shot("mourning_line")
	await _wait(0.5)
	_check(not state.done and truth.get_lit_flame_count() == 6, "没 release 之前停在灵堂")
	truth.release()
	var flames: Array[int] = []
	var darkest := 1.0
	while not state.done and Time.get_ticks_msec() - start < 90000:
		await get_tree().process_frame
		var lit: int = truth.get_lit_flame_count()
		if is_instance_valid(coins):
			darkest = minf(darkest, coins.modulate.r)
		if truth.is_showing_picture() and (flames.is_empty() or flames[-1] != lit):
			flames.append(lit)
			if lit in [3, 0]:
				_shot_later("mourning_%d" % lit, 0.7)
				if lit == 0:
					_shot_later("mourning_ember", 2.6)
	_check(state.done, "放完发 finished")
	_check(flames == [5, 4, 3, 2, 1, 0], "一声木鱼灭一点烛光（%s）" % str(flames))
	_check(darkest < 0.1, "烛火灭完，纸钱也跟着暗下去（%.2f）" % darkest)
	var expected: Array[int] = [0, 0, 0, 0, 0, 0, 1, 2, 3, 4, 1]
	expected.append_array(range(5, 24))
	expected.append(25)
	_check(_frames_seen == expected, "先重放假回忆，再按 PSD 顺序放（%s）" % str(_frames_seen))
	_check(_fell_after == 23, "墙空了才有闷响")
	_check(_check_music(), "第一次花屏为止有音乐，过了就停，回到夕阳、第二次花屏、灵堂都没有")
	_check(state.held <= 8, "提前读图没有越积越多（最多 %d 张）" % state.held)
	print("[TEST:wall_truth] INFO  %.1f s, slowest frame %.0f ms" % [
		(Time.get_ticks_msec() - start) / 1000.0, state.slow * 1000.0])
	if windowed:
		var late: Array[String] = []
		for i: int in range(1, _step_msec.size()):
			if truth.get_psd_frame(i - 1) in range(2, 8) or truth.get_psd_frame(i - 1) in range(10, 16):
				late.append("%d:%d" % [truth.get_psd_frame(i - 1), _step_msec[i] - _step_msec[i - 1]])
		print("[TEST:wall_truth] INFO  glitch frames held (ms) ", late)
	await _frames(5)
	_check_released(truth, "放完")

	# --- 中途跳过 / 等台词时跳过 ---
	_out = ""  # 下面是快进，别把原速的截图盖掉
	truth.playback_speed = 20.0
	for when: String in ["mid", "waiting"]:
		state.done = false
		state.mourning = false
		truth.play()
		if when == "mid":
			await _frames(20)
		else:
			while not state.mourning:
				await get_tree().process_frame
		truth.skip()
		await _frames(5)
		_check(state.done, "%s 跳过发 finished" % when)
		_check_released(truth, "%s 跳过" % when)

	# --- 音乐从前面的演出接过来 ---
	var borrowed := AudioStreamPlayer.new()
	borrowed.stream = truth.music
	add_child(borrowed)
	borrowed.play(30.0)
	truth.use_music(borrowed)
	truth.wait_for_release = false
	truth.playback_speed = 8.0
	_music_at.clear()
	state.done = false
	truth.play()
	await _until_msec(func() -> bool: return _music_at.has(0), 5000)
	_check(borrowed.get_playback_position() >= 29.0, "接过来的音乐不从头放（%.1f s）" % borrowed.get_playback_position())
	await _until_msec(func() -> bool: return state.done, 30000)
	_check(state.done and _check_music(), "接过来的音乐也在第一次花屏之后停，再没响过")
	_check(is_instance_valid(borrowed) and not borrowed.playing, "演完不删别人的播放器")
	borrowed.play()
	truth.play()
	await _frames(10)
	truth.skip()
	_check(not borrowed.playing, "中途跳过：接过来的音乐一起停")

	print("[TEST:wall_truth] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


## 第 1–7 帧（她嘴角那一扬 + 第一次花屏）有音乐，第 8 帧往后每一帧都没有。
func _check_music() -> bool:
	for number: int in range(0, 24) + [25]:
		if _music_at.get(number) != (number < 8):
			print("[TEST:wall_truth] INFO  music at %d: %s" % [number, _music_at.get(number)])
			return false
	return true


func _until_msec(condition: Callable, limit: int) -> void:
	var start := Time.get_ticks_msec()
	while not condition.call() and Time.get_ticks_msec() - start < limit:
		await get_tree().process_frame


func _check_released(truth: Cutscene, label: String) -> void:
	_check(not truth.is_showing_picture() and truth.get_held_texture_count() == 0
		and not ResourceLoader.has_cached(truth.TRUTH_DIR + "mourning.png"), "%s：贴图全部放掉" % label)


func _on_frame(step: int, truth: Cutscene) -> void:
	var number: int = truth.get_psd_frame(step - 1)
	_frames_seen.append(number)
	_step_msec[step - 1] = Time.get_ticks_msec()
	_record_music.call_deferred(number, truth)
	if number in [8, 16, 1]:
		_shot_later("%02d_psd%02d_pushed" % [step, number], 1.5)
	if number != 25:
		_shot("%02d_psd%02d" % [step, number])


func _record_music(number: int, truth: Cutscene) -> void:
	_music_at[number] = truth.is_music_playing()


func _shot_later(label: String, seconds: float) -> void:
	await _wait(seconds)
	await _shot(label)


func _shot(label: String) -> void:
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.resize(736, 414)
	image.save_jpg("%s/%s.jpg" % [_out, label])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:wall_truth] %s  %s" % ["PASS" if condition else "FAIL", label])


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
