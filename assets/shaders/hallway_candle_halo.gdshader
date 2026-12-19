shader_type canvas_item;
render_mode unshaded, blend_add;
#include "res://assets/shaders/dream_wave.gdshaderinc"
uniform vec4 candle;
uniform float nightmare = 0.;
varying vec2 delta;

void vertex() {
	delta = VERTEX;
}

void fragment() {
	// 保留原画火苗和风向，外圈的散射比内圈更偏紫。
	vec2 p = delta;
	p.x += candle.w * clamp(-p.y * .08, 0., 1.);
	p.y *= .85;
	float r = length(p);
	float inner = exp(-r * .185);
	float air = exp(-r * .057) * (1. - smoothstep(36., 63., r));
	vec3 glow = mix(vec3(.42, .275, .085), vec3(.44, .115, .236), nightmare) * inner
		+ mix(vec3(.185, .075, .024), vec3(.187, .029, .136), nightmare) * air;
	COLOR = vec4(glow * candle.z * (1. - ink_coverage(SCREEN_UV)), 1.);
}
