extends RefCounted
## 玩家设置：音效（总线 Master 的音量）与语言。
##
## 跨存档槽，和画廊一样经 `SaveManager.read_global/write_global` 落在
## `user://settings.json`，本脚本不直接碰文件（AGENTS.md：文件 I/O 只在 SaveManager）。
##
## 没做成 autoload（改 autoload 要先问）：主菜单的设置条在 `_ready` 里调
## `load_and_apply()`。主场景就是主菜单，正常开游戏一定会经过；编辑器里直接跑
## 某个关卡时不会读，音量按默认 100%。
##
## 项目目前没有分 BGM / SFX 总线，所有 AudioStreamPlayer 都走 Master，所以"音效"
## 调的就是总音量。
##
## 用法（不用 class_name，免得无头运行时还没被扫描到）：
##   const GameSettings := preload("res://scripts/globals/game_settings.gd")

const STORE_NAME: String = "settings"
const MASTER_BUS: StringName = &"Master"

const DEFAULT_VOLUME: float = 1.0
## 低于它当作静音：直接 mute 总线，免得 linear_to_db(0) 得到 -inf。
const MUTE_THRESHOLD: float = 0.001

const LOCALE_ZH: String = "zh"
const LOCALE_EN: String = "en"
const DEFAULT_LOCALE: String = LOCALE_ZH
## 已开放的语种。英文还没有翻译，先不放进来——UI 上显示但不可选。
const AVAILABLE_LOCALES: PackedStringArray = [LOCALE_ZH]

static var master_volume: float = DEFAULT_VOLUME
static var locale: String = DEFAULT_LOCALE


## 读盘并应用到 AudioServer / TranslationServer。文件缺失或损坏时用默认值。
static func load_and_apply() -> void:
	var data := SaveManager.read_global(STORE_NAME)
	var saved_volume: Variant = data.get("master_volume", DEFAULT_VOLUME)
	# 文件被手改成非数字时退回默认，别让 float("abc") == 0 把游戏静音。
	var volume_ok := saved_volume is float or saved_volume is int
	master_volume = clampf(float(saved_volume), 0.0, 1.0) if volume_ok else DEFAULT_VOLUME
	var saved_locale := str(data.get("locale", DEFAULT_LOCALE))
	# 存的是还没开放的语种（例如以后回退版本）就退回默认，不报错。
	locale = saved_locale if is_locale_available(saved_locale) else DEFAULT_LOCALE
	_apply_volume()
	_apply_locale()


static func set_master_volume(value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	if is_equal_approx(clamped, master_volume):
		return
	master_volume = clamped
	_apply_volume()
	_save()


## 切换语言。语种未开放时拒绝并返回 false。
static func set_locale(value: String) -> bool:
	if not is_locale_available(value):
		return false
	if value != locale:
		locale = value
		_apply_locale()
		_save()
	return true


static func is_locale_available(value: String) -> bool:
	return AVAILABLE_LOCALES.has(value)


static func _apply_volume() -> void:
	var bus := AudioServer.get_bus_index(MASTER_BUS)
	if bus < 0:
		return
	var muted := master_volume < MUTE_THRESHOLD
	AudioServer.set_bus_mute(bus, muted)
	AudioServer.set_bus_volume_db(bus, 0.0 if muted else linear_to_db(master_volume))


static func _apply_locale() -> void:
	TranslationServer.set_locale(locale)


static func _save() -> void:
	SaveManager.write_global(STORE_NAME, {
		"master_volume": master_volume,
		"locale": locale,
	})
