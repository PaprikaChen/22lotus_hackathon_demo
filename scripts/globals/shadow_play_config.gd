class_name ShadowPlayConfig
extends RefCounted
## Interior_02 十幕皮影戏的集中配置。
##
## 这里只保存资源路径和舞台数据，不加载资源、不操作节点。资源路径刻意使用
## String 而不是 preload，确保进入关卡时不会让十幕贴图同时常驻。

## 素材来自美术重绘的分层 PSD，由 `tools/split_shadow_play_psd.py` 按每层的实际大小
## 裁到 `ART_DIR`；布景有哪几张、各在画布哪里、谁前谁后都在 manifest.json 里，
## 这里只写人物和舞台数据。
const ART_DIR: String = "res://assets/art/backgrounds/drama/acts/"
const MANIFEST_PATH: String = ART_DIR + "manifest.json"
const CANVAS_SIZE: Vector2 = Vector2(1920.0, 972.0)

const CURTAIN_PATH: String = ART_DIR + "curtain.png"
## 红衣（1–4 幕）、灰衣（第 5 幕）、灰衣小（6–10 幕）：PSD 里就是三种大小。
const MOM1_PATH: String = ART_DIR + "characters/mom1.png"
const MOM2_PATH: String = ART_DIR + "characters/mom2.png"
const MOM2_SMALL_PATH: String = ART_DIR + "characters/mom2_small.png"
const DAD_PATH: String = ART_DIR + "characters/dad.png"
const BOAT_PATH: String = ART_DIR + "act01/a1_boat.png"

## 脚点：裁好的单张人物图里的像素坐标。
const MOM1_ANCHOR: Vector2 = Vector2(74.0, 383.0)
const MOM2_ANCHOR: Vector2 = Vector2(84.0, 347.0)
const MOM2_SMALL_ANCHOR: Vector2 = Vector2(61.0, 255.0)
const DAD_ANCHOR: Vector2 = Vector2(64.0, 391.0)
## 船图里妈妈脚踩的位置（PSD 第一幕里她在船上的站位）。
const BOAT_DECK_ANCHOR: Vector2 = Vector2(209.0, 584.0)

