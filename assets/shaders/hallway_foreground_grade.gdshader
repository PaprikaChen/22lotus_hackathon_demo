shader_type canvas_item;
#include "res://assets/shaders/dream_paint.gdshaderinc"
// 前景调色：把原画按亮度映射到场景色板上（暗部 → 中间调 → 亮部三段渐变），
// 再和原画按 strength 混合。用于从远景挪近的美术（游廊河中间的柳树，在人物身后），
// 让它跟近处的深紫假山、粉紫天光同一个色调，不再是远景的灰绿。

uniform vec4 shadow_color : source_color = vec4(0.10, 0.08, 0.14, 1.0);
uniform vec4 mid_color : source_color = vec4(0.30, 0.27, 0.40, 1.0);
uniform vec4 light_color : source_color = vec4(0.58, 0.50, 0.60, 1.0);
// 0 = 原画，1 = 完全映射到色板。
uniform float strength : hint_range(0.0, 1.0) = 0.75;
// 对比度（1 = 原画），映射前围绕中间灰拉开。
uniform float contrast : hint_range(0.5, 2.0) = 1.15;

varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	float l = dot(src.rgb, vec3(0.2126, 0.7152, 0.0722));
	l = clamp((l - 0.5) * contrast + 0.5, 0.0, 1.0);
	vec3 graded = l < 0.5
		? mix(shadow_color.rgb, mid_color.rgb, l * 2.0)
		: mix(mid_color.rgb, light_color.rgb, (l - 0.5) * 2.0);
	COLOR = vec4(mix(src.rgb, graded, strength), src.a) * sprite_tint;
	COLOR = dream_paint(COLOR, sprite_tint, UV, SCREEN_UV);
}
