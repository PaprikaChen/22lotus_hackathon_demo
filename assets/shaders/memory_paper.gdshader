shader_type canvas_item;
render_mode unshaded;

// The same uneven pencil edge works for the cloth tag and the paper sheet.
uniform vec2 surface_size = vec2(704.0, 460.0);
uniform vec4 base_color : source_color = vec4(0.76, 0.78, 0.77, 1.0);
uniform vec4 fibre_color : source_color = vec4(0.47, 0.52, 0.60, 1.0);
uniform vec4 ink_color : source_color = vec4(0.19, 0.21, 0.26, 1.0);
uniform float seed = 3.0;

float grain(vec2 position) {
	vec3 p = fract(vec3(position.xyx) * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float soft_noise(vec2 position) {
	vec2 cell = floor(position);
	vec2 weight = smoothstep(vec2(0.0), vec2(1.0), fract(position));
	return mix(
		mix(grain(cell), grain(cell + vec2(1.0, 0.0)), weight.x),
		mix(grain(cell + vec2(0.0, 1.0)), grain(cell + vec2(1.0)), weight.x),
		weight.y
	);
}

void fragment() {
	vec2 pixel = UV * surface_size;
	vec2 sample_point = pixel + vec2(seed * 71.0, seed * 19.0);
	float fleck = grain(floor(sample_point));
	float tooth = soft_noise(sample_point / vec2(2.0, 3.8));
	float wash = soft_noise(sample_point / vec2(154.0, 93.0));
	float clustered_grain = smoothstep(0.48, 0.95, tooth * 0.68 + fleck * 0.32);
	vec3 surface = mix(base_color.rgb, fibre_color.rgb, clustered_grain * 0.46 + wash * 0.14);
	surface += (fleck - 0.5) * 0.065;

	vec2 edge_distance = min(pixel, surface_size - pixel);
	float edge = min(edge_distance.x, edge_distance.y);
	float bite = 1.2 + soft_noise(sample_point * 0.072) * 3.4 + fleck * 1.8;
	float opacity = smoothstep(bite - 1.2, bite + 1.2, edge);
	float rim = (1.0 - smoothstep(bite + 0.6, bite + 9.0, edge));
	rim *= 0.35 + tooth * 0.44 + fleck * 0.2;
	COLOR = vec4(mix(surface, ink_color.rgb, rim), opacity * base_color.a);
}
