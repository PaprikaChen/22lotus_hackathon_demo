extends Node
## 竖排信笺（VerticalLetterView）的 headless 回归；输出 `[TEST:vertical_letter] PASS/FAIL`，跑完自动退出。
## 覆盖：分段、分列与避头标点、1472×828 下 interior_01 那封信放得下且留有空白列、
## 逐段浮现 + 空格推进、旁白位置、收起；interior_01 的 Director 默认用竖排信笺。

const INTERIOR_01_DIRECTOR: String = "res://scenes/levels/interior_01_story_director.gd"

var _pass_count: int = 0
var _fail_count: int = 0


func _ready() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if condition:
		_pass_count += 1
		print("[TEST:vertical_letter] PASS  %s" % label)
	else:
		_fail_count += 1
		print("[TEST:vertical_letter] FAIL  %s" % label)


func _frames(n: int) -> void:
	for _i: int in n:
		await get_tree().process_frame


func _run() -> void:
	print("[TEST:vertical_letter] --- start ---")
	var paras: PackedStringArray = VerticalLetterView.split_paragraphs("\n\n甲乙\n丙\n\n\n丁\n\n")
	_check(paras == PackedStringArray(["甲乙丙", "丁"]), "空行分段、段内换行并起来、首尾空行忽略")
	var cols: PackedStringArray = VerticalLetterView.split_columns("一二三，四五六。", 3)
	_check(cols == PackedStringArray(["一二三，", "四五六。"]), "列首遇到标点挂到上一列末尾")
	_check(VerticalLetterView.split_columns("一二三四五", 2).size() == 3, "按每列字数切列")
	_check(VerticalLetterView.split_columns("一二三——", 3) == PackedStringArray(["一二", "三——"]),
		"破折号不打头：带上一列最后一个字下来")
	_check(VerticalLetterView.split_columns("一二三——", 4) == PackedStringArray(["一二", "三——"]),
		"双破折号不会拆到两列")

	var view: VerticalLetterView = VerticalLetterView.new()
	view.fade_duration = 0.0
	view.reveal_duration = 0.0
	view.min_hold_time = 0.0
	add_child(view)
	await _frames(1)

	var letter: String = (load(INTERIOR_01_DIRECTOR) as GDScript).get_script_constant_map()["LETTER_TEXT"]
	var usage: Vector2i = view.layout_for(Vector2(1472, 828), letter)
	_check(usage.x <= usage.y, "1472×828 下整封信放得进信纸（%d / %d 列）" % [usage.x, usage.y])
	_check(usage.y - usage.x >= 3, "信纸左边留有空白列（没写完）")
	_check(view.get_layout_font_size() >= 20, "字号没有被压得太小（%d）" % view.get_layout_font_size())

	var intro: String = "架子挪开后出现了一个暗格，里面放着一封信。\n信上的墨迹有深有浅，看上去像是很多个日子慢慢写的。"
	var steps: Array[int] = [0]
	var flow: Callable = func() -> void:
		await view.open()
		await view.show_caption(intro)
		await view.show_letter("一\n\n二\n\n三")
		await view.show_caption("收尾")
		await view.close()
		steps[0] = -1
	flow.call()
	await _frames(2)
	_check(view.is_showing() and view.get_caption_text() == intro and not view.is_paper_visible(),
		"先在压暗的屋里出开场旁白，信纸还没出来")
	var caption: Label = view.get_node("Root/Caption") as Label
	_check(caption.size.y <= view.get_viewport().get_visible_rect().size.y + 1.0,
		"旁白没有被自动换行撑出屏幕")
	view.advance()
	await _frames(2)
	_check(view.is_paper_visible() and view.get_revealed_count() == 1, "推进后铺开信纸，第一段浮现")
	view.advance()
	await _frames(2)
	_check(view.get_revealed_count() == 2, "再推进浮现第二段")
	view.advance()
	await _frames(2)
	_check(view.get_revealed_count() == 3 and view.get_paragraph_count() == 3, "第三段浮现，前面的段落还在")
	view.advance()
	await _frames(2)
	_check(view.get_caption_text() == "收尾" and view.is_paper_visible(), "收尾旁白出现时信纸仍在")
	view.advance()
	await _frames(3)
	_check(not view.is_showing() and steps[0] == -1, "最后推进收起信纸，流程结束")

	var director: Node = (load(INTERIOR_01_DIRECTOR) as GDScript).new()
	_check(director.get("use_vertical_letter") == true, "interior_01 默认用竖排信笺")
	director.free()

	print("[TEST:vertical_letter] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	if DisplayServer.get_name() == "headless":
		get_tree().quit(_fail_count)
