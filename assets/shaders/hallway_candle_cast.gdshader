shader_type canvas_item;
render_mode unshaded, blend_mul;
#include "res://assets/shaders/dream_wave.gdshaderinc"

uniform vec4 candle;
uniform float nightmare = 0.;
uniform sampler2D receiver : filter_linear, repeat_disable;
uniform vec4 wall_rect;
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0., 1.)).xy;
}

void fragment() {
	vec2 uv = (world - wall_rect.xy) / wall_rect.zw;
	vec2 margin = min(uv, 1. - uv) * wall_rect.zw;
	float wall = texture(receiver, uv).r * smoothstep(0., 3., min(margin.x, margin.y));
	// 近物在纸上的半影要比母亲更软，沿投影边缘抹开，保留原图缝隙。
	vec2 tap = TEXTURE_PIXEL_SIZE * 2.6;
	float shape = COLOR.a * .2;
	shape += .1 * (texture(TEXTURE, UV + tap).a + texture(TEXTURE, UV - tap).a
		+ texture(TEXTURE, UV + vec2(tap.x, -tap.y)).a + texture(TEXTURE, UV - vec2(tap.x, -tap.y)).a
		+ texture(TEXTURE, UV + vec2(tap.x, 0.)).a + texture(TEXTURE, UV - vec2(tap.x, 0.)).a
		+ texture(TEXTURE, UV + vec2(0., tap.y)).a + texture(TEXTURE, UV - vec2(0., tap.y)).a);
	vec2 edge = min(UV, 1. - UV) / TEXTURE_PIXEL_SIZE;
	shape *= smoothstep(0., 3., min(edge.x, edge.y));
	float lit = 1. - smoothstep(42., 298., distance(world, candle.xy));
	float strength = .145 * lit * candle.z * wall * shape * (1. - ink_coverage(SCREEN_UV));
	COLOR = vec4(1. - mix(vec3(1., 1., .71), vec3(1., .74, .94), nightmare) * strength, 1.);
}
