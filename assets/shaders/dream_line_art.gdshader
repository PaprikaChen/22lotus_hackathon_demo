shader_type canvas_item;
// 神之力的“线稿世界”：把屏幕去色，按颜色差找出边缘，画成纸上的墨线。
// amount = 0 原样，1 = 完全线稿。只处理它下面的画布（世界），UI 在更高层不受影响。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 paper : source_color = vec4(0.95, 0.93, 0.88, 1.0);
uniform vec4 ink : source_color = vec4(0.13, 0.11, 0.10, 1.0);
// 边缘灵敏度：越大线越多。
uniform float edge_gain = 3.0;
// 保留多少明暗（0 = 纯白纸黑线，1 = 灰度照片）。
uniform float shade = 0.22;
// 线条粗细（屏幕像素）。
uniform float line_px = 1.5;

vec3 tap(vec2 uv) {
	return texture(screen_tex, uv).rgb;
}

void fragment() {
	vec3 c = tap(SCREEN_UV);
	if (amount <= 0.0) {
		COLOR = vec4(c, 1.0);
	} else {
		vec2 o = SCREEN_PIXEL_SIZE * line_px;
		vec3 tl = tap(SCREEN_UV + vec2(-o.x, -o.y));
		vec3 t  = tap(SCREEN_UV + vec2(0.0, -o.y));
		vec3 tr = tap(SCREEN_UV + vec2(o.x, -o.y));
		vec3 l  = tap(SCREEN_UV + vec2(-o.x, 0.0));
		vec3 r  = tap(SCREEN_UV + vec2(o.x, 0.0));
		vec3 bl = tap(SCREEN_UV + vec2(-o.x, o.y));
		vec3 b  = tap(SCREEN_UV + vec2(0.0, o.y));
		vec3 br = tap(SCREEN_UV + vec2(o.x, o.y));
		vec3 gx = (tr + 2.0 * r + br) - (tl + 2.0 * l + bl);
		vec3 gy = (bl + 2.0 * b + br) - (tl + 2.0 * t + tr);
		float edge = clamp(length(vec2(length(gx), length(gy))) * edge_gain - 0.35, 0.0, 1.0);
		float lum = dot(c, vec3(0.299, 0.587, 0.114));
		vec3 base = mix(paper.rgb, paper.rgb * (0.55 + 0.45 * lum), shade);
		vec3 line_art = mix(base, ink.rgb, edge);
		COLOR = vec4(mix(c, line_art, amount), 1.0);
	}
}
