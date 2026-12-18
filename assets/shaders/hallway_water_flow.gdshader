shader_type canvas_item;
#include "res://assets/shaders/dream_paint.gdshaderinc"

const float WAVE_PADDING = 6.0;
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
	// Leave room above the source image for the crests of the waterline.
	VERTEX.y -= (1.0 - UV.y) * WAVE_PADDING;
}

void fragment() {
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
	pixel.y -= (1.0 - UV.y) * WAVE_PADDING;
	float waterline = 2.7 * sin(pixel.x * 0.029 - TIME * 2.25)
		+ 1.7 * sin(pixel.x * 0.057 + TIME * 1.55);
	waterline *= 1.0 - smoothstep(0.0, 48.0, pixel.y);
	vec2 surface = pixel - vec2(0.0, waterline);
	vec2 surface_uv = surface * TEXTURE_PIXEL_SIZE;
	vec4 contour = texture(TEXTURE, surface_uv);
	contour.a *= step(0.0, surface_uv.y);

	vec2 ripple = vec2(
		5.5 * sin(pixel.y * 0.087 - TIME * 1.6) + 2.5 * sin(pixel.x * 0.022 + TIME),
		2.8 * sin(pixel.x * 0.038 - TIME * 1.8) + 1.2 * sin(pixel.y * 0.14 + TIME * 1.3)
	);
	vec4 moving = texture(TEXTURE, (surface + ripple) * TEXTURE_PIXEL_SIZE);
	float weight = 0.85 * smoothstep(0.25, 0.9, moving.a);
	COLOR = vec4(mix(contour.rgb, moving.rgb, weight), contour.a) * sprite_tint;
	COLOR = dream_paint(COLOR, sprite_tint, surface_uv, SCREEN_UV);
}
