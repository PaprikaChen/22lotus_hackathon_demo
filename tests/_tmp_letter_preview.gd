extends Node
# 临时：interior_01 里预览竖排信笺（不走剧情、不落 Flag、不存档）。空格推进，R 重看。用完删除。
const DIRECTOR := "res://scenes/levels/interior_01_story_director.gd"
var _level: Node
var _view: VerticalLetterView
var _busy := false
func _ready() -> void:
	_level = (load("res://scenes/levels/interior_01.tscn") as PackedScene).instantiate()
	add_child(_level)
	var player := _level.get_node_or_null("Player")
	var point := _level.get_node_or_null("Props/LetterPoint") as Node2D
	if player != null and point != null:
		player.global_position.x = point.global_position.x
	for _i in 20: await get_tree().physics_frame
	if player != null and player.has_method("lock_input"):
		player.lock_input(&"tmp_letter_preview")
	_view = VerticalLetterView.new(); add_child(_view)
	_play()
func _play() -> void:
	_busy = true
	var c: Dictionary = (load(DIRECTOR) as GDScript).get_script_constant_map()
	await _view.open()
	await _view.show_caption(c["LETTER_INTRO"])
	await _view.show_letter(c["LETTER_TEXT"])
	await _view.show_caption(c["LETTER_CLOSING"])
	await _view.close()
	print("[preview] 读完了，按 R 重看")
	_busy = false
func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_R and not _busy:
		_play()
