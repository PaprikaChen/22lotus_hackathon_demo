shader_type canvas_item;
render_mode unshaded;

uniform vec4 mist_color : source_color = vec4(0.50, 0.60, 0.65, 1.0);
uniform float opacity = 0.20;
uniform float drift = 0.12;
uniform float phase = 0.0;
uniform float dream_visibility = 1.0;

float cell_value(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

float smooth_noise(vec2 pos) {
	vec2 cell = floor(pos);
	vec2 t = smoothstep(vec2(0.0), vec2(1.0), fract(pos));
	return mix(
		mix(cell_value(cell), cell_value(cell + vec2(1.0, 0.0)), t.x),
		mix(cell_value(cell + vec2(0.0, 1.0)), cell_value(cell + vec2(1.0)), t.x),
		t.y
	);
}

float wisp(vec2 uv, vec2 center, vec2 extent, float offset) {
	float travel = TIME * drift + offset + phase;
	center.x += sin(travel) * 0.032;
	center.y += sin(travel * 0.73 + 2.0) * 0.042;
	vec2 local = (uv - center) / extent;
	float curl = smooth_noise(vec2(local.x * 2.0 - travel, offset));
	local.y += (curl - 0.5) * 0.62;
	float edge = 1.0 - smoothstep(0.12, 1.0, length(local));
	float body = smooth_noise(local * vec2(2.8, 1.5) - vec2(travel * 1.5, offset));
	return edge * smoothstep(0.14, 0.74, body);
}

void fragment() {
	// Separate wisps with completely transparent air between them.
	float first = wisp(UV, vec2(0.21, 0.62), vec2(0.15, 0.13), 0.8);
	float second = wisp(UV, vec2(0.49, 0.47), vec2(0.18, 0.16), 4.1);
	float third = wisp(UV, vec2(0.77, 0.65), vec2(0.16, 0.12), 7.3);
	float coverage = max(first * 0.87, max(second, third * 0.90));
	COLOR = vec4(mist_color.rgb, opacity * dream_visibility * coverage);
}
