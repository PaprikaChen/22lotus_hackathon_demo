extends Node
## 回忆画面里的对白字幕：一句一句放在对话框的下黑边上（`DialogueBox.show_subtitle`），
## 带配音的句子同时放配音，字幕停留时间跟着配音长度走。按 E / 空格 / 鼠标左键
## 提前跳到下一句。
##
## 一句台词是一个 Dictionary：
##   "text"    字幕。空一行（"\n\n"）分成几页依次出，配音按字数比例分给各页。
##   "speaker" 说话人，决定字幕颜色（不显示名字）；有说话人的句子每页加上引号
##             （`quote_dialogue`），空 = 画外旁白，灰色、不加引号。
##   "voice"   AudioStream，可省。
##   "pause"   这句之前先停几秒（不出字），可省。
##   "cue"     这句开始时让回忆画面做的动作（交给 `cue_target.play_cue()`），可省。
##
## 职责边界：只管字幕、配音和跳过。不锁玩家、不开关回忆画面、不写剧情状态。
## 刻意不挂 class_name：新全局类名在编辑器扫描前对 headless 运行不可见。

signal line_started(index: int)
signal finished

@export var dialogue_box_path: NodePath
@export var voice_player_path: NodePath
## 按下其中任一动作跳到下一句（上升沿）。鼠标左键也算。
@export var advance_actions: Array[StringName] = [&"interact", &"ui_accept"]
## 画面亮起后先停这么久再出第一句，让玩家先看画。
@export_range(0.0, 5.0, 0.05) var lead_in_seconds: float = 1.0
## 没有配音的句子：每个字停多久，再夹在最短 / 最长之间。
@export_range(0.02, 1.0, 0.01) var seconds_per_char: float = 0.17
@export_range(0.2, 10.0, 0.1) var min_page_seconds: float = 1.6
@export_range(0.5, 20.0, 0.1) var max_page_seconds: float = 6.0
## 配音放完后字幕再留一会儿。
@export_range(0.0, 3.0, 0.05) var voice_tail_seconds: float = 0.5
## 句与句之间的空白。
@export_range(0.0, 3.0, 0.05) var gap_seconds: float = 0.3
## 每页至少停这么久才响应跳过，防连按一路跳完。
@export_range(0.0, 2.0, 0.05) var min_skip_seconds: float = 0.35
## 说话人 → 字幕颜色；没列到的用白色，空说话人（旁白）用 narration_color。
@export var speaker_colors: Dictionary = {
	"幼年春香": Color(0.80, 0.86, 0.96, 1.0),
}
@export var narration_color: Color = Color(0.72, 0.70, 0.74, 1.0)
## 有说话人的句子加引号（一句分几页时每页各加一对，因为一次只看得到一页）；旁白不加。
@export var quote_dialogue: bool = true
@export var quote_open: String = "“"
@export var quote_close: String = "”"

@onready var _dialogue: Node = get_node_or_null(dialogue_box_path)
@onready var _voice: AudioStreamPlayer = get_node_or_null(voice_player_path) as AudioStreamPlayer

var _playing: bool = false
var _index: int = -1
var _page_text: String = ""
var _advance_requested: bool = false
var _skip_all: bool = false
var _held: bool = true


func is_playing() -> bool:
	return _playing


## 正在放第几句（-1 = 没在放）。
func get_current_index() -> int:
	return _index


## 当前字幕页的文字（测试用）。
func get_current_text() -> String:
	return _page_text


## 跳到下一页（测试 / 别的输入源用；和按键一样受 min_skip_seconds 限制）。
func advance() -> void:
	_advance_requested = true


## 直接放完剩下的所有句子（测试用）。
func skip_all() -> void:
	_skip_all = true
	_advance_requested = true


