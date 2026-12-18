#include "res://assets/shaders/dream_wave.gdshaderinc"
uniform sampler2D ink_sheet : source_color, filter_linear, repeat_disable;
uniform vec4 ink_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool ink_clip_tear = false;
uniform bool ink_teal_water = false;
uniform vec4 ink_sky_upper : source_color;
uniform vec4 ink_sky_lower : source_color;
uniform vec4 ink_sky_horizon : source_color;

// 按原图 UV 取对应 PSD 区域。透明边缘先预乘后混色，避免过渡时出现灰边。
vec4 dream_paint(vec4 base, vec4 tint, vec2 uv, vec2 screen_uv) {
	float k = ink_coverage(screen_uv);
	if (k <= 0.0) { return base; }
	vec2 sheet_uv = ink_rect.xy + uv * ink_rect.zw;
	vec4 line = texture(ink_sheet, sheet_uv) * tint;
	if (any(lessThan(sheet_uv, vec2(0.0))) || any(greaterThan(sheet_uv, vec2(1.0)))) {
		line.a = 0.0;
	}
	// 佛面、横梁上的泪痕在彩稿中分别重绘过，保留各自的流动轮廓。
	if (ink_clip_tear) {
		line = vec4(mix(vec3(dot(base.rgb, vec3(0.30,0.59,0.11))), line.rgb,
			smoothstep(0.0, 0.4, line.a)), base.a);
	}
	// 家丁现身后的线稿水色。保留墨线、亮纹和原来的透明度。
	if (ink_teal_water) {
		float luma = dot(line.rgb, vec3(0.299, 0.587, 0.114));
		vec3 water = mix(ink_sky_upper.rgb, ink_sky_lower.rgb, smoothstep(0.40, 0.82, luma));
		water = mix(water, ink_sky_horizon.rgb, smoothstep(0.82, 1.0, luma));
		line.rgb = water * smoothstep(0.0, 0.35, luma);
	}
	float a = mix(base.a, line.a, k);
	return vec4(mix(base.rgb * base.a, line.rgb * line.a, k) / max(a, 0.0001), a);
}
