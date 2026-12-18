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
}
