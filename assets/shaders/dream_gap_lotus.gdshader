shader_type canvas_item;
render_mode unshaded;

uniform float eye_open : hint_range(0.0, 1.0) = 0.0;
uniform vec2 frame_size = vec2(330.0, 45.0);
uniform vec2 lotus_shake = vec2(0.0);
uniform float power_seconds = 0.0;
uniform float warning_pulse : hint_range(0.0, 1.0) = 0.0;
varying vec4 sprite_tint;
const float HALO_PADDING = 9.0;

void vertex() {
	sprite_tint = COLOR;
	VERTEX += (UV * 2.0 - 1.0) * HALO_PADDING;
}

float petal_alpha(sampler2D art, vec2 uv, vec2 texel) {
	float inside = step(0.0, uv.x) * step(uv.x, 1.0)
		* step(0.0, uv.y) * step(uv.y, 1.0);
	return texture(art, clamp(uv, 0.0, 1.0)).a * inside
		* (1.0 - smoothstep(149.0, 175.0, uv.x / texel.x));
}

vec2 petal_neighborhood(sampler2D art, vec2 uv, vec2 texel, float radius) {
	vec2 reach = radius * texel;
	float left = petal_alpha(art, uv - vec2(reach.x, 0.0), texel);
	float right = petal_alpha(art, uv + vec2(reach.x, 0.0), texel);
	float top = petal_alpha(art, uv - vec2(0.0, reach.y), texel);
	float bottom = petal_alpha(art, uv + vec2(0.0, reach.y), texel);
	return vec2(min(min(left, right), min(top, bottom)), max(max(left, right), max(top, bottom)));
}

void fragment() {
	vec2 frame_uv = (UV * (frame_size + 2.0 * HALO_PADDING) - HALO_PADDING) / frame_size;
	float lotus_area = 1.0 - smoothstep(148.0, 177.0, frame_uv.x / TEXTURE_PIXEL_SIZE.x);
	frame_uv -= lotus_shake / frame_size * lotus_area;
	vec4 frame = texture(TEXTURE, clamp(frame_uv, 0.0, 1.0));
	frame.a *= step(0.0, frame_uv.x) * step(frame_uv.x, 1.0)
		* step(0.0, frame_uv.y) * step(frame_uv.y, 1.0);
	// Eye coordinates in the exported front frame, in texture pixels.
	vec2 pixel = frame_uv / TEXTURE_PIXEL_SIZE;
	vec2 eye = pixel - vec2(84.0, 60.0);
	float eye_mask = 1.0 - smoothstep(0.68, 1.0, length(eye / vec2(14.0, 22.0)));
	// Sample the painted petal on both sides of the iris to form the closed lid.
	float art_y = clamp(pixel.y * TEXTURE_PIXEL_SIZE.y, 0.0, 1.0);
	vec3 left = texture(TEXTURE, vec2(67.0 * TEXTURE_PIXEL_SIZE.x, art_y)).rgb;
	vec3 right = texture(TEXTURE, vec2(101.0 * TEXTURE_PIXEL_SIZE.x, art_y)).rgb;
	vec3 lid = mix(left, right, smoothstep(-4.0, 4.0, eye.x));
	lid = mix(lid, vec3(0.52, 0.57, 0.49), 0.64);
	float seam_x = 1.2 * sin(eye.y * 0.17);
	float aperture = max(0.09, eye_open);
	float viewport_x = (eye.x - seam_x * (1.0 - eye_open)) / aperture;
	vec3 iris = texture(TEXTURE, vec2((84.0 + clamp(viewport_x, -14.0, 14.0))
		* TEXTURE_PIXEL_SIZE.x, art_y)).rgb;
	float opening = (1.0 - smoothstep(8.0, 12.0, abs(viewport_x)))
		* smoothstep(0.02, 0.25, eye_open);
	float crease = (1.0 - smoothstep(0.45, 1.55, abs(eye.x - seam_x)))
		* (1.0 - smoothstep(10.0, 16.5, abs(eye.y))) * (1.0 - smoothstep(0.0, 0.19, eye_open));
	vec3 eye_color = mix(mix(lid, iris, opening), vec3(0.15, 0.10, 0.16), crease);
	frame.rgb = mix(frame.rgb, eye_color, eye_mask * (1.0 - smoothstep(0.88, 1.0, eye_open)));

	float blossom = 1.0 - smoothstep(145.0, 174.0, pixel.x);
	float distance_from_center = length(eye / vec2(84.0, 56.0));
	float wave_radius = fract(power_seconds / 0.72) * 1.48;
	float envelope = smoothstep(0.0, 0.09, wave_radius)
		* (1.0 - smoothstep(1.15, 1.48, wave_radius));
	float distance_to_wave = (distance_from_center - wave_radius) * 5.6;
	float wave = exp(-distance_to_wave * distance_to_wave) * envelope;
	float pulse = 0.72 + 0.28 * wave;
	frame.rgb = mix(frame.rgb, vec3(1.0, 0.87, 0.88),
		blossom * eye_open * (0.055 + wave * 0.19));
	vec2 narrow = petal_neighborhood(TEXTURE, frame_uv, TEXTURE_PIXEL_SIZE, 3.5);
	vec2 wide = petal_neighborhood(TEXTURE, frame_uv, TEXTURE_PIXEL_SIZE, 9.0);
	float petal = frame.a * blossom;
	float rim = clamp(petal - narrow.x, 0.0, 1.0) * blossom;
	frame.rgb = mix(frame.rgb, vec3(1.0, 0.80, 0.86), rim * eye_open * pulse * 0.86);
	float nearby = max(narrow.y - petal, 0.0);
	float spread = max(wide.y - narrow.y, 0.0);
	float halo = (nearby * 0.73 + spread * 0.23) * blossom * eye_open * pulse;
	vec3 halo_color = mix(vec3(1.0, 0.48, 0.71), vec3(1.0, 0.89, 0.77), nearby);
	vec3 warm_light = vec3(1.0, 0.68, 0.42);
	halo_color = mix(halo_color, warm_light, warning_pulse);
	halo *= 1.0 + 0.4 * warning_pulse;
	frame.rgb = mix(frame.rgb, warm_light, rim * warning_pulse * 0.65);
	float behind = halo * (1.0 - frame.a);
	float alpha = frame.a + behind;
	COLOR = vec4((frame.rgb * frame.a + halo_color * behind) / max(alpha, 0.001), alpha) * sprite_tint;
}
