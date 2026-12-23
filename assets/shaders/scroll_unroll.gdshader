shader_type canvas_item;
// 画卷展开：整张展开图里，天杆那一截不动，地轴那一截从天杆底下一路垂到原位，
// 中间的画心跟着露出来。unroll = 0 卷着（只见两根轴），1 = 原图。

uniform float unroll : hint_range(0.0, 1.0) = 1.0;
// 天杆的下沿、地轴的上沿，都是图高的比例（portrait_open.png：45 / 532，图高 578）。
uniform float top_rod_end : hint_range(0.0, 1.0) = 0.0779;
uniform float bottom_rod_start : hint_range(0.0, 1.0) = 0.9204;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float edge = mix(top_rod_end, bottom_rod_start, unroll);
	float shifted = UV.y - edge + bottom_rod_start;
	float v = UV.y < edge ? UV.y : min(shifted, 1.0);
	vec4 art = textureLod(TEXTURE, vec2(UV.x, v), 0.0);
	art.a *= step(shifted, 1.0);
	COLOR = art * tint;
}
