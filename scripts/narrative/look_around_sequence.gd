extends RefCounted
## 过场里让角色“左右张望、走几步”的小演出（演员，不写 Flag、不碰镜头）。
##
## 用法（在 Director 里）：
##   const LookAround := preload("res://scripts/narrative/look_around_sequence.gd")
##   await LookAround.play(player, steps, get_tree())
##
## steps 每一步是 [朝向 -1/1, 走速比例（0 = 原地转身）, 持续秒]。
## 调用方负责事先锁住玩家输入：走路靠 Player.set_scripted_direction()，
## 它只在输入被锁时生效。结束时把脚本方向归零，不替调用方解锁。
## 计时用真实时间、无视暂停与 time_scale（演出节奏不该被神之力拉长）。
##
## 刻意不标 class_name：新全局类名对 headless 不可见（见 AGENTS.md），
## 调用方一律 preload。


static func play(player: Player, steps: Array, tree: SceneTree) -> void:
	if player == null or tree == null:
		return
	for step in steps:
		var facing: int = int(step[0])
		var speed: float = float(step[1])
		if is_zero_approx(speed):
			player.face(facing)
		player.set_scripted_direction(float(facing) * speed)
		await tree.create_timer(float(step[2]), true, false, true).timeout
		if not is_instance_valid(player):
			return
	player.set_scripted_direction(0.0)
