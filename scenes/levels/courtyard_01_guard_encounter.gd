extends RefCounted
## courtyard_01 箱子塌掉后的家丁事件：墙外家丁听见动静，限时二选一。
## 只有「学猫叫」能过（前面的野猫一幕埋了伏笔）。
##
## 只负责「问 + 限时 + 选完的那几句反应」，返回过没过。成功之后写什么 Flag、
## 失败了怎么重来，都由 StoryDirector 决定。走关卡共用的 DialogueBox：
## `ask()` 先显示问话，玩家推进后才进入选择态，**倒计时从进入选择态开始算**，
## 到点还没选就当作「不作声」。
##
## 文案按 2026-12-24 的《游戏文本整理》。

const SPEAKER_GUARD := "家丁"
const SPEAKER_LINIANG := "丽娘"
const OPTIONS := ["学猫叫", "不作声"]
const CHOICE_MEOW := 0
const CHOICE_SILENT := 1

const CAT_HINT := "（草丛里，传来一声细细的猫叫。）"
const GUARD_QUESTION := "“什么声音！谁在里面！”"
const MEOW_LINE := "“喵……喵呜——”"
## 选完之后的几句：[说话人, 台词]。
const REACTIONS := {
	CHOICE_MEOW: [
		["家丁甲", "“嗐，又是那只野猫。”"],
		["家丁乙", "“这边墙外也得派人守着。”"],
	],
	CHOICE_SILENT: [
		["家丁甲", "“不对，分明有动静……”"],
		["家丁乙", "“会不会是小姐？刚才小姐院子那边巡逻的说小姐不见了！”"],
		["家丁甲", "“走！进去看看！”"],
		[SPEAKER_LINIANG, "糟了！"],
	],
}

var _dialogue: Node
var _tree: SceneTree
## 每问一次加一；过期的倒计时看到序号对不上就什么都不做。
var _serial: int = 0


func _init(dialogue: Node, tree: SceneTree) -> void:
	_dialogue = dialogue
	_tree = tree


## 跑一轮。`with_hint` = 已经被抓过一次，先给一声猫叫提示。返回是否过关。
func run(timeout_seconds: float, with_hint: bool) -> bool:
	if _dialogue == null or not _dialogue.has_method("ask"):
		return true
	if with_hint:
		await _say(CAT_HINT, "")
	_serial += 1
	_start_timeout(_serial, timeout_seconds)
	var choice: int = int(await _dialogue.call(
		"ask", GUARD_QUESTION, PackedStringArray(OPTIONS), null, SPEAKER_GUARD))
	_serial += 1  # 作废还在等的倒计时
	if choice == CHOICE_MEOW:
		await _say(MEOW_LINE, SPEAKER_LINIANG)
	for line: Array in REACTIONS.get(choice, REACTIONS[CHOICE_SILENT]):
		await _say(line[1], line[0])
	return choice == CHOICE_MEOW


func _start_timeout(serial: int, seconds: float) -> void:
	# 等到真正进入选择态再开始计时；对话框没了或者已经换了一轮就放弃。
	while serial == _serial and is_instance_valid(_dialogue) and not _dialogue.call("is_choosing"):
		await _tree.process_frame
	if serial != _serial or not is_instance_valid(_dialogue):
		return
	await _tree.create_timer(seconds).timeout
	if serial == _serial and is_instance_valid(_dialogue) and _dialogue.call("is_choosing"):
		_dialogue.call("select_choice", CHOICE_SILENT)


func _say(text: String, speaker: String) -> void:
	_dialogue.call("show_text", text, null, speaker)
	await Signal(_dialogue, &"closed")
