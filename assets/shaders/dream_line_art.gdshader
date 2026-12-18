shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/dream_wave.gdshaderinc"

// 只有波前画在世界上方。内沿洇墨，外沿留一道断续的粉紫细线，收招时偏紫。
uniform bool returning = false;

void fragment() {
	float d = ink_distance(SCREEN_UV);
	float r = abs(d);
	vec2 p = (SCREEN_UV - dream_wave.xy) * vec2(dream_wave.w, 1.0);
	float grain = ink_hash(floor(p * vec2(460.0, 760.0)));
	float brush = ink_noise(p * 32.0);
	float wash = (1.0 - smoothstep(0.0, 0.052, r)) * (0.23 + 0.24 * grain);
	float edge = 1.0 - smoothstep(0.0007, 0.0048, r);
	float echo = (1.0 - smoothstep(0.0006, 0.0025, abs(d + 0.023))) * smoothstep(0.37, 0.68, brush);
	float dust = step(0.953, grain) * (1.0 - smoothstep(0.0, 0.081, r));
	float light = max(edge, max(echo, dust));
	vec3 rim = returning ? vec3(0.79, 0.49, 1.0) : vec3(1.0, 0.69, 0.94);
	vec3 ink = vec3(0.075, 0.046, 0.102);
	COLOR = vec4(mix(ink, rim, max(light, smoothstep(-0.004, 0.012, d))),
		min(0.88, wash + 0.78 * light));
}
