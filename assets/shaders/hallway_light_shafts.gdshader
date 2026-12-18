shader_type canvas_item;
render_mode unshaded, blend_add;
#include "res://assets/shaders/dream_wave.gdshaderinc"
// 斜着落进河段的淡光（2026-12-18 改：会慢慢变的光）。
// 光柱的宽窄和边缘由「横向位置 × 时间」的二维噪声决定，时间是噪声的一维而
// 不是平移，所以光柱不是整体滑走，而是在原地慢慢变粗变细、裂开又合上；
// 沿着光柱方向再叠一层慢慢往下飘的噪声，亮度一段亮一段暗，像穿过雾里的灰尘。
// 边缘很软，往下逐渐散进雾里。加色混合，很淡。挂在 ColorRect 上。

uniform vec4 shaft_color : source_color = vec4(0.62, 0.70, 0.66, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.12;
// 光往哪边斜（每往下 1px 横移多少 px）。
uniform float slant = 0.35;
// 光柱的大致宽度（世界 px）。
uniform float band_scale = 150.0;
// 形状变化的快慢（越大变得越快）。
uniform float morph_speed = 0.06;
// 沿光柱往下飘的亮斑速度（世界 px / 秒）。
uniform float dust_speed = 18.0;
// 边缘软硬：越大越软、越融进周围。
uniform float edge_softness : hint_range(0.05, 0.6) = 0.32;
uniform float parallax : hint_range(-1.0, 1.0) = 0.2;
uniform float side_fade : hint_range(0.0, 0.5) = 0.18;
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
	float amp = 0.55;
	for (int i = 0; i < 4; i++) {
		v += amp * gnoise(p);
		p = p * 2.07 + vec2(19.0, 7.0);
		amp *= 0.5;
	}
	return v * 0.5 + 0.5;
}

void fragment() {
	vec2 pos = mix(world_pos, screen_pos, parallax);
	float across = (pos.x - pos.y * slant) / band_scale;
	float t = TIME * morph_speed;

	// 光柱本身：横向噪声，时间作第二维 → 原地变形。轻微域扭曲让边缘弯一点。
	float warp = gnoise(vec2(across * 0.7, pos.y / 260.0 + t * 0.5)) * 0.35;
	float n = fbm(vec2(across + warp, t));
	float c = 0.56;
	float shafts = smoothstep(c - edge_softness * 0.5, c + edge_softness * 0.5, n);
	// 再乘一层更慢更宽的噪声：有时整片暗下去，有时亮起来。
	shafts *= 0.45 + 0.55 * smoothstep(0.3, 0.7, fbm(vec2(across * 0.35 + 40.0, t * 0.6)));

	// 沿光柱的亮斑，慢慢往下飘。
	float along = (pos.y - TIME * dust_speed) / 220.0;
	float dust = fbm(vec2(across * 1.3 + 7.0, along));
	shafts *= 0.55 + 0.6 * smoothstep(0.35, 0.75, dust);

	// 顶上浓，往下散进雾里；顶端也淡入，不出硬边。
	float vertical = smoothstep(0.0, 0.15, UV.y) * pow(1.0 - UV.y, 1.4);
	float sides = smoothstep(0.0, side_fade, UV.x) * (1.0 - smoothstep(1.0 - side_fade, 1.0, UV.x));
	float breathe = 0.85 + 0.15 * sin(TIME * 0.35);
	float a = shafts * vertical * sides * intensity * breathe * dream_visibility;
	COLOR = vec4(shaft_color.rgb, clamp(a, 0.0, 1.0));
	COLOR.a *= 1.0 - ink_coverage(SCREEN_UV);
}
