shader_type canvas_item;
// 皮影落点的投影：平时是一层糊开的淡影；拿起对应的皮影时（highlight = 1）收清楚，
// 并透出皮影本来的颜色，色调和第一幕的船影一致。
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float highlight : hint_range(0.0, 1.0) = 0.0;
uniform float blur_pixels = 7.0;
uniform vec3 ink : source_color = vec3(0.17, 0.15, 0.17);
uniform vec3 glow_tint = vec3(1.0, 0.92, 0.75);
const float MARGIN = 14.0;

void vertex() {
	// 贴图裁得很紧，四周多留一圈给糊开的边。
	vec2 margin = (UV * 2.0 - 1.0) * MARGIN;
	VERTEX += margin;
	UV += margin * TEXTURE_PIXEL_SIZE;
}

vec4 cloth(sampler2D tex, vec2 uv) {
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	return texture(tex, uv) * inside.x * inside.y;
}

void fragment() {
	vec2 r = TEXTURE_PIXEL_SIZE * blur_pixels * (1.0 - highlight);
	float soft = cloth(TEXTURE, UV).a * 2.0;
	for (int i = 0; i < 8; i++) {
		float turn = TAU * float(i) / 8.0;
		vec2 dir = vec2(cos(turn), sin(turn));
		soft += cloth(TEXTURE, UV + dir * r).a + cloth(TEXTURE, UV + dir * r * 0.5).a;
	}
	soft /= 18.0;
	vec3 lit = cloth(TEXTURE, UV).rgb * glow_tint;
	COLOR = vec4(mix(ink, lit, highlight), soft * strength);
}
