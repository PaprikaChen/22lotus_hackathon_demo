shader_type canvas_item;
#include "res://assets/shaders/dream_paint.gdshaderinc"

uniform float speed : hint_range(0.0, 100.0) = 38.0;
// Interior patch sampled for the flowing texture. The original alpha stays fixed.
uniform vec4 flow_region = vec4(0.23, 0.15, 0.73, 0.86);
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 original = texture(TEXTURE, UV);
	float span = flow_region.w - flow_region.y;
	float traveling_y = UV.y / TEXTURE_PIXEL_SIZE.y - TIME * speed;
	float progress = fract(traveling_y * TEXTURE_PIXEL_SIZE.y / span);
	float alternate = fract(progress + 0.5);
	float sample_x = mix(flow_region.x, flow_region.z, UV.x);
	vec4 first = texture(TEXTURE, vec2(sample_x, flow_region.y + progress * span));
	vec4 second = texture(TEXTURE, vec2(sample_x, flow_region.y + alternate * span));
	// The sample that wraps is fully faded out at the seam.
	vec4 flowing = mix(second, first, 1.0 - abs(progress * 2.0 - 1.0));
	vec2 edge = vec2(3.0 * TEXTURE_PIXEL_SIZE.x, 0.0);
	float interior = min(texture(TEXTURE, UV - edge).a, texture(TEXTURE, UV + edge).a);
	float brightness = dot(original.rgb, vec3(0.2126, 0.7152, 0.0722));
	// Even the middle of the painted tear is translucent (about 0.59 alpha).
	float inside = smoothstep(0.16, 0.46, interior) * smoothstep(0.10, 0.30, brightness);
	float flowing_coverage = smoothstep(0.12, 0.46, flowing.a);
	vec3 color = mix(original.rgb, flowing.rgb, 0.88 * inside * flowing_coverage);
	COLOR = vec4(color, original.a) * sprite_tint;
	COLOR = dream_paint(COLOR, sprite_tint, UV, SCREEN_UV);
}
