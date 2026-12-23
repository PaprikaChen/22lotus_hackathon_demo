extends Node
## 调试工具：c03 回程墙下「被家丁发现」过场的逐帧截图（给用户看效果 / 调参对比）。
##
## 从「箱子已拼好、站上去」开始走真实流程（扒墙 → 心声 → 闪一下冒一批家丁、挤满 → 台词 → 摔下 → 黑幕），
## 对白自动翻页；过场开始后按固定帧率把画面存成 PNG 序列，黑下来再多录一会儿就退出。
## 无头模式不渲染，必须开窗跑：
##
##   Godot --path D:/22lotus res://tests/helpers/capture_servant_crowd.tscn \
##       -- --out=C:/some/dir --fps=12 [--scale=0.5] [--seed=22] [--count=30] [--from=climb]
##
## 默认从家丁过场开始录；`--from=climb` 从站上箱子前半秒开始录（看换背影、扒墙）。
##
## 帧存成 <out>/frame_0000.png …；合成动图用 ffmpeg 或 PIL。
## 不碰存档：没有活动存档槽，SaveManager 不写盘。

const C03 := "res://scenes/levels/courtyard_03.tscn"
const FLAGS_ON: Array[StringName] = [
	&"courtyard_03.lanterns_changed",
	&"courtyard_03.incense_memory_finished",
	&"courtyard_03.box_assembled",
]
const FLAGS_OFF: Array[StringName] = [
	&"courtyard_03.wall_attempt_finished",
	&"courtyard_03.incense_memory_return_pending",
]
## 对白显示多久再翻页（秒）。
const LINE_SECONDS := 1.6
## 黑下来之后再录多久。
const TAIL_SECONDS := 0.6

var _out_dir := ""
var _fps := 12.0
var _scale := 0.5
var _recording := false
var _done_at := -1.0
var _clock := 0.0
var _next_shot := 0.0
var _frame := 0
var _line_shown_at := -1.0
var _dialogue: Node = null
var _crowd: Node = null
var _last_heads := 0


func _ready() -> void:
	var args := _parse_args()
	_out_dir = String(args.get("out", "user://servant_crowd"))
	_fps = float(args.get("fps", "12"))
	_scale = float(args.get("scale", "0.5"))
	DirAccess.make_dir_recursive_absolute(_out_dir)
	WorldTimeManager.reset_state()
	for flag in FLAGS_OFF:
		StoryFlagManager.clear_flag(flag)
	for flag in FLAGS_ON:
		StoryFlagManager.set_flag(flag)
	StoryFlagManager.set_flag(&"courtyard_03.wall_memory_seen", true, false)  # 跳过 6 秒的记忆

	var level := (load(C03) as PackedScene).instantiate()
	add_child(level)
	for i in 4:
		await get_tree().physics_frame
	var crowd := level.get_node("Cutscenes/ServantCrowd")
	_crowd = crowd
	if args.has("seed"):
		crowd.set(&"random_seed", int(args["seed"]))
	if args.has("count"):
		crowd.set(&"head_count", int(args["count"]))
	crowd.connect(&"started", func() -> void: _recording = true)
	var director := level.get_node("StoryDirector")
	director.connect(&"wall_attempt_completed", func() -> void: _done_at = _clock)
	_dialogue = level.get_node("DialogueBox")
	_dialogue.connect(&"line_shown", func(line: String) -> void:
		if _recording:
			print("[CAPTURE] line at frame %d: %s" % [_frame, line]))  # 对音效用（配笑声的时间点）
	var player := level.get_node("Player") as Node2D
	player.global_position = Vector2(6950.0, 559.0)
	for i in 30:  # 等相机跟过来、灯笼挪好
		await get_tree().process_frame
	if String(args.get("from", "crowd")) == "climb":
		_recording = true
		await get_tree().create_timer(0.5).timeout
	director.call(&"_run_wall_attempt")


func _process(delta: float) -> void:
	_clock += delta
	_pump_dialogue()
	if not _recording:
		return
	if _clock >= _next_shot:
		_next_shot = _clock + 1.0 / _fps
		_shoot()
	if _done_at >= 0.0 and _clock - _done_at >= TAIL_SECONDS:
		_recording = false
		print("[CAPTURE] servant_crowd: %d frames -> %s" % [_frame, ProjectSettings.globalize_path(_out_dir)])
		get_tree().quit(0)


func _pump_dialogue() -> void:
	if _dialogue == null or not bool(_dialogue.call(&"is_showing")):
		_line_shown_at = -1.0
		return
	if _line_shown_at < 0.0:
		_line_shown_at = _clock
	elif _clock - _line_shown_at >= LINE_SECONDS:
		_dialogue.call(&"advance")
		_line_shown_at = _clock  # 打字机没打完时 advance 只是补全，再等一轮


func _shoot() -> void:
	var image := get_viewport().get_texture().get_image()
	if not is_equal_approx(_scale, 1.0):
		image.resize(int(image.get_width() * _scale), int(image.get_height() * _scale),
			Image.INTERPOLATE_BILINEAR)
	image.save_png("%s/frame_%04d.png" % [_out_dir, _frame])
	if _crowd != null:  # 每多一批脑袋记一行帧号，挑关键帧用
		var heads := int(_crowd.call(&"get_head_count"))
		if heads != _last_heads:
			_last_heads = heads
			print("[CAPTURE] frame %d: %d heads" % [_frame, heads])
	_frame += 1


func _parse_args() -> Dictionary:
	var out: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--") or not arg.contains("="):
			continue
		var parts := arg.substr(2).split("=", true, 1)
		out[parts[0]] = parts[1]
	return out
