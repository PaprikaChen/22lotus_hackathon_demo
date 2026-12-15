extends RefCounted
## 拼箱子特写的三渲二风格（2026-12-16 原型）：给已经搭好的 3D 场景换材质、换光、加后处理。
##
##   BoxToonStyle.apply(puzzle_root, camera, &"blend")
##
## · 所有不透明的 StandardMaterial3D（glb 模型、桌面、体素块）换成 box_toon.gdshader：
##   贴图沿用原来的，明暗切成三档硬分界。
## · 镜头前挂一个全屏四边形跑 box_post.gdshader：墨线、渐变映射、竖向染色、纸纹、色边。
## · 色板在 PALETTES 里，一套 = 渐变色标 + 背景 + 墨色 + 各项强度。终稿想调颜色就改这里
##   （或以后挪成 .tres）。透明的东西（幽灵轮廓、墨记、灰尘）不进屏幕纹理，保持原样叠在上面。

const TOON_SHADER := preload("res://assets/shaders/box_toon.gdshader")
const POST_SHADER := preload("res://assets/shaders/box_post.gdshader")

const STYLES: Array[StringName] = [&"off", &"night", &"pastel", &"blend", &"dusk", &"dusk_grey", &"card_a", &"card_b", &"dread", &"dread_toon"]

