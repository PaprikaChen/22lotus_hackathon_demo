shader_type canvas_item;
#include "res://assets/shaders/dream_paint.gdshaderinc"

// 从桩脚剥落。预警期间留住可踩的上沿，碰撞撤掉时才让墨边爬到顶端。
uniform float scatter : hint_range(0.0, 1.0) = 0.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 art = dream_paint(COLOR, tint, UV, SCREEN_UV);
	if (scatter > 0.0 && art.a > 0.0) {
		float fibers = ink_noise(vec2(UV.x + 0.12 * UV.y, UV.y) * vec2(56.0, 25.0));
		float flecks = ink_noise(UV * vec2(159.0, 134.0) + 19.5);
		float cut = UV.y + 0.25 * (fibers - 0.5) + 0.11 * (flecks - 0.5);
		float edge = mix(1.13, -0.10, scatter);
		float ink_rim = smoothstep(edge - 0.14, edge, cut) * (1.0 - smoothstep(edge, edge + 0.1, cut));
		art.rgb = mix(art.rgb, vec3(0.39, 0.27, 0.42), ink_rim * 0.68);
		art.a *= 1.0 - smoothstep(edge - 0.03, edge + 0.055, cut) * (0.60 + 0.40 * flecks);
	}
	COLOR = art;
}
