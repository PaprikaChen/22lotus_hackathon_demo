shader_type canvas_item;
render_mode blend_add, unshaded;

// 铜镜反光：一道斜光从镜面左上扫到右下，镜缘外一圈很淡的晕，
// 光带经过左上镜缘时那一点闪一下星芒。叠加混合，只往上加亮。
// 画在一块盖住镜面（外加一圈晕）的矩形上，镜面是矩形中心的椭圆。

// 0 → 1：光带从一侧扫到另一侧。
uniform float progress : hint_range(0.0, 1.0) = 0.0;
// 总亮度包络（脚本按时间推，开头淡入、末尾淡出）。
uniform float intensity : hint_range(0.0, 2.0) = 0.0;
uniform vec4 glow_color : source_color = vec4(1.0, 0.9, 0.74, 1.0);
// 矩形半宽 / 椭圆半径：矩形比镜面大多少（留给外晕）。
uniform vec2 rect_over_radius = vec2(1.6, 1.4);
// 光带的走向（镜面归一化坐标里，垂直于光带的方向）。
uniform vec2 sweep_dir = vec2(0.8, 0.6);
uniform float band_width = 0.16;
// 光带后面跟着的细光带：相对主光带的距离与亮度。
uniform float trail_gap = 0.34;
uniform float trail_strength = 0.45;
uniform float halo_strength = 0.22;
// 星芒落在镜缘的位置（镜面归一化坐标，单位圆上）。
uniform vec2 star_pos = vec2(-0.5, -0.72);
uniform float star_strength = 0.9;

void fragment() {
	// 镜面归一化坐标：椭圆 = 单位圆。
	vec2 p = (UV - 0.5) * 2.0 * rect_over_radius;
	float r = length(p);
	float inside = 1.0 - smoothstep(0.9, 1.0, r);

	vec2 dir = normalize(sweep_dir);
	float d = dot(p, dir);
	float pos = mix(-1.9, 1.9, progress);
	float band = exp(-pow((d - pos) / band_width, 2.0));
	float trail = exp(-pow((d - (pos - trail_gap)) / (band_width * 0.45), 2.0)) * trail_strength;
	float sweep = (band + trail) * inside;

	// 外晕：贴着镜缘往外散，随光带经过镜心最亮。
	float halo = exp(-pow(max(r - 0.95, 0.0) * 3.2, 2.0)) * (1.0 - inside * 0.6);
	halo *= halo_strength * (1.0 - abs(progress - 0.5) * 1.4);

	// 星芒：十字光 + 一点芯，光带扫到这里时亮起。
	vec2 q = p - star_pos;
	float cross = exp(-abs(q.x) * 30.0 - abs(q.y) * 4.5) + exp(-abs(q.y) * 30.0 - abs(q.x) * 4.5);
	float core = exp(-dot(q, q) * 60.0);
	float star_d = dot(star_pos, dir);
	float star_t = exp(-pow((star_d - pos) / 0.35, 2.0));
	float star = (cross * 0.55 + core) * star_t * star_strength;

	float a = (sweep * 0.85 + max(halo, 0.0) + star) * intensity;
	COLOR = vec4(glow_color.rgb * a, 1.0);
}