## 每套色板：ramp = [位置, 颜色] 从暗到亮。颜色取自 c03 背景画（夜色）和参考图（粉彩）。
const PALETTES := {
	# A · c03 夜色：墨 → 灰蓝 → 灰绿 → 灰粉 → 纸白。和院子的画一个调子，安静、暗。
	&"night": {
		"ramp": [
			[0.0, Color("1a1a22")], [0.22, Color("3a3d48")], [0.48, Color("66706e")],
			[0.74, Color("a8999e")], [1.0, Color("e6e0d6")]],
		"bg_top": Color("0e0e13"), "bg_bottom": Color("2a2730"),
		"ink": Color("15141b"), "hue_sat": 0.5,
		"tint_top": Color("b9c6d0"), "tint_bottom": Color("d8c4c4"), "tint_amount": 0.18,
		"fringe": 0.0, "grain": 0.035,
	},
	# B · 梦核粉彩：靛 → 薰衣草 → 薄荷 → 粉 → 米白。靠近参考图，亮，像进了一段记忆。
	&"pastel": {
		"ramp": [
			[0.0, Color("3b3a63")], [0.25, Color("7d7fb8")], [0.5, Color("8fd6c4")],
			[0.75, Color("f0b3cf")], [1.0, Color("fbf4ea")]],
		"bg_top": Color("a8ecd2"), "bg_bottom": Color("f3c6e0"),
		"ink": Color("2b3150"), "hue_sat": 0.6, "hue_v_lo": 0.3, "hue_v_hi": 0.95,
		"tint_top": Color("c8f4e6"), "tint_bottom": Color("ffd6ea"), "tint_amount": 0.22,
		"fringe": 0.8, "grain": 0.02,
	},
	# C · 折中：暗部用夜色，亮面泛粉彩的光。
	&"blend": {
		"ramp": [
			[0.0, Color("17161e")], [0.28, Color("383a4c")], [0.55, Color("6e8a88")],
			[0.8, Color("d9b2c6")], [1.0, Color("f7eee4")]],
		"bg_top": Color("101118"), "bg_bottom": Color("3a3044"),
		"ink": Color("16151d"), "hue_sat": 0.55,
		"tint_top": Color("b8e6dc"), "tint_bottom": Color("f0c8dc"), "tint_amount": 0.2,
		"fringe": 0.45, "grain": 0.03,
	},
	# D · 暮色（2026-12-16，B 和 C 合一）：粉彩的色相，压低饱和度和亮度；暗部沉到 C 的墨蓝。
	# 背景是灰薄荷 → 灰粉，桌面灰紫。箱子保留自己的朱漆 / 铜 / 金，只是更旧、更灰、偏玫瑰。
	&"dusk": {
		# 中间调不放薄荷（不然漆皮剥落处会变成一块块青斑），薄荷只留给背景、染色和色边。
		"ramp": [
			[0.0, Color("1d1c2a")], [0.25, Color("3d3e57")], [0.5, Color("75718b")],
			[0.75, Color("b6a1ab")], [1.0, Color("ebe2d6")]],
		"bg_top": Color("88aea5"), "bg_bottom": Color("c4aab8"),
		"ink": Color("1c1b26"),
		"keep_hue": 1.0, "hue_sat": 0.85, "hue_shift": -0.02, "hue_v_lo": 0.16, "hue_v_hi": 0.82,
		"shadow_pull": 0.3,
		"tint_top": Color("c6e6de"), "tint_bottom": Color("ecd2dc"), "tint_amount": 0.12,
		"fringe": 0.5, "grain": 0.025,
		"table_grey": 0.22,
	},
	# 色卡 A / B（2026-12-16 用户给的 Procreate 渐变映射色卡，原样取色后降饱和度和亮度：
	# A 饱和度 ×0.8、亮度 ×0.9；B 饱和度 ×0.7、亮度 ×0.85）。箱子配浅灰漆底（模拟）。
	&"card_a": {
		"ramp": [[0.000, Color("5c5f78")], [0.062, Color("5c5f78")], [0.125, Color("7a819a")], [0.188, Color("938995")], [0.250, Color("5a5768")], [0.312, Color("98b1c0")], [0.375, Color("9cbec7")], [0.438, Color("a5c5ca")], [0.500, Color("a7c1c8")], [0.562, Color("a8b3ca")], [0.625, Color("a9a5c8")], [0.688, Color("a697c0")], [0.750, Color("a2a1c4")], [0.812, Color("9eaec3")], [0.875, Color("98bcc2")], [0.938, Color("93ccc3")], [1.000, Color("93ccc3")]],
		"bg_top": Color("8fa9ad"), "bg_bottom": Color("9a8fae"),
		"ink": Color("2a2a3c"),
		"keep_hue": 1.0, "hue_sat": 0.7, "hue_shift": -0.02, "hue_v_lo": 0.2, "hue_v_hi": 0.82,
		"shadow_pull": 0.35,
		"tint_top": Color("cfe6e4"), "tint_bottom": Color("ddd2ea"), "tint_amount": 0.1,
		"fringe": 0.4, "grain": 0.02,
		"table_grey": 0.2,
		"ground_amount": 1.0, "ground_lo": 0.12, "ground_gain": 1.0, "residual": 1.0,
	},
	&"card_b": {
		"ramp": [[0.000, Color("2c255d")], [0.062, Color("2c255d")], [0.125, Color("372e5d")], [0.188, Color("483c68")], [0.250, Color("594872")], [0.312, Color("72779d")], [0.375, Color("88a8c9")], [0.438, Color("93c1c9")], [0.500, Color("a7cac2")], [0.562, Color("c99db0")], [0.625, Color("b2d4bc")], [0.688, Color("bf939c")], [0.750, Color("cf8ba0")], [0.812, Color("cfb6a6")], [0.875, Color("d6cdb2")], [0.938, Color("d8d7cb")], [1.000, Color("d8d7cb")]],
		"bg_top": Color("8fb8be"), "bg_bottom": Color("c29cae"),
		"ink": Color("1e1a33"),
		"keep_hue": 1.0, "hue_sat": 0.7, "hue_shift": -0.02, "hue_v_lo": 0.2, "hue_v_hi": 0.82,
		"shadow_pull": 0.35,
		"tint_top": Color("cfe8ea"), "tint_bottom": Color("f0d4de"), "tint_amount": 0.1,
		"fringe": 0.45, "grain": 0.02,
		"table_grey": 0.2,
		"ground_amount": 1.0, "ground_lo": 0.12, "ground_gain": 1.0, "residual": 1.0,
	},
	# 暗夜（2026-12-16）：色卡二的渐变，饱和度 ×0.45、亮度 ×0.62（最亮不超过 0.66）。
	# 往关卡画面靠：近黑的青灰背景 + 慢慢飘的雾、远处溶进黑里、冷月光、上下电影黑边、
	# 粗纸面颗粒、四周压暗并缓慢呼吸、墨线轻微抖动、亮处一点幽蓝泛光（像院子里的灯笼）。
	# 暗夜 · 素模版（2026-12-16 用户选定）：箱子和桌面都用不带贴图的白色普通材质，
	# 明暗是柔和的渐变而不是硬分界；镜头旁的补光在桌面上照出一圈光。
	# （这一版最早是 box_toon 着色器编译失败时引擎退回默认材质偶然出来的，这里按同样参数正式做出来。）
	&"dread": {
		"plain_material": true,
		"ramp": [[0.000, Color("0e0e18")], [0.062, Color("1b1a2a")], [0.125, Color("322e44")], [0.188, Color("3d374c")], [0.250, Color("474053")], [0.312, Color("5e6173")], [0.375, Color("748392")], [0.438, Color("798f92")], [0.500, Color("839490")], [0.562, Color("937e87")], [0.625, Color("8b9a8f")], [0.688, Color("8b777b")], [0.750, Color("977781")], [0.812, Color("978b84")], [0.875, Color("9c988b")], [0.938, Color("9d9d97")], [1.000, Color("9d9d97")]],
		"bg_top": Color("07080c"), "bg_bottom": Color("161c22"),
		"ink": Color("0b0b12"), "line_px": 1.8, "wobble": 1.2,
		"keep_hue": 1.0, "hue_sat": 0.45, "hue_shift": -0.02, "hue_v_lo": 0.1, "hue_v_hi": 0.55,
		"shadow_pull": 0.5,
		"tint_top": Color("9fbcc2"), "tint_bottom": Color("b2a6c6"), "tint_amount": 0.2,
		"fringe": 0.22, "fringe_a": Color("a35a76"), "fringe_b": Color("4f8f99"),
		"grain": 0.018, "grain_coarse": 0.22, "lum_hi": 0.95,
		"fog_start": 5.3, "fog_end": 6.6, "bg_mist": 0.5,
		"vignette": 0.7, "vignette_breathe": 0.12,
		"letterbox": 0.109, "letterbox_color": Color("000000"),
		"glow": 0.5, "glow_color": Color("6f8cff"),
		"table_grey": 0.1,
		"highlight": Color("0c1426"),
		"ground_amount": 1.0, "ground_lo": 0.12, "ground_gain": 1.0, "residual": 1.0,
		"sun_energy": 1.5, "sun_color": Color("b8c8ff"),
		"ambient_color": Color("3a4566"), "ambient_energy": 0.55,
		# 镜头旁边一盏小补光（2026-12-16，暗部太黑看不清细节）：冷紫、无阴影、柔光。
		"fill_energy": 0.9, "fill_color": Color("9aa4d8"), "fill_range": 6.0,
		"ui": "ink",
	},
	# 暗夜 · 三渲二版（贴图 + 硬分界明暗 + 柔光补光），留作对照。
	&"dread_toon": {
		"ramp": [[0.000, Color("14142a")], [0.062, Color("24223a")], [0.125, Color("35314a")], [0.188, Color("3d374c")], [0.250, Color("474053")], [0.312, Color("5e6173")], [0.375, Color("748392")], [0.438, Color("798f92")], [0.500, Color("839490")], [0.562, Color("937e87")], [0.625, Color("8b9a8f")], [0.688, Color("8b777b")], [0.750, Color("977781")], [0.812, Color("978b84")], [0.875, Color("9c988b")], [0.938, Color("9d9d97")], [1.000, Color("9d9d97")]],
		"bg_top": Color("07080c"), "bg_bottom": Color("161c22"),
		"ink": Color("0b0b12"), "line_px": 1.8, "wobble": 1.2,
		"keep_hue": 1.0, "hue_sat": 0.45, "hue_shift": -0.02, "hue_v_lo": 0.1, "hue_v_hi": 0.55,
		"shadow_pull": 0.5,
		"tint_top": Color("9fbcc2"), "tint_bottom": Color("b2a6c6"), "tint_amount": 0.2,
		"fringe": 0.22, "fringe_a": Color("a35a76"), "fringe_b": Color("4f8f99"),
		"grain": 0.018, "grain_coarse": 0.22, "lum_hi": 0.95,
		"fog_start": 5.3, "fog_end": 6.6, "bg_mist": 0.5,
		"vignette": 0.7, "vignette_breathe": 0.12,
		"letterbox": 0.109, "letterbox_color": Color("000000"),
		"glow": 0.5, "glow_color": Color("6f8cff"),
		"table_grey": 0.1,
		"highlight": Color("0c1426"),
		"ground_amount": 1.0, "ground_lo": 0.12, "ground_gain": 1.0, "residual": 1.0,
		"sun_energy": 1.5, "sun_color": Color("b8c8ff"),
		"ambient_color": Color("3a4566"), "ambient_energy": 0.55,
		# 镜头旁边一盏小补光（2026-12-16，暗部太黑看不清细节）：冷紫、无阴影、柔光。
		"fill_energy": 1.1, "fill_color": Color("9aa4d8"), "fill_range": 12.0,
		"ui": "ink",
	},
}


