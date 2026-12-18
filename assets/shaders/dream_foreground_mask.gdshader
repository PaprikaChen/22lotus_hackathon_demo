shader_type canvas_item;

uniform sampler2D foreground_texture : filter_linear, repeat_disable;
uniform vec4 foreground_rect;
varying vec2 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 foreground_uv = (world_position - foreground_rect.xy) / foreground_rect.zw;
	if (all(greaterThanEqual(foreground_uv, vec2(0.0))) && all(lessThan(foreground_uv, vec2(1.0)))) {
		COLOR.a *= 1.0 - texture(foreground_texture, foreground_uv).a;
	}
}
