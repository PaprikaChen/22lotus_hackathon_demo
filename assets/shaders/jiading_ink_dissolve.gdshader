shader_type canvas_item;
#include "res://assets/shaders/dream_wave.gdshaderinc"

uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float ground_y;
uniform vec2 hold_point;
uniform float hold_radius = 0.0;
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	if (dissolve > 0.0) {
		float broad = ink_noise(world * vec2(0.033, 0.062));
		float fine = ink_noise(world * vec2(0.21, 0.14) + 17.0);
		float from_ground = clamp((ground_y - world.y) / 280.0, 0.0, 1.0);
		float grain = 0.51 * broad + 0.24 * fine + 0.25 * from_ground;
		if (hold_radius > 0.0) {
			grain = mix(grain, 1.01, 1.0 - smoothstep(hold_radius * 0.52, hold_radius, distance(world, hold_point)));
		}
		float edge = mix(-0.10, 1.15, dissolve);
		float pigment = 1.0 - smoothstep(0.04, 0.19, grain - edge);
		COLOR.rgb = mix(COLOR.rgb, vec3(0.12, 0.075, 0.14), pigment * 0.75);
		COLOR.a *= smoothstep(edge - 0.05, edge + 0.035, grain);
	}
}