# D' · 暮色 + 漆灰底（2026-12-16 试）：同一套色板，箱子贴图模拟成褪色露底的浅灰，缝隙留残红。
const _GROUND_KEYS := ["ground_amount", "ground_tint", "ground_lo", "ground_gain", "residual"]
## 不是后处理参数的键（灯光、桌面、界面风格），不往着色器里塞。
const _NON_POST_KEYS := ["plain_material", "ramp", "table_grey", "highlight", "fill_energy", "fill_color", "fill_range", "sun_energy", "sun_color", "ambient_color", "ambient_energy", "ui"]


## 这套风格的界面配色（&"" = 原来的暖色；&"ink" = 冷墨色，配暗夜）。
static func ui_theme(style: StringName) -> StringName:
	return StringName(_palette(style).get("ui", ""))


static func _palette(style: StringName) -> Dictionary:
	if style == &"dusk_grey":
		var pal: Dictionary = PALETTES[&"dusk"].duplicate()
		pal["ground_amount"] = 1.0
		pal["ground_lo"] = 0.12
		pal["ground_gain"] = 1.0
		pal["residual"] = 1.0
		return pal
	return PALETTES.get(style, {})


## 给 root 下的场景套风格。style = &"off" 时什么都不做。返回后处理材质（调试 / 测试用），off 时 null。
static func apply(root: Node3D, camera: Camera3D, style: StringName) -> ShaderMaterial:
	var pal := _palette(style)
	if pal.is_empty():
		return null
	var cache := {}
	_convert(root, cache, pal)
	_neutral_table(root, pal)
	_tune_lights(root, pal)
	_add_fill(camera, pal)
	# 选中木块时叠加的提亮色：暖色在冷调里会变成一块橙，跟色板走。
	var overlay := root.get("_highlight_overlay") as StandardMaterial3D
	if overlay != null and pal.has("highlight"):
		overlay.albedo_color = pal["highlight"]
	return _add_post(camera, pal)


