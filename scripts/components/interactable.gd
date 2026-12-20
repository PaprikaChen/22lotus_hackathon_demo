class_name Interactable
extends Area2D
## Base class for everything the player can interact with (doors, memory
## items, mechanisms, story props). The player's InteractionDetector finds
## the best candidate and calls interact(); what happens then is entirely
## this object's business — never the player's.
##
## Subclasses override _on_interact() (and optionally _on_blocked_interact()
## for the "requirement not met" fallback). Base class already handles
## one-shot consumption, priority, story-flag gating and inspection state.
##
## 调查状态（InspectState）只回答「这里还有没有玩家没看过的东西」，和
## 「能不能点」（can_interact）是两回事：看过的东西照样能再点。
## 图标 / 提示层监听 `inspect_state_changed` 或读 `get_inspect_state()` 自己决定
## 怎么表现，本类不碰任何视觉。

## 调查状态三态。
enum InspectState {
	UNSEEN, ## 从没成功调查过。
	SEEN, ## 当前内容已经看过。
	UPDATED, ## 看过旧内容，之后 `set_content_revision()` 抬高了版本——有新东西。
}

signal interacted(player: Node)
signal interaction_blocked(player: Node)
## 调查状态变了（首次看过、内容版本更新、更新后又看过）。
signal inspect_state_changed(state: InspectState)

## Prompt shown while this is the active target.
@export var prompt_text: String = "调查"

## Higher priority wins when several interactables overlap; ties break by
## distance to the player. (Named interact_priority because Area2D already
## has a native `priority` property.)
@export var interact_priority: int = 0

## Consume after one successful interaction.
@export var one_shot: bool = false

## Optional StoryFlagManager gate; empty = always available. When the flag
## is missing, interact() runs the blocked path instead of _on_interact().
@export var required_flag: StringName = &""

## 需要持有的梦奁信物；留空 = 不看信物。与 required_flag **叠加**，
## 两个都填就都要满足。
##
## 为什么直接问 MemoryManager，而不是要求拾取时顺手写一个 StoryFlag：
## 那样「持有信物」和「Flag 存在」会变成两份各自持久化的状态，一旦信物通过
## 别的途径给出（对话奖励、存档迁移）门槛就永远打不开。条件只有一个来源。
@export var required_memory: StringName = &""

## Prompt while the requirement is unmet. Empty string keeps prompt_text.
@export var blocked_prompt_text: String = ""

@export_group("Inspection")
## 当前内容已经看过时的提示（如「再看看」）。留空沿用 prompt_text。
## 内容更新（UPDATED）后回到 prompt_text，直到再看一次。
@export var revisit_prompt_text: String = ""
## 存「看过的内容版本」的持久 StoryFlag（int，随 `story_flags` 入档）。
## 留空 = 只在节点存活期间记得，重进关卡回到 UNSEEN。
## 命名：`<level_id>.inspected.<物件>`；入过档就不许改名（AGENTS.md §1）。
@export var inspected_flag: StringName = &""
@export_group("")

var _consumed: bool = false
## 不持久化时的「看过的内容版本」；-1 = 没看过。持久化时以 StoryFlag 为准。
var _seen_revision: int = -1
var _content_revision: int = 0
var _revisiting: bool = false


# --- Interface used by InteractionDetector -----------------------------------

func can_interact(_player: Node) -> bool:
	return not (one_shot and _consumed)


func get_interaction_prompt() -> String:
	if not is_requirement_met() and not blocked_prompt_text.is_empty():
		return blocked_prompt_text
	if not revisit_prompt_text.is_empty() and get_inspect_state() == InspectState.SEEN:
		return revisit_prompt_text
	return prompt_text


func interact(player: Node) -> void:
	if not can_interact(player):
		return
	if not is_requirement_met():
		# 门槛没过不算看过：玩家还没拿到这里真正的内容。
		_on_blocked_interact(player)
		interaction_blocked.emit(player)
		return
	if one_shot:
		_consumed = true
	_revisiting = get_inspect_state() == InspectState.SEEN
	# 先记成看过再跑 _on_interact：交互结果若抬高了版本，状态会正确落到 UPDATED。
	_mark_inspected()
	_on_interact(player)
	interacted.emit(player)


# --- Inspection state ---------------------------------------------------------

func get_inspect_state() -> InspectState:
	var seen := _get_seen_revision()
	if seen < 0:
		return InspectState.UNSEEN
	if seen >= _content_revision:
		return InspectState.SEEN
	return InspectState.UPDATED


## 本次交互看的是不是已经看过的内容。只在 `_on_interact()` 和 `interacted`
## 回调里有意义；UPDATED 后第一次看算新内容，返回 false。
func is_revisit() -> bool:
	return _revisiting


func get_content_revision() -> int:
	return _content_revision


## 剧情让这里多出新东西时调用（版本号只增不减）。幂等：StoryDirector 的
## `_apply_<节点>()` 在现场链路和读档恢复链路里都可以直接调它，不需要另造 Flag。
func set_content_revision(revision: int) -> void:
	if revision == _content_revision:
		return
	var before := get_inspect_state()
	_content_revision = revision
	var after := get_inspect_state()
	if after != before:
		inspect_state_changed.emit(after)


func is_requirement_met() -> bool:
	if required_flag != &"" and not StoryFlagManager.has_flag(required_flag):
		return false
	if required_memory != &"" and not MemoryManager.has_memory(required_memory):
		return false
	return true


# --- Virtuals for subclasses --------------------------------------------------

## The actual interaction result. Override in subclasses.
func _on_interact(_player: Node) -> void:
	pass


## Fallback when required_flag is missing (e.g. "锁着的 — 需要钥匙" feedback).
func _on_blocked_interact(_player: Node) -> void:
	pass


# --- Internal -----------------------------------------------------------------

func _mark_inspected() -> void:
	if _get_seen_revision() >= _content_revision:
		return
	_set_seen_revision(_content_revision)
	inspect_state_changed.emit(InspectState.SEEN)


func _get_seen_revision() -> int:
	if inspected_flag == &"":
		return _seen_revision
	# 读档后 JSON 数字是 float，统一转回 int。
	return int(StoryFlagManager.get_value(inspected_flag, -1))


func _set_seen_revision(revision: int) -> void:
	if inspected_flag == &"":
		_seen_revision = revision
	else:
		StoryFlagManager.set_value(inspected_flag, revision, true)