## 最常调整的四项放在每幕开头：
##   spawn_x / exit_x / ground_y / player_scale。
## player_scale 是相对 PSD 里画的大小的倍率（1.0 = 和 PSD 一样大）；dad_scale 同理。
## ground_y = PSD 里妈妈脚的高度换算到世界坐标。第二幕是上下坡：`ground_line` 是
## 画布坐标（1920×972）里的折线，量自 PSD 的「妈妈动线」，有它就不用 ground_y。
## 第十幕 has_exit=false，exit_x 不生效；dad_distance 也是逐幕配置。
## `scenery_scale`（可选）：把本幕某张固定布景（清单里的图名）按倍数放大，左下角不动——
## 台基和人脚的高度关系不变，只往上、往右长。
const STAGES: Array[Dictionary] = [
	{
		# 出场位置 = PSD 里妈妈站的地方，不挡住左边那条小鱼。
		"spawn_x": 481.0, "exit_x": 1370.0, "ground_y": 673.0, "player_scale": 1.0,
		"caption": "姑娘只身千里,岂不惧乎?", "caption_position": Vector2(800.0, 150.0),
		"caption_size": Vector2(400.0, 80.0), "caption_alignment": HORIZONTAL_ALIGNMENT_RIGHT,
		"left_bound": 70.0, "background": CURTAIN_PATH,
		"player_texture": MOM1_PATH, "player_anchor": MOM1_ANCHOR,
		"show_dad": false, "dad_distance": 0.0, "boat_texture": BOAT_PATH,
	},
	{
		"spawn_x": 165.0, "exit_x": 1325.0, "player_scale": 1.0,
		"ground_line": [Vector2(0.0, 817.5), Vector2(693.0, 650.0), Vector2(1920.0, 797.0)],
		"caption": "怎会不怕，只是心向往之。", "caption_position": Vector2(506.0, 650.0),
		"caption_size": Vector2(460.0, 90.0), "caption_alignment": HORIZONTAL_ALIGNMENT_CENTER,
		"left_bound": 62.0, "background": CURTAIN_PATH,
		"player_texture": MOM1_PATH, "player_anchor": MOM1_ANCHOR,
		"show_dad": false, "dad_distance": 0.0, "boat_texture": "",
	},
	{
		"spawn_x": 100.0, "exit_x": 1000.0, "ground_y": 662.5, "player_scale": 1.0,
		"left_bound": 78.0, "background": CURTAIN_PATH,
		"player_texture": MOM1_PATH, "player_anchor": MOM1_ANCHOR,
		"show_dad": false, "dad_distance": 0.0, "boat_texture": "",
	},
	{
		"spawn_x": 180.0, "exit_x": 1340.0, "ground_y": 673.0, "player_scale": 1.0,
		"left_bound": 68.0, "background": CURTAIN_PATH,
		"player_texture": MOM1_PATH, "player_anchor": MOM1_ANCHOR,
		"show_dad": true, "dad_distance": 142.0, "dad_scale": 1.0, "boat_texture": "",
	},
	{
		"spawn_x": 560.0, "exit_x": 1360.0, "ground_y": 618.5, "player_scale": 1.0,
		"caption": "今日风大，改日再出去。", "caption_position": Vector2(660,690),
		"caption_size": Vector2(540.0, 90.0), "caption_alignment": HORIZONTAL_ALIGNMENT_LEFT,
		"left_bound": 72.0, "background": CURTAIN_PATH,
		"player_texture": MOM2_PATH, "player_anchor": MOM2_ANCHOR,
		"show_dad": true, "dad_distance": 150.0, "dad_scale": 0.92, "boat_texture": "",
	},
	{
		"spawn_x": 230.0, "exit_x": 1315.0, "ground_y": 546.5, "player_scale": 1.0,
		"caption": "你如今是杜家夫人，总不能还像从前一样。",
		"caption_position": Vector2(286.0, 650.0), "caption_size": Vector2(900.0, 100.0),
		"caption_alignment": HORIZONTAL_ALIGNMENT_CENTER,
		"left_bound": 64.0, "background": CURTAIN_PATH,
		"player_texture": MOM2_SMALL_PATH, "player_anchor": MOM2_SMALL_ANCHOR,
		"show_dad": true, "dad_distance": 138.0, "dad_scale": 0.675, "boat_texture": "",
	},
	{
		"spawn_x": 400.0, "exit_x": 1100.0, "ground_y": 549.5, "player_scale": 1.0,
		# 画里的亭檐比人还低，人穿过去会顶进梁里；放大到和第六幕同样的人亭比例，再略宽松一点。
		"scenery_scale": {"pavilion": 1.3},
		"caption": "丽娘还小，离不得娘。", "caption_position": Vector2(386.0, 650.0),
		"caption_size": Vector2(700.0, 100.0), "caption_alignment": HORIZONTAL_ALIGNMENT_CENTER,
		"left_bound": 82.0, "background": CURTAIN_PATH,
		"player_texture": MOM2_SMALL_PATH, "player_anchor": MOM2_SMALL_ANCHOR,
		"show_dad": true, "dad_distance": 146.0, "dad_scale": 0.675, "boat_texture": "",
	},
	{
		"spawn_x": 500.0, "exit_x": 1000.0, "ground_y": 549.5, "player_scale": 1.0,
		"left_bound": 66.0, "background": CURTAIN_PATH,
		"player_texture": MOM2_SMALL_PATH, "player_anchor": MOM2_SMALL_ANCHOR,
		"show_dad": false, "dad_distance": 0.0, "boat_texture": "",
	},
	{
		"spawn_x": 600.0, "exit_x": 900.0, "ground_y": 549.5, "player_scale": 1.0,
		"left_bound": 74.0, "background": CURTAIN_PATH,
		"player_texture": MOM2_SMALL_PATH, "player_anchor": MOM2_SMALL_ANCHOR,
		"show_dad": false, "dad_distance": 0.0, "boat_texture": "",
	},
	{
		"spawn_x": 700.0, "exit_x": 0.0, "ground_y": 561.0, "player_scale": 1.0,
		"left_bound": 70.0, "background": CURTAIN_PATH,
		"player_texture": MOM2_SMALL_PATH, "player_anchor": MOM2_SMALL_ANCHOR,
		"show_dad": false, "dad_distance": 0.0, "boat_texture": "", "has_exit": false,
	},
]


static func get_stage_count() -> int:
	return STAGES.size()


static func get_stage(index: int) -> Dictionary:
	if index < 0 or index >= STAGES.size():
		return {}
	return STAGES[index]