## 后来才加进场景的模型（比如重开一局）也能单独补一次。
static func convert_tree(root: Node) -> void:
	_convert(root, {}, {})


static func _convert(node: Node, cache: Dictionary, pal: Dictionary) -> void:
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as StandardMaterial3D
			var toon := _toon_for(src, cache, pal)
			if toon != null:
				mi.set_surface_override_material(s, toon)
	var mmi := node as MultiMeshInstance3D
	if mmi != null and mmi.multimesh != null and mmi.multimesh.mesh is PrimitiveMesh:
		var prim := mmi.multimesh.mesh as PrimitiveMesh
		var toon2 := _toon_for(prim.material as StandardMaterial3D, cache, pal)
		if toon2 != null:
			mmi.material_override = toon2
	for child in node.get_children():
		_convert(child, cache, pal)


static func _toon_for(src: StandardMaterial3D, cache: Dictionary, pal: Dictionary) -> Material:
	if src == null:
		return null
	if src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return null
	if src.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return null
	if cache.has(src):
		return cache[src]
	if pal.get("plain_material", false):
		# 素模：白色、不带贴图的普通材质（和引擎默认材质一样），所有木块、铜活、桌面共用。
		if not cache.has(&"_plain"):
			var plain := StandardMaterial3D.new()
			plain.albedo_color = Color.WHITE
			plain.roughness = 1.0
			cache[&"_plain"] = plain
		cache[src] = cache[&"_plain"]
		return cache[src]
	var mat := ShaderMaterial.new()
	mat.shader = TOON_SHADER
	mat.set_shader_parameter("albedo", src.albedo_color)
	if src.albedo_texture != null:
		mat.set_shader_parameter("albedo_tex", src.albedo_texture)
	if src.normal_enabled and src.normal_texture != null:
		mat.set_shader_parameter("normal_tex", src.normal_texture)
		mat.set_shader_parameter("use_normal", true)
	# 金属件（铜活）贴图本来就暗，压平少一点，边光多一点，免得糊成一片。
	if src.metallic > 0.3:
		# 加一层暖黄，让后处理认得出它“有颜色”，保留成旧铜 / 旧金，而不是被当成灰色映射成白。
		mat.set_shader_parameter("albedo", src.albedo_color * Color(0.85, 0.68, 0.4))
		mat.set_shader_parameter("flatten", 0.3)
		mat.set_shader_parameter("rim", 0.35)
	elif src.albedo_texture != null:
		# 木头本体（有贴图、不是金属）：漆灰底模拟的参数只给它。
		for key: String in _GROUND_KEYS:
			if pal.has(key):
				mat.set_shader_parameter(key, pal[key])
	cache[src] = mat
	return mat


