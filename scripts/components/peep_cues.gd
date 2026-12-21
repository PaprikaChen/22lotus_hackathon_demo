extends Node2D
## 回忆小场景（peep_*.tscn）的根节点脚本：按名字播放一组“动作”，让画面跟着台词动
## 一下——比如木马摇得大一点、停住，布条被风吹起。动作是什么全写在场景的 `cues`
## 里，Director 只喊名字（`play_cue(&"ride")`），不需要知道小场景内部的节点。
##
## `cues`：动作名 → 若干步，每步一个 Dictionary：
##   "node"     NodePath，相对本节点
##   "property" 要补间的属性（比如骨骼微动的 sway_degrees）
##   "value"    目标值
##   "seconds"  补间时长（0 = 立刻）
##   "delay"    这一步晚多久开始，可省
## 同一个动作里的各步同时开始（各自按 delay 错开）。
##
## 只动画面：没有剧情、不读全局状态。刻意不挂 class_name（同项目约定）。

@export var cues: Dictionary = {}


func has_cue(cue: StringName) -> bool:
	return cues.has(String(cue)) or cues.has(cue)


func play_cue(cue: StringName) -> void:
	var steps: Variant = cues.get(String(cue), cues.get(cue))
	if not (steps is Array):
		return
	for step: Variant in steps:
		if step is Dictionary:
			_run_step(step)


func _run_step(step: Dictionary) -> void:
	var target := get_node_or_null(step.get("node", NodePath()))
	var property := StringName(step.get("property", &""))
	if target == null or property == &"" or not step.has("value"):
		push_warning("PeepCues: 动作步骤不完整：%s" % step)
		return
	var seconds := float(step.get("seconds", 0.0))
	var delay := float(step.get("delay", 0.0))
	var tween := create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	if seconds <= 0.0:
		tween.tween_callback(target.set.bind(property, step["value"]))
	else:
		tween.tween_property(target, NodePath(property), step["value"], seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
