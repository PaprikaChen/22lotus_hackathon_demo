shader_type canvas_item;
// 家丁仍在窗墙后。以领口为支点探身、低头，溢墨只沿双肩生长，保留帽子与脸部原画。
#include "res://assets/shaders/dream_wave.gdshaderinc"
uniform float obscured = 0.0;
uniform float lower_head = 0.0;
uniform float seep = 0.0;
uniform float pulse = 0.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
	vec2 margin = (UV * 2.0 - 1.0) * vec2(28.0, 0.0);
	VERTEX += margin;
	UV += margin * TEXTURE_PIXEL_SIZE;
}

void fragment() {
	vec2 p = UV;
	float head = 1.0 - smoothstep(.36, .56, p.y);
	p.y -= lower_head * head * (.029 + .018 * (p.x - .5));
	p.x += lower_head * head * .018;
	vec4 face = texture(TEXTURE, p);
	if (obscured > .0) {
		vec2 r = TEXTURE_PIXEL_SIZE * (3.6 * obscured);
		face = (face + texture(TEXTURE, p + r) + texture(TEXTURE, p - r)
				+ texture(TEXTURE, p + vec2(-r.x, r.y)) + texture(TEXTURE, p + vec2(r.x, -r.y))) * .2;
		face.rgb = mix(face.rgb, vec3(.035, .018, .045), obscured);
	}
	face.a *= step(0., p.x) * step(p.x, 1.) * step(0., p.y);
	float side = abs(p.x - .50);
	float curl = ink_noise(p * vec2(13., 9.) + vec2(.0, TIME * .85));
	float tooth = ink_noise(p * vec2(83., 66.));
	float line = .52 - seep * (.09 + .075 * curl + .02 * pulse) + .29 * side;
	float edge = p.y - line + .018 * tooth;
	float stain = smoothstep(-.012, .004, edge) * (1. - smoothstep(.64, .76, p.y))
			* (1. - smoothstep(.35, .58 + .07 * curl, side)) * smoothstep(.025, .16, side) * seep;
	face.rgb = mix(face.rgb, vec3(.014, .007, .022) * (.55 + tooth), stain);
	face.a = max(face.a, stain);
	COLOR = face * tint;
}