## 桌面换成中性灰：它的颜色完全交给渐变（不然褐色会被当成“有颜色”保留下来）。
static func _neutral_table(root: Node, pal: Dictionary) -> void:
	var table := root.find_child("Table", true, false) as MeshInstance3D
	if table == null:
		return
	var mat := table.get_active_material(0) as ShaderMaterial
	if mat != null:
		var dup := mat.duplicate() as ShaderMaterial
		var g: float = pal.get("table_grey", 0.42)
		dup.set_shader_parameter("albedo", Color(g, g, g))
		table.set_surface_override_material(0, dup)
	if pal.has("fog_start"):
		# 有远雾时把桌面铺大，边缘落在雾里，看不到“桌子到头了”。
		table.scale = Vector3(4.0, 1.0, 4.0)


## 补光挂在镜头上（跟着镜头走），偏左上一点，照亮镜头看得到的那些背光面。
static func _add_fill(camera: Camera3D, pal: Dictionary) -> void:
	if not pal.has("fill_energy"):
		return
	var fill := OmniLight3D.new()
	fill.name = "ToonFill"
	fill.light_energy = pal["fill_energy"]
	fill.light_color = pal.get("fill_color", Color.WHITE)
	fill.omni_range = pal.get("fill_range", 6.0)
	fill.omni_attenuation = 0.6
	fill.shadow_enabled = false
	fill.light_specular = 0.0
	fill.position = Vector3(-0.8, 0.5, 0.0)
	camera.add_child(fill)


static func _tune_lights(root: Node, pal: Dictionary) -> void:
	for child in root.get_children():
		var sun := child as DirectionalLight3D
		if sun != null:
			sun.shadow_blur = 0.25
			sun.light_energy = pal.get("sun_energy", 2.2)
			sun.light_color = pal.get("sun_color", Color.WHITE)
		var we := child as WorldEnvironment
		if we != null and we.environment != null:
			we.environment.ambient_light_color = pal.get("ambient_color", Color(0.5, 0.52, 0.58))
			we.environment.ambient_light_energy = pal.get("ambient_energy", 0.35)
			we.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR


static func _add_post(camera: Camera3D, pal: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = POST_SHADER
	var grad := Gradient.new()
	var stops: Array = pal["ramp"]
	grad.offsets = PackedFloat32Array(stops.map(func(s: Array) -> float: return s[0]))
	grad.colors = PackedColorArray(stops.map(func(s: Array) -> Color: return s[1]))
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	tex.width = 256
	mat.set_shader_parameter("ramp", tex)
	for key: String in pal:
		if not _NON_POST_KEYS.has(key) and not _GROUND_KEYS.has(key):
			mat.set_shader_parameter(key, pal[key])
	var quad := MeshInstance3D.new()
	quad.name = "ToonPost"
	var mesh := QuadMesh.new()
	quad.mesh = mesh
	quad.material_override = mat
	quad.extra_cull_margin = 16384.0
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 透明队列里最先画（排得最远），幽灵轮廓、墨记这些半透明的再叠在它上面。
	quad.sorting_offset = -10000.0
	quad.position = Vector3(0, 0, -camera.near * 2.0)
	camera.add_child(quad)
	return mat
