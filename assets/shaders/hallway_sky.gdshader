shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/dream_wave.gdshaderinc"
// 游廊河段的天空（2026-12-18）：四段颜色渐变 + 地平线光晕 + 两层噪声云 + 地平线雾带。
// 盖在 far_base 的天空部分上（地平线以下的水面不盖）。天空几乎钉在屏幕上
// （parallax 接近 1），读起来无限远；云比天空稍快一点，近云再快一点。

// 渐变：UV.y 0 = 顶，1 = 地平线。
uniform vec4 color_top : source_color = vec4(0.20, 0.22, 0.30, 1.0);
uniform vec4 color_upper : source_color = vec4(0.36, 0.38, 0.48, 1.0);
uniform vec4 color_lower : source_color = vec4(0.62, 0.56, 0.60, 1.0);
uniform vec4 color_horizon : source_color = vec4(0.86, 0.78, 0.70, 1.0);
uniform float stop_upper : hint_range(0.0, 1.0) = 0.35;
uniform float stop_lower : hint_range(0.0, 1.0) = 0.7;

// 地平线光晕 / 月亮：横向按屏幕比例摆（天空几乎不动，它就总在画面那一处，
// 随相机只漂 1 - parallax 那么多），纵向用世界 y。
uniform vec4 glow_color : source_color = vec4(1.0, 0.86, 0.70, 1.0);
uniform float glow_screen_x : hint_range(0.0, 1.0) = 0.62;
uniform float glow_world_y = 520.0;
uniform float glow_anchor_x = 3900.0;
uniform vec2 glow_radius = vec2(900.0, 380.0);
uniform float glow_strength : hint_range(0.0, 1.0) = 0.35;

// 云：远层大而慢，近层小而快。
uniform vec4 cloud_light : source_color = vec4(0.92, 0.86, 0.82, 1.0);
uniform vec4 cloud_shadow : source_color = vec4(0.48, 0.46, 0.54, 1.0);
uniform float cloud_far_opacity : hint_range(0.0, 1.0) = 0.55;
uniform float cloud_near_opacity : hint_range(0.0, 1.0) = 0.65;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.55;
uniform float cloud_scale = 190.0;
uniform float cloud_speed = 6.0;
// 云带的竖向范围（UV.y）：中心、半宽。
uniform vec2 cloud_band = vec2(0.8, 0.22);
// 云边缘软硬（越小越像画出来的云边）。
uniform float cloud_edge : hint_range(0.01, 0.4) = 0.07;

uniform vec4 horizon_mist : source_color = vec4(0.80, 0.80, 0.78, 1.0);
uniform float horizon_mist_strength : hint_range(0.0, 1.0) = 0.25;
// 纸本/绢本的细颗粒，和画面的手绘质感对上。
uniform float grain : hint_range(0.0, 0.2) = 0.035;
uniform float parallax : hint_range(0.0, 1.0) = 0.92;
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
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 5; i++) {
		v += amp * gnoise(p);
		p = rot * p * 2.02 + vec2(13.0, 7.0);
		amp *= 0.5;
	}
	return v * 0.5 + 0.5;
}

vec3 gradient(float y) {
	vec3 c = mix(color_top.rgb, color_upper.rgb, smoothstep(0.0, stop_upper, y));
	c = mix(c, color_lower.rgb, smoothstep(stop_upper, stop_lower, y));
	return mix(c, color_horizon.rgb, smoothstep(stop_lower, 1.0, y));
}

// 一层云：返回 (覆盖, 明暗)。横向拉长的云带，边缘收得比雾紧，顶上受光、底下压暗。
vec2 cloud_layer(vec2 p, float t, float coverage) {
	vec2 q = vec2(fbm(p + vec2(0.0, t * 0.02)), fbm(p + vec2(3.1, 7.7)));
	float d = fbm(p + 1.2 * q);
	d = clamp((d - 0.5) * 2.6 + 0.5, 0.0, 1.0);
	float d_up = fbm(p + 1.2 * q + vec2(0.0, -0.09));
	d_up = clamp((d_up - 0.5) * 2.6 + 0.5, 0.0, 1.0);
	float cov = smoothstep(1.0 - coverage - cloud_edge, 1.0 - coverage + cloud_edge, d);
	// 上面密度低（d_up 小）→ 这里是云顶 → 亮。
	float lit = clamp(0.45 + (d - d_up) * 4.0, 0.0, 1.0);
	return vec2(cov, lit);
}

void fragment() {
	vec2 cam = world_pos - screen_pos; // 屏幕左上角的世界坐标
	float y = UV.y;
	vec3 col = gradient(y);

	// 光晕：中心跟着相机移动 parallax 那么多（几乎钉在屏幕上）。
	vec2 vp = vec2(1472.0, 828.0);
	vec2 glow_c = vec2(cam.x + glow_screen_x * vp.x, glow_world_y);
	glow_c.x -= (cam.x + vp.x * 0.5 - glow_anchor_x) * (1.0 - parallax);
	vec2 gd = (world_pos - glow_c) / glow_radius;
	float glow = exp(-dot(gd, gd) * 1.6) * glow_strength;
	col = mix(col, glow_color.rgb, clamp(glow, 0.0, 1.0));

	float t = TIME * cloud_speed;
	float band = 1.0 - smoothstep(0.0, cloud_band.y, abs(y - cloud_band.x));
	// 远云：更大、更慢、更淡，偏向背景色。
	vec2 pf = (world_pos - cam * parallax - vec2(t * 0.5, 0.0)) / (cloud_scale * 1.6) * vec2(0.22, 1.0);
	vec2 far = cloud_layer(pf + vec2(11.0, 3.0), t, cloud_coverage * 0.9);
	vec3 far_col = mix(mix(cloud_shadow.rgb, col, 0.35), mix(cloud_light.rgb, col, 0.25), far.y);
	col = mix(col, far_col, far.x * band * cloud_far_opacity * dream_visibility);
	// 近云：视差小一点（离得近），更清楚。
	float pn_par = parallax - 0.12;
	vec2 pn = (world_pos - cam * pn_par - vec2(t, 0.0)) / cloud_scale * vec2(0.2, 1.0);
	float band_near = 1.0 - smoothstep(0.0, cloud_band.y * 0.8, abs(y - (cloud_band.x + 0.04)));
	vec2 near = cloud_layer(pn + vec2(-5.0, 9.0), t, cloud_coverage);
	vec3 near_col = mix(cloud_shadow.rgb, cloud_light.rgb, near.y);
	// 云挨着光晕的那一侧被照亮。
	near_col = mix(near_col, glow_color.rgb, glow * 0.8);
	col = mix(col, near_col, near.x * band_near * cloud_near_opacity * dream_visibility);

	// 地平线雾带。
	float mist = smoothstep(0.86, 1.0, y) * horizon_mist_strength;
	col = mix(col, horizon_mist.rgb, mist);

	float g = fract(sin(dot(floor(world_pos), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	col += g * grain;
	COLOR = vec4(col, 1.0);
	COLOR.a *= 1.0 - ink_coverage(SCREEN_UV);
}
