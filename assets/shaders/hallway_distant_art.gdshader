shader_type canvas_item;
#include "res://assets/shaders/dream_paint.gdshaderinc"
// 远景空气透视（2026-12-18 改：不再模糊）。远处的东西不是糊，而是被中间的空气
// "冲淡"：对比压低、饱和度降低、整体往雾色靠，暗部抬起来。前面再叠雾层出纵深。

uniform vec4 haze_color : source_color = vec4(0.42, 0.50, 0.53, 1.0);
// 往雾色靠多少（0 = 原画，1 = 全是雾色）。
uniform float haze : hint_range(0.0, 1.0) = 0.16;
uniform float desaturate : hint_range(0.0, 1.0) = 0.35;
// 对比度（1 = 原画）：围绕雾色的亮度收拢。
uniform float contrast : hint_range(0.0, 1.5) = 0.85;
// 越往下（靠近水面）雾越浓：按贴图 UV.y 再加这么多雾。
uniform float low_haze : hint_range(0.0, 1.0) = 0.12;
// 只给河后横木的线稿设淡墨雾，保留木头轮廓外的原画和独立的泪痕。
uniform float ink_haze : hint_range(0.0, 1.0) = 0.0;
// 倒梁的迎光上沿。默认关闭，其他远景仍用原材质。
uniform float stable_edge_light : hint_range(0.0, 1.0) = 0.0;

varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	vec3 art = src.rgb;
	float lightness = dot(art, vec3(0.2126, 0.7152, 0.0722));
	art = mix(art, vec3(lightness), desaturate);
	float pivot = dot(haze_color.rgb, vec3(0.2126, 0.7152, 0.0722));
	art = (art - pivot) * contrast + pivot;
	art = mix(art, haze_color.rgb, clamp(haze + low_haze * UV.y, 0.0, 1.0));
	COLOR = vec4(art, src.a) * sprite_tint;
	COLOR = dream_paint(COLOR, sprite_tint, UV, SCREEN_UV);
	if (ink_haze > 0.0) {
		float depth = smoothstep(.0, .95, UV.y);
		float amount = ink_haze * ink_coverage(SCREEN_UV) * mix(.60, 1., depth);
		COLOR.rgb = mix(COLOR.rgb, vec3(.43) * sprite_tint.rgb, amount);
	}
	if (stable_edge_light > 0.0) {
		float above = texture(TEXTURE, UV - vec2(0.0, 2.0 * TEXTURE_PIXEL_SIZE.y)).a;
		float edge = smoothstep(0.0, 0.9, src.a) * (1.0 - above) * (1.0 - smoothstep(0.68, 0.98, UV.y));
		vec3 wood_light = mix(vec3(0.87, 0.75, 0.60), vec3(0.78, 0.76, 0.72), ink_coverage(SCREEN_UV));
		COLOR.rgb = mix(COLOR.rgb, wood_light, stable_edge_light * edge);
	}
}
