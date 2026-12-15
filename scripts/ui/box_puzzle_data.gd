extends RefCounted
## courtyard_03 3D 拼箱子的灰盒形状：箱笼残骨架 + 三块碎片，全部用体素（整数格子）描述。
##
## 判定全靠体素：碎片沿一条轴推进去，每推一格检查有没有和已有的格子重叠，
## 重叠就是“撞上了”；推到和目标格子完全一致就是“装上了”。所以朝向、
## 从哪一侧装、装的顺序，都由形状本身决定，没有额外的规则表。
##
## 坐标：X 向右、Y 向上、Z 朝镜头（前面是 +Z）。一格 = CELL 米。
## 所有格子都写在“装好时”的位置上。终稿换模型时，判定可以继续用这份体素。
##
## 三块碎片（2026-12-15 第二版：拼好是一只规整的方箱，难度放在“分清左右、认准朝向、盖子最后”）：
##   · left  左侧板：底下是燕尾榫（半燕尾，内侧倒钩），只能从前面滑进底座的燕尾槽；
##           顶上内角有个小卯眼接盖子
##   · right 右侧板：外形和左侧板一模一样（同色），只是底下是两根粗细不同、前后不对称的榫，
##           只能从上面插进底座；转反了榫眼对不上
##   · lid   盖子（顶板 + 前脸，L 形，前脸刻山鸟）：两边侧板立好才搭得住，
##           顶板下面两根短榫一前一后插进两块侧板顶上的卯眼，盖上就把整只箱子锁死
##
## 拼好后的外形：底座 16×2×8 格（左右各露出一格箱座），箱身 14×10×8 格，完整封闭。

const CELL := 0.1

const COLOR_CARCASS := Color(0.34, 0.24, 0.16)
const COLOR_LEFT := Color(0.6, 0.43, 0.27)
const COLOR_RIGHT := Color(0.6, 0.43, 0.27)
const COLOR_LID := Color(0.5, 0.33, 0.2)

## 盖子两根短榫插进侧板顶上的位置（左前、右后，不对称）。
const LID_PEG_LEFT := Vector3i(2, 10, 2)
const LID_PEG_RIGHT := Vector3i(13, 10, 5)


## 底座 + 后板（固定不动）。
static func carcass() -> Dictionary:
	var base := box(Vector3i(0, 0, 0), Vector3i(15, 1, 7))
	# 左侧燕尾槽：上窄下宽（倒钩朝内），前面开口，后面和外侧封死。
	subtract(base, box(Vector3i(1, 1, 1), Vector3i(2, 1, 7)))
	subtract(base, box(Vector3i(1, 0, 1), Vector3i(3, 0, 7)))
	# 右侧板的两个榫眼：前细后粗，四面都有木头围着，只能从上面插。
	subtract(base, box(Vector3i(13, 0, 2), Vector3i(14, 1, 2)))
	subtract(base, box(Vector3i(13, 0, 5), Vector3i(14, 1, 6)))
	var back := box(Vector3i(3, 2, 0), Vector3i(12, 10, 0))
	base.merge(back)
	return base


## id → {cells, color, requires}。requires = 装这块之前必须已经装好的碎片。
static func pieces() -> Dictionary:
	var left := box(Vector3i(1, 2, 0), Vector3i(2, 10, 7))
	left.merge(box(Vector3i(1, 1, 1), Vector3i(2, 1, 7)))   # 燕尾榫上半（窄）
	left.merge(box(Vector3i(1, 0, 1), Vector3i(3, 0, 7)))   # 燕尾榫下半（宽，倒钩朝内）
	left.erase(LID_PEG_LEFT)                                 # 接盖子的卯眼

	var right := box(Vector3i(13, 2, 0), Vector3i(14, 10, 7))
	right.merge(box(Vector3i(13, 0, 2), Vector3i(14, 1, 2)))  # 前面的细榫
	right.merge(box(Vector3i(13, 0, 5), Vector3i(14, 1, 6)))  # 后面的粗榫
	right.erase(LID_PEG_RIGHT)

	var lid := box(Vector3i(1, 11, 0), Vector3i(14, 11, 7))   # 顶板
	lid.merge(box(Vector3i(3, 2, 7), Vector3i(12, 10, 7)))   # 前脸
	lid[LID_PEG_LEFT] = true
	lid[LID_PEG_RIGHT] = true
	return {
		&"left": {"cells": left, "color": COLOR_LEFT, "requires": []},
		&"right": {"cells": right, "color": COLOR_RIGHT, "requires": []},
		&"lid": {"cells": lid, "color": COLOR_LID, "requires": [&"left", &"right"]},
	}


## 墨记（工匠在对应的榫和眼上写同一个字）：[所属（&"" = 骨架）, 文字, 装好时的位置（格坐标）, 朝向法线]。
static func ink_marks() -> Array:
	return [
		[&"left", "一", Vector3(2.0, 0.5, 8.02), Vector3.BACK],
		[&"", "一", Vector3(4.6, 0.9, 8.02), Vector3.BACK],
		[&"right", "二", Vector3(14.0, 3.0, 8.02), Vector3.BACK],
		[&"", "二", Vector3(11.8, 2.02, 4.0), Vector3.UP],
		[&"lid", "三", Vector3(2.0, 12.02, 1.5), Vector3.UP],
		[&"left", "三", Vector3(0.98, 9.5, 2.5), Vector3.LEFT],
	]


## 山鸟刻在盖子前脸（z=7 那一面）的中心位置（格坐标）和像素图（# = 刻痕）。
const BIRD_CENTER := Vector3(8.0, 6.5, 8.02)
const BIRD_PIXELS: Array[String] = [
	"..##......",
	".###......",
	"#######..#",
	"..#######.",
	"....##....",
]


## 包含两端的长方体格子集合。
static func box(a: Vector3i, b: Vector3i) -> Dictionary:
	var out: Dictionary = {}
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for z in range(a.z, b.z + 1):
				out[Vector3i(x, y, z)] = true
	return out


static func subtract(target: Dictionary, cut: Dictionary) -> void:
	for c in cut:
		target.erase(c)
