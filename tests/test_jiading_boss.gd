extends Node2D
## 家丁 boss 骨骼的冒烟测试（`[TEST:jiading_boss]` 行）。
##
## 覆盖：16 个图层都生成了贴图网格并绑上骨骼 → 10 条手臂各 5 节 → 手臂在动、
## 同一帧各条手臂弯的方向不全一样 → 手臂根部始终连着所挂的躯干骨 → 一涌一停地
## 往左挪（涌的时候快、停的时候几乎不动）→ 神之力下变慢 → 顶上胳膊肘部大幅上下弯 →
## 两组眼睛随机时长各自睁闭（四种组合都有、不固定顺序、过半睁眼）→
## 关掉自动后手动睁闭。
##
## headless 自动跑并退出（退出码 = 失败数）。

const BossScene := preload("res://scenes/enemies/jiading_boss/JiadingBoss.tscn")

var _pass_count := 0
var _fail_count := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_run_self_test.call_deferred()


func _run_self_test() -> void:
	WorldTimeManager.reset_state()
	var boss: Node2D = BossScene.instantiate()
	boss.position = Vector2(1000.0, 560.0)
	add_child(boss)
	await _wait_frames(2)
	var skel: Skeleton2D = boss.get_skeleton()
	_check(skel != null, "骨骼生成了")
	var rig := skel.get_parent()
	var polys: Array[Polygon2D] = []
	for c in rig.get_children():
		if c is Polygon2D:
			polys.append(c)
	var all_skinned := polys.size() == 18
	for p in polys:
		all_skinned = all_skinned and p.get_bone_count() > 0 and p.polygons.size() > 0 \
			and p.get_bone_weights(0).size() == p.polygon.size()
	_check(all_skinned, "18 个图层（含 2 张合成的半睁眼）都是绑了骨骼的贴图网格（%d）" % polys.size())
	var weights_ok := true
	for p in polys:
		var n := p.polygon.size()
		for vi in range(0, n, 7):
			var sum := 0.0
			for b in p.get_bone_count():
				sum += p.get_bone_weights(b)[vi]
			weights_ok = weights_ok and absf(sum - 1.0) < 0.01
	_check(weights_ok, "每个网格点的权重加起来是 1")
	_check(boss.get_arm_count() == 10, "10 条手臂")

	var tip_before: Vector2 = boss.get_bone_global("arm_00_4")
	await _wait_frames(20)
	var tip_after: Vector2 = boss.get_bone_global("arm_00_4")
	_check(tip_before.distance_to(tip_after) > 0.5, "手臂在摆")
	var differs := 0
	for f in 5:
		var pos := 0
		for i in boss.get_arm_count():
			if boss.get_arm_bend(i, 3) > 0.0:
				pos += 1
		if pos > 0 and pos < boss.get_arm_count():
			differs += 1
		await _wait_frames(9)
	_check(differs == 5, "同一帧里各条手臂弯的方向不一样")

	var attached := true
	for i in boss.get_arm_count():
		var root_bone: Bone2D = skel.find_child("arm_%02d_0" % i, true, false)
		var parent := root_bone.get_parent() as Bone2D
		var expected := parent.global_transform * root_bone.position
		attached = attached and expected.distance_to(root_bone.global_position) < 0.5
	_check(attached, "手臂根部连着躯干骨")

	# 等长的两个采样窗口，常速恰好走满一周期。固定步长避免帧率改变取样相位。
	const STEPS := 90
	var step: float = boss.crawl_period / STEPS
	var speeds: Array[float] = []
	var last_x := boss.position.x
	var start_x := last_x
	var t0: float = boss._t
	for f in STEPS:
		boss._process(step)
		speeds.append(last_x - boss.position.x)
		last_x = boss.position.x
	var elapsed: float = boss._t - t0
	_check(start_x - boss.position.x > 0.6 * boss.crawl_speed * elapsed,
		"往左爬（%.0f px / %.2f 秒）" % [start_x - boss.position.x, elapsed])
	_check(speeds.max() > 4.0 * maxf(speeds.min(), 0.01), "一涌一停（最快 %.2f，最慢 %.2f px/帧）" % [speeds.max(), speeds.min()])

	var normal_dist := start_x - boss.position.x
	WorldTimeManager.request_slow_time()
	var slow_start := boss.position.x
	for f in STEPS:
		boss._process(step)
	var slow_dist := slow_start - boss.position.x
	WorldTimeManager.reset_state()
	_check(slow_dist < normal_dist * 0.6, "神之力下爬得慢（%.0f vs %.0f）" % [slow_dist, normal_dist])

	# 最上面那条胳膊（front_hand_01）的肘部：一会往上弯、一会往下弯，幅度比别的关节大。
	var top_arm := 6
	var elbow_min := INF
	var elbow_max := -INF
	var other_max := 0.0
	for k in 60:
		boss._pose(float(k) * 0.1)
		elbow_min = minf(elbow_min, boss.get_arm_bend(top_arm, 2))
		elbow_max = maxf(elbow_max, boss.get_arm_bend(top_arm, 2))
		other_max = maxf(other_max, absf(boss.get_arm_bend(0, 2)))
	_check(elbow_max > deg_to_rad(15.0) and elbow_min < -deg_to_rad(15.0) and elbow_max > other_max * 2.0,
		"顶上胳膊的肘部大幅上下弯（%.0f° ~ %.0f°）" % [rad_to_deg(elbow_min), rad_to_deg(elbow_max)])

	# 往前够：只有 reach_arms 里的手臂偶尔够；够的时候指尖比不够时更靠左。
	var reach_time: Dictionary = {}
	var others_reach := false
	for k in 3000:
		var tt := float(k) * 0.01
		for i in boss.get_arm_count():
			var r: float = boss.get_reach(i, tt)
			if boss.reach_arms.has(i):
				if r > 0.0:
					reach_time[i] = reach_time.get(i, 0) + 1
			elif r > 0.0:
				others_reach = true
	var occasional: bool = reach_time.size() == boss.reach_arms.size()
	for i in reach_time:
		occasional = occasional and reach_time[i] > 100 and reach_time[i] < 1500
	_check(occasional and not others_reach,
		"挑出来的手臂偶尔往前够（30 秒里各够 %s 帧 / 3000）" % str(reach_time.values()))
	var ra: int = boss.reach_arms[0]
	var peak_t := 0.0
	for k in 3000:
		if boss.get_reach(ra, float(k) * 0.01) >= 1.0:
			peak_t = float(k) * 0.01
			break
	boss._pose(peak_t)
	var tip_reach: Vector2 = boss.get_bone_global("arm_%02d_4" % ra)
	var saved: PackedInt32Array = boss.reach_arms
	boss.reach_arms = PackedInt32Array()
	boss._pose(peak_t)
	var tip_plain: Vector2 = boss.get_bone_global("arm_%02d_4" % ra)
	boss.reach_arms = saved
	_check(tip_reach.x < tip_plain.x - 15.0, "够的时候手往行进方向（左）伸出去（%.0f px）" % (tip_plain.x - tip_reach.x))

	boss.reach_windup_seconds = 0.2
	boss._ensure_reach_marks(ra, 0.0)
	var first_mark: float = boss._reach_marks[ra][0]
	var warning_t := first_mark + 0.10
	boss._pose(warning_t)
	var palm_windup: float = boss.get_hand_hit_points()[ra].x
	var wrist_curl: float = boss.get_arm_bend(ra, 4)
	boss.reach_arms = PackedInt32Array()
	boss._pose(warning_t)
	var palm_plain: float = boss.get_hand_hit_points()[ra].x
	var wrist_plain: float = boss.get_arm_bend(ra, 4)
	boss.reach_arms = saved
	_check(is_zero_approx(boss.get_reach(ra, first_mark + 0.19))
		and is_equal_approx(boss.get_reach(ra, first_mark + 0.55), 1.0),
		"收肘先于伸手，之后才到最大攻击距离")
	_check(palm_windup > palm_plain and wrist_curl > wrist_plain + 0.3,
		"预警时掌心向后收，手腕先蜷起")
	boss.reach_windup_seconds = 0.0

	# 两组眼睛各自随机睁闭：30 秒里四种组合都出现、不按固定顺序；每组只会
	# 睁 → 半睁 → 闭 → 半睁 → 睁，不会直接跳；闭眼的半睁停得比睁眼久。
	var combos: Dictionary = {}
	var order: Array[String] = []
	var jumps_ok := true
	var last: Array[int] = boss.eye_states_at(0.0)
	var closed_runs: Array[float] = []
	var run_start := -1.0
	var close_half := 0
	var open_half := 0
	var came_from: Array[int] = [0, 0]
	for k in 3000:
		var tt := float(k) * 0.01
		var st: Array[int] = boss.eye_states_at(tt)
		for g in 2:
			if st[g] != last[g]:
				if absi(st[g] - last[g]) != 1:
					jumps_ok = false
				if st[g] == 1:
					came_from[g] = last[g]
			if g == 0 and st[0] == 1:
				if came_from[0] == 2:
					open_half += 1
				else:
					close_half += 1
		if st[0] == 2 and last[0] != 2:
			run_start = tt
		elif st[0] != 2 and last[0] == 2 and run_start >= 0.0:
			closed_runs.append(tt - run_start)
		last = st
		if st[0] != 1 and st[1] != 1:
			var key := "%d%d" % [st[0] / 2, st[1] / 2]
			combos[key] = true
			if order.is_empty() or order[order.size() - 1] != key:
				order.append(key)
	_check(combos.size() == 4, "四种组合都出现（%s）" % ",".join(combos.keys()))
	var cyclic := true
	var expect: Array[String] = ["00", "10", "11", "01"]
	var start := expect.find(order[0])
	for k in order.size():
		cyclic = cyclic and order[k] == expect[(start + k) % 4]
	_check(not cyclic, "组合不是固定顺序轮流（%d 次切换）" % order.size())
	_check(jumps_ok, "睁闭眼之间都过半睁眼，不直接跳")
	_check(close_half > open_half * 2, "闭眼慢、睁眼快（半睁停留 %d : %d）" % [close_half, open_half])
	_check(closed_runs.size() > 3 and closed_runs.max() - closed_runs.min() > 0.3,
		"闭眼时长有长有短（%.2f ~ %.2f 秒）" % [closed_runs.min(), closed_runs.max()])
	_check(rig.has_node("eye_1_half") and rig.has_node("eye_2_half"), "两组眼睛都有半睁眼的网格")
	var open_eye: Polygon2D = rig.get_node("eye_1_open")
	var closed_eye: Polygon2D = rig.get_node("eye_1_closed")
	boss.blink_enabled = false
	var open_ok := open_eye.visible and not closed_eye.visible
	boss.eyes_closed = true
	var half_eye: Polygon2D = rig.get_node("eye_1_half")
	_check(open_ok and not open_eye.visible and closed_eye.visible and not half_eye.visible,
		"关掉自动睁闭眼后能手动睁 / 闭")

	print("[TEST:jiading_boss] --- done: %d passed, %d failed ---" % [_pass_count, _fail_count])
	get_tree().quit(_fail_count)


func _check(ok: bool, label: String) -> void:
	if ok:
		_pass_count += 1
		print("[TEST:jiading_boss] PASS  " + label)
	else:
		_fail_count += 1
		print("[TEST:jiading_boss] FAIL  " + label)


func _wait_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
