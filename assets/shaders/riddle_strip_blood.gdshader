shader_type canvas_item;
// 灯谜字条染血：TEXTURE = 白条；half_blood = 半红；full_blood = 全红。
// 第一次从纸尾往上洇；第二次从灯笼嘴里往下淌，一道一道的。湿的前沿颜色更深。

uniform sampler2D half_tex : filter_linear;
uniform sampler2D full_tex : filter_linear;
uniform float half_blood : hint_range(0.0, 1.0) = 0.0;
uniform float full_blood : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;

// 自己写 COLOR 会丢掉节点的 modulate（变暗、淡出），先留一份。
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.3) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// x = 已经洇到，y = 正湿着的前沿
vec2 soak(vec2 uv, float amount, float reach) {
	float n = noise(uv * vec2(4.0, 13.0)) * 0.6 + noise(uv * vec2(13.0, 45.0)) * 0.4;
	float front = amount * reach - (1.0 - uv.y) - n * 0.42;
	float wet = smoothstep(-0.07, 0.0, front) * (1.0 - smoothstep(0.0, 0.16, front));
	float done = smoothstep(0.85, 1.0, amount);
	return vec2(max(smoothstep(-0.05, 0.07, front), done), wet * (1.0 - done));
}

// 从嘴里淌下来：横向分成一道道血流，有快有慢。
vec2 pour(vec2 uv, float amount) {
	float lane = noise(vec2(uv.x * 9.0, 3.7)) * 0.62 + noise(vec2(uv.x * 23.0, 9.1)) * 0.38;
	float front = amount * 1.75 - uv.y - lane * 0.62 - noise(uv * vec2(20.0, 26.0)) * 0.06;
	float done = smoothstep(0.9, 1.0, amount);
	float wet = smoothstep(-0.02, 0.0, front) * (1.0 - smoothstep(0.0, 0.3, front));
	return vec2(max(smoothstep(-0.015, 0.02, front), done), wet * (1.0 - done));
}

void fragment() {
	vec4 paper = texture(TEXTURE, UV);
	vec2 first = soak(UV, half_blood, 1.15);
	vec2 second = pour(UV, full_blood);
	vec4 half_art = texture(half_tex, UV);
	// 半红的上半截本来就是白的，那里不画湿边。
	first.y *= smoothstep(0.03, 0.2, distance(paper.rgb, half_art.rgb));
	vec4 color = mix(paper, half_art, first.x);
	color = mix(color, texture(full_tex, UV), second.x);
	color.rgb = mix(color.rgb, vec3(0.30, 0.015, 0.03), max(first.y * 0.55, second.y * 0.7));
	COLOR = color * tint;
}
