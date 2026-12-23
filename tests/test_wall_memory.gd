extends Node
## c03 墙头假回忆（逐帧动画）的冒烟测试：17 帧按顺序放完；内存里只留当前帧和下一帧；
## 放完 / 中途跳过都全部放掉。自动退出（退出码 = 失败数）。
## 开窗跑并带 `-- --out=<目录>`：每帧存一张截图，并打印显存峰值。

const SCRIPT := preload("res://scripts/narrative/mother_wall_memory_cutscene.gd")

var _pass_count := 0
var _fail_count := 0
var _out := ""
var _shown: Array[int] = []
var _held_peak := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	_run.call_deferred()


func _run() -> void:
	await _frames(5)
	var windowed := DisplayServer.get_name() != "headless"
	var before := _texture_mb()
	var memory: Cutscene = SCRIPT.new()
	memory.lock_player = false
	add_child(memory)
	_check(memory.frame_seconds.size() == memory.FRAMES.size(), "每一帧都有停留时间")
	memory.playback_speed = 1.0 if windowed else 10.0
	memory.frame_shown.connect(_on_frame.bind(memory))
	var done := [false]
	memory.finished.connect(func() -> void: done[0] = true)
	var peak := before
	var worst := 0.0
	var start := Time.get_ticks_msec()
	memory.play()
	while not done[0] and Time.get_ticks_msec() - start < 30000:
		await get_tree().process_frame
		_held_peak = maxi(_held_peak, memory.get_held_texture_count())
		peak = maxf(peak, _texture_mb())
		worst = maxf(worst, get_process_delta_time())
	print("[TEST:wall_memory] INFO  played %.1f s, texture memory +%.1f MB at peak, slowest frame %.0f ms" % [
		(Time.get_ticks_msec() - start) / 1000.0, peak - before, worst * 1000.0])
	_check(done[0], "放完发 finished")
	_check(_shown == range(1, 18), "17 帧按顺序各放一次")
	_check(_held_peak <= 5, "同时最多握着底图 + 两帧（实际 %d 张）" % _held_peak)
	await _frames(5)
	_check(not memory.is_showing_picture() and memory.get_held_texture_count() == 0, "放完全部放掉")
	_check(not ResourceLoader.has_cached(memory.ART_DIR + "figure_05.png")
		and not ResourceLoader.has_cached(memory.ART_DIR + "backdrop.png"), "贴图没有留在缓存里")
	if windowed:
		_check(_texture_mb() - before < 1.0, "显存回到放之前")

	done[0] = false
	memory.play()
	await _frames(12)
	memory.skip()
	await _frames(5)
	_check(done[0] and not memory.is_showing_picture() and memory.get_held_texture_count() == 0,
		"中途跳过也全部放掉")

	print("[TEST:wall_memory] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _on_frame(number: int, memory: Cutscene) -> void:
	_shown.append(number)
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		return
	if number == 1:  # 第一帧还在亮起
		await get_tree().create_timer(memory.fade_in_seconds + 0.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/wall_%02d.png" % [_out, number])


func _texture_mb() -> float:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
	else:
		_fail_count += 1
	print("[TEST:wall_memory] %s  %s" % ["PASS" if condition else "FAIL", label])


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