## 依次放完 `lines`。可以 await。
func play(lines: Array, cue_target: Node = null) -> void:
	if _playing:
		return
	_playing = true
	_skip_all = false
	_advance_requested = false
	_held = true
	await _wait(lead_in_seconds, false)
	for i in lines.size():
		if _skip_all:
			break
		var line: Dictionary = lines[i]
		var pause := float(line.get("pause", 0.0))
		if pause > 0.0:
			await _wait(pause, false)
			if _skip_all:
				break
		_index = i
		var cue := StringName(line.get("cue", &""))
		if cue != &"" and cue_target != null and cue_target.has_method(&"play_cue"):
			cue_target.call(&"play_cue", cue)
		line_started.emit(i)
		await _play_line(line)
		if gap_seconds > 0.0 and i < lines.size() - 1 and not _skip_all:
			await _wait(gap_seconds, false)
	_stop_voice()
	_clear()
	_index = -1
	_playing = false
	finished.emit()


func _play_line(line: Dictionary) -> void:
	var pages := _split_pages(String(line.get("text", "")))
	if pages.is_empty():
		return
	var voice := line.get("voice") as AudioStream
	var voice_seconds := voice.get_length() if voice != null else 0.0
	var total_chars := 0
	for page in pages:
		total_chars += page.length()
	var speaker := String(line.get("speaker", ""))
	var color := _color_for(speaker)
	var quoted := quote_dialogue and not speaker.is_empty()
	if voice != null and _voice != null:
		_voice.stream = voice
		_voice.play()
	for p in pages.size():
		var seconds: float
		if voice_seconds > 0.0:
			seconds = voice_seconds * float(pages[p].length()) / float(maxi(total_chars, 1))
			if p == pages.size() - 1:
				seconds += voice_tail_seconds
			seconds = maxf(seconds, min_page_seconds * 0.6)
		else:
			seconds = clampf(pages[p].length() * seconds_per_char, min_page_seconds, max_page_seconds)
		_show(_quote(pages[p]) if quoted else pages[p], seconds, color)
		var skipped := await _wait(seconds, true)
		if _skip_all:
			break
		if skipped and p == pages.size() - 1:
			break
	_stop_voice()
	_clear()


## 等 `seconds` 秒；`skippable` 时按跳过键提前返回 true。
func _wait(seconds: float, skippable: bool) -> bool:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()
		var pressed := _is_advance_pressed()
		var edge := pressed and not _held
		_held = pressed
		if _skip_all:
			return true
		if skippable and t >= min_skip_seconds and (edge or _advance_requested):
			_advance_requested = false
			return true
	if not skippable:
		_advance_requested = false
	return false


func _is_advance_pressed() -> bool:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return true
	for action: StringName in advance_actions:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			return true
	return false


func _show(text: String, seconds: float, color: Color) -> void:
	_page_text = text
	if _dialogue == null or not _dialogue.has_method(&"show_subtitle"):
		return
	if _dialogue.has_method(&"clear_subtitle"):
		_dialogue.call(&"clear_subtitle")
	# 多给一点时间：真正收字幕由这里控制，免得对话框自己先收掉闪一下。
	_dialogue.call(&"show_subtitle", text, seconds + 1.0, 0, color)


func _clear() -> void:
	_page_text = ""
	if _dialogue != null and _dialogue.has_method(&"clear_subtitle"):
		_dialogue.call(&"clear_subtitle")


func _stop_voice() -> void:
	if _voice != null:
		_voice.stop()
		_voice.stream = null


func _color_for(speaker: String) -> Color:
	if speaker.is_empty():
		return narration_color
	if speaker_colors.has(speaker):
		return speaker_colors[speaker]
	return Color.WHITE


## 包一对引号；已经自带引号的不重复加。
func _quote(page: String) -> String:
	if page.begins_with(quote_open):
		return page
	return quote_open + page + quote_close


static func _split_pages(text: String) -> PackedStringArray:
	var pages := PackedStringArray()
	for raw in text.split("\n\n"):
		var page := raw.strip_edges()
		if not page.is_empty():
			pages.append(page)
	return pages
