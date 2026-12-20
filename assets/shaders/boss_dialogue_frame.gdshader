shader_type canvas_item;
// 家丁对白框：从常规对话框的轮廓（距离场）长出来的一团纯黑。轮廓一直在蠕动，
// 边上的瘤各自错拍胀起又缩回，近处的墨珠胀大时连回本体，整团还在不齐地呼吸。
// TIME 在世界暂停时照走，所以暂停的演出里它也在动。
// 距离以距离场纹素计（对话框原图的 1/4），负值在框内。

uniform sampler2D shape_sdf : filter_linear, repeat_disable;
// 与 tools/build_boss_dialogue_sdf.py 的 RANGE 一致。
uniform float sdf_range = 48.0;
// 0 = 还没长出来，1 = 常态；开框时由脚本从 0 弹到 1。
uniform float appear : hint_range(0.0, 1.5) = 1.0;
// 鼓包与蠕动的总强度。
uniform float agitation : hint_range(0.0, 2.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	float n = hash21(p);
	return vec2(n, hash21(p + n + 17.31));
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		sum += amp * value_noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		amp *= 0.5;
	}
	return sum;
}

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

float base_distance(vec2 p, vec2 size) {
	return (0.5 - texture(shape_sdf, p / size).r) * 2.0 * sdf_range;
}

// 一层瘤：每格一颗，只长在原轮廓附近（框内一点到框外一段），按各自的节拍胀缩。
float lumps(vec2 p, vec2 size, float cell, float speed, float reach, float seed) {
	float result = 1e3;
	vec2 home = floor(p / cell);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 id = home + vec2(float(x), float(y));
			vec2 rnd = hash22(id + seed);
			float t = TIME * speed * (0.6 + 0.8 * rnd.x) + rnd.y * 7.0;
			// 瘤根在格子里慢慢游走。
			vec2 center = (id + 0.2 + 0.6 * rnd
				+ 0.18 * vec2(sin(t * 1.3 + rnd.x * 6.28), cos(t * 0.9 + rnd.y * 6.28))) * cell;
			float edge = base_distance(center, size);
			float near = 1.0 - smoothstep(reach * 0.45, reach, abs(edge - reach * 0.25));
			// 胀得快、缩得慢，中间停一下；不同瘤错开，任何时候都有几颗在长。
			float phase = fract(t * 0.23);
			float pulse = smoothstep(0.0, 0.22, phase) * (1.0 - smoothstep(0.42, 0.95, phase));
			float radius = cell * (0.32 + 0.38 * hash21(id + seed + 3.1)) * pulse * near;
			float d = length(p - center) - radius + (1.0 - pulse * near) * cell;
			result = smin(result, d, cell * 0.35);
		}
	}
	return result;
}

void fragment() {
	vec2 size = vec2(textureSize(shape_sdf, 0));
	vec2 p = UV * size;
	float t = TIME;
	float extra = max(agitation - 1.0, 0.0);
	float wild = min(agitation, 1.0) + extra * 0.32;
	// 轮廓整体像一层活皮在下面拱：低频扭曲，两轴各走各的。
	vec2 flow = vec2(fbm(p * 0.016 + vec2(t * 0.23, -t * 0.11)),
		fbm(p * 0.016 + vec2(5.2 - t * 0.17, 1.3 + t * 0.2))) - 0.5;
	vec2 q = p + flow * 16.0 * wild;
	float d = base_distance(q, size);
	// 不齐的呼吸：两拍叠在一起，偶尔一大口。
	float breathe = 0.55 * sin(t * 1.9) + 0.3 * sin(t * 3.1 + 1.3) + 0.45 * pow(max(sin(t * 0.7 + 0.4), 0.0), 6.0);
	d -= (1.5 + 2.2 * breathe) * wild + extra * 7.0;
	// 瘤也跟着皮下的扭曲走，不是一颗颗正圆。
	float swell = smin(lumps(q, size, 34.0, 0.9, 30.0, 0.0), lumps(q, size, 19.0, 1.6, 18.0, 41.0), 6.0);
	// 强脉动只鼓起轮廓，避免把远离框边、半径为零的格子也扩成墨点。
	d = smin(d, swell + max(1.0 - agitation, 0.0) * 40.0 - extra * 4.0, 9.0);
	// 乱：表皮上细碎的毛刺，比扭曲快得多。
	d += (fbm(p * 0.11 + vec2(t * 0.9, t * 0.6)) - 0.5) * 5.0 * wild;
	// 开框：从里往外涌出来。
	d += (1.0 - appear) * sdf_range * 1.4;
	float aa = max(fwidth(d), 0.001) * 0.75;
	COLOR = vec4(0.0, 0.0, 0.0, 1.0 - smoothstep(-aa, aa, d));
}
