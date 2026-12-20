extends Node
## Test scene: player settings (GameSettings) + the main-menu settings panel.
## Fully automated ([TEST:settings] lines).
##
## Backs up / restores the real user://settings.json so running the test never
## changes the player's volume or language.
##
## Covers: defaults without a file, volume applies to the Master bus and
## persists, mute at 0, clamping, bad file values fall back, English is
## rejected while unavailable, and in MainMenu: the 设置 strip opens the panel,
## the slider drives the volume, Esc / 返回 / clicking outside close it and
## focus returns to the strip.

const GameSettings := preload("res://scripts/globals/game_settings.gd")
const MAIN_MENU_SCENE := preload("res://scenes/ui/MainMenu.tscn")
const SETTINGS_PATH: String = "user://settings.json"

var _pass_count: int = 0
var _fail_count: int = 0
var _had_settings: bool = false
var _settings_text: String = ""


func _ready() -> void:
	_run_self_test.call_deferred()


func _check(cond: bool, label: String) -> void:
	if cond:
		_pass_count += 1
		print("[TEST:settings] PASS  %s" % label)
	else:
		_fail_count += 1
		print("[TEST:settings] FAIL  %s" % label)


func _run_self_test() -> void:
	print("[TEST:settings] --- self-test start (settings.json backed up) ---")
	_backup_settings()

	_test_game_settings()
	await _test_main_menu()

	_restore_settings()
	print("[TEST:settings] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	if DisplayServer.get_name() == "headless":
		get_tree().quit(_fail_count)


func _test_game_settings() -> void:
	var bus := AudioServer.get_bus_index(GameSettings.MASTER_BUS)
	_remove_settings_file()
	GameSettings.load_and_apply()
	_check(is_equal_approx(GameSettings.master_volume, 1.0), "no file -> volume 100%")
	_check(GameSettings.locale == GameSettings.LOCALE_ZH, "no file -> locale zh")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(bus), 0.0)
		and not AudioServer.is_bus_mute(bus), "default volume leaves Master at 0 dB, unmuted")
	_check(TranslationServer.get_locale().begins_with("zh"), "TranslationServer locale is zh")

	GameSettings.set_master_volume(0.5)
	_check(absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.5)) < 0.01,
		"volume 0.5 -> Master at %.2f dB" % linear_to_db(0.5))
	_check(FileAccess.file_exists(SETTINGS_PATH), "changing volume writes settings.json")

	GameSettings.master_volume = 1.0
	GameSettings.load_and_apply()
	_check(is_equal_approx(GameSettings.master_volume, 0.5), "volume persists across reload")

	GameSettings.set_master_volume(0.0)
	_check(AudioServer.is_bus_mute(bus), "volume 0 mutes Master")
	GameSettings.set_master_volume(3.0)
	_check(is_equal_approx(GameSettings.master_volume, 1.0) and not AudioServer.is_bus_mute(bus),
		"volume clamps to 1.0 and unmutes")

	_check(not GameSettings.set_locale(GameSettings.LOCALE_EN), "set_locale(en) rejected")
	_check(GameSettings.locale == GameSettings.LOCALE_ZH, "locale stays zh after rejected en")

	_write_settings_raw('{"master_volume": "loud", "locale": "en"}')
	GameSettings.load_and_apply()
	_check(is_equal_approx(GameSettings.master_volume, 1.0), "non-numeric volume falls back to 100%")
	_check(GameSettings.locale == GameSettings.LOCALE_ZH, "saved unavailable locale falls back to zh")

	_write_settings_raw("{ not json")
	GameSettings.load_and_apply()
	_check(is_equal_approx(GameSettings.master_volume, 1.0), "corrupt file falls back to defaults")


func _test_main_menu() -> void:
	_write_settings_raw('{"master_volume": 0.7, "locale": "zh"}')
	var snap_before := get_viewport().gui_snap_controls_to_pixels
	var menu := MAIN_MENU_SCENE.instantiate() as Control
	add_child(menu)
	await get_tree().process_frame

	_check(not get_viewport().gui_snap_controls_to_pixels,
		"MainMenu turns off control pixel snapping (breathing strips don't jitter)")
	_check(is_equal_approx(GameSettings.master_volume, 0.7), "MainMenu applies saved volume on ready")
	var settings_button := menu.get_node(^"MenuButtons/SettingsButton") as Button
	var exit_button := menu.get_node(^"MenuButtons/ExitButton") as Button
	var panel := menu.get_node(^"SettingsPanel") as Control
	var slider := panel.get_node(^"%VolumeSlider") as HSlider
	var value_label := panel.get_node(^"%VolumeValue") as Label
	var english := panel.get_node(^"%EnglishButton") as Button
	var chinese := panel.get_node(^"%ChineseButton") as Button
	var back := panel.get_node(^"%BackButton") as Button

	_check(menu.get_node_or_null(^"OptionArt/Settings") != null, "设置 strip art exists")
	_check(not panel.visible, "settings panel hidden at start")
	_check(exit_button.get_node_or_null(exit_button.focus_neighbor_right) == settings_button,
		"→ from 退出游戏 goes to 设置")
	_check(settings_button.get_node_or_null(settings_button.focus_neighbor_left) == exit_button,
		"← from 设置 goes to 退出游戏")

	settings_button.pressed.emit()
	await get_tree().process_frame
	_check(panel.visible, "设置 strip opens the panel")
	_check(slider.has_focus(), "panel focuses the volume slider")
	_check(is_equal_approx(slider.value, 0.7) and value_label.text == "70",
		"slider shows saved volume (70)")
	_check(english.disabled and english.focus_mode == Control.FOCUS_NONE,
		"English button disabled and unfocusable")
	_check(chinese.button_pressed, "中文 selected")
	_check(panel.get_node_or_null(^"%BackButton") != null
		and slider.get_node_or_null(slider.focus_neighbor_top) == back,
		"focus wraps inside the panel (slider ↑ -> 返回)")

	slider.value = 0.3
	_check(is_equal_approx(GameSettings.master_volume, 0.3) and value_label.text == "30",
		"moving the slider sets volume to 30")

	english.pressed.emit()
	_check(GameSettings.locale == GameSettings.LOCALE_ZH and chinese.button_pressed,
		"pressing English keeps 中文")

	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	Input.parse_input_event(cancel)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not panel.visible, "Esc closes the panel")
	_check(settings_button.has_focus(), "focus returns to 设置 after closing")

	settings_button.pressed.emit()
	await get_tree().process_frame
	back.pressed.emit()
	_check(not panel.visible, "返回 closes the panel")

	settings_button.pressed.emit()
	await get_tree().process_frame
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	panel._gui_input(click)
	_check(not panel.visible, "clicking outside the panel closes it")

	menu.queue_free()
	await get_tree().process_frame
	_check(get_viewport().gui_snap_controls_to_pixels == snap_before,
		"leaving MainMenu restores pixel snapping")


func _backup_settings() -> void:
	_had_settings = FileAccess.file_exists(SETTINGS_PATH)
	if _had_settings:
		var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
		_settings_text = f.get_as_text()
		f.close()


func _restore_settings() -> void:
	if _had_settings:
		_write_settings_raw(_settings_text)
	else:
		_remove_settings_file()
	GameSettings.load_and_apply()


func _write_settings_raw(text: String) -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _remove_settings_file() -> void:
	for path in [SETTINGS_PATH, SETTINGS_PATH + ".tmp", SETTINGS_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
