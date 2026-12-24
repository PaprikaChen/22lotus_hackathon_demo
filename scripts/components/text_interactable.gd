extends Interactable
## Story prop that carries its own multi-line placeholder text (kept on the
## node, NOT in UI or player scripts). On interact it emits the text; the
## level UI decides how to display it. Reusable for any examine-only prop.

signal text_requested(text: String)
## 说明看完之后丽娘接的话，关卡等对白框关掉再用她的对话框放。
signal thought_requested(text: String)

@export_multiline var display_text: String = ""
## 已经看过当前内容后再调查时放的短版回顾。留空 = 每次都重放 display_text。
## 内容更新（基类 UPDATED）后的第一次仍放 display_text。
@export_multiline var revisit_text: String = ""
## 说明放完后丽娘接着说的话（一行一屏）。留空 = 没有。
@export_multiline var thought_text: String = ""


func _on_interact(_player: Node) -> void:
	if is_revisit() and not revisit_text.is_empty():
		text_requested.emit(revisit_text)
	else:
		text_requested.emit(display_text)
	if not thought_text.is_empty():
		thought_requested.emit(thought_text)
