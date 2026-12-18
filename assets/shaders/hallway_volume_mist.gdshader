shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/dream_wave.gdshaderinc"
// 游廊河段的体积雾（2026-12-18）：世界坐标里的 fBm + 域扭曲，不随矩形拉伸；
// 朝光源方向再采一次密度，差值当明暗，读起来像有厚度的雾团而不是一层纱。
// 矩形四边都软淡出，看不到边界。挂在 ColorRect 上，一层一种深度。

uniform vec4 shadow_color : source_color = vec4(0.30, 0.38, 0.42, 1.0);
uniform vec4 light_color : source_color = vec4(0.72, 0.80, 0.80, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.4;
// 雾团大小（世界 px，一个基础噪声周期）。越远的层越大越慢。
uniform float scale = 420.0;
// 漂移速度（世界 px / 秒）。
uniform vec2 wind = vec2(-14.0, 0.0);
// 0 = 跟世界一起动，1 = 钉在屏幕上；远处的层取 0.2~0.4，读起来更远；
// 负数 = 比世界移得更快，给最前面那层（离镜头近）。
uniform float parallax : hint_range(-1.0, 1.0) = 0.0;
// 覆盖率：越大越连成片，越小越碎成一缕缕。
uniform float coverage : hint_range(0.0, 1.0) = 0.5;
uniform float softness : hint_range(0.01, 1.0) = 0.35;
// 不管噪声怎样都铺着的一层薄底（空气本身的灰）。
uniform float base_haze : hint_range(0.0, 1.0) = 0.15;
// 竖向分布：UV.y 0 = 顶，1 = 底。雾贴着底（水面）最浓。
uniform float top_fade : hint_range(0.0, 1.0) = 0.45;
uniform float bottom_fade : hint_range(0.0, 1.0) = 0.12;
uniform float bottom_weight : hint_range(0.0, 4.0) = 1.2;
uniform float side_fade : hint_range(0.0, 0.5) = 0.12;
// 体积明暗：光从哪个方向来（屏幕方向），明暗对比多强。
uniform vec2 light_dir = vec2(0.35, -1.0);
uniform float shading : hint_range(0.0, 3.0) = 1.4;
uniform float seed = 0.0;
// 噪声对比：fBm 的值挤在 0.5 附近，拉开才看得出一团一团。
uniform float noise_contrast : hint_range(0.5, 4.0) = 2.2;
// 雾团横向拉长多少（越小越扁，贴水面的雾要扁）。
uniform float stretch : hint_range(0.1, 1.0) = 0.55;
uniform float dream_visibility = 1.0;

varying vec2 world_pos;
varying vec2 screen_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	screen_pos = (CANVAS_MATRIX * MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return -1.0 + 2.0 * fract(sin(p) * 43758.5453123);
}

// 梯度噪声（Perlin 式），比值噪声圆润，没有格子感。
float gnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(hash2(i), f);
	float b = dot(hash2(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
	float c = dot(hash2(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
	float d = dot(hash2(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 5; i++) {
		v += amp * gnoise(p);
		p = rot * p * 2.03 + vec2(17.0, 9.0);
		amp *= 0.5;
	}
	return v * 0.5 + 0.5;
}

float density(vec2 p, float t) {
	// 域扭曲：先用一层噪声把坐标拧一下，雾团就会卷、会拉丝。
	vec2 q = vec2(fbm(p + vec2(0.0, t * 0.11)), fbm(p + vec2(5.2, 1.3) - vec2(t * 0.07, 0.0)));
	float v = fbm(p + 1.6 * q + vec2(t * 0.05, seed));
	return clamp((v - 0.5) * noise_contrast + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 pos = mix(world_pos, screen_pos, parallax);
	float t = TIME;
	vec2 p = (pos - wind * t) / scale * vec2(stretch, 1.0) + vec2(seed * 3.7, seed);
	float d = density(p, t);
	// 朝光源退一步再采：前面（迎光面）密度低 → 亮，背光面暗。
	vec2 l = normalize(light_dir) * 0.06;
	float d_light = density(p + l, t);
	float lit = clamp(0.5 + (d - d_light) * shading * 6.0, 0.0, 1.0);

	float cloud = smoothstep(1.0 - coverage - softness * 0.5, 1.0 - coverage + softness * 0.5, d);
	float vertical = smoothstep(0.0, max(top_fade, 0.001), UV.y)
		* (1.0 - smoothstep(1.0 - max(bottom_fade, 0.001), 1.0, UV.y));
	float sides = smoothstep(0.0, max(side_fade, 0.001), UV.x)
		* (1.0 - smoothstep(1.0 - max(side_fade, 0.001), 1.0, UV.x));
	float sink = mix(1.0, pow(UV.y, 0.6), clamp(bottom_weight * 0.5, 0.0, 1.0));
	float a = (base_haze + (1.0 - base_haze) * cloud) * vertical * sides * sink;

	vec3 col = mix(shadow_color.rgb, light_color.rgb, lit * (0.55 + 0.45 * cloud));
	COLOR = vec4(col, clamp(a * opacity * dream_visibility, 0.0, 1.0));
	COLOR.a *= 1.0 - ink_coverage(SCREEN_UV);
}
