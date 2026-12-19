#include "res://assets/shaders/dream_wave.gdshaderinc"
uniform sampler2D ink_sheet : source_color, filter_linear, repeat_disable;
uniform vec4 ink_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool ink_clip_tear = false;
uniform bool ink_teal_water = false;
// 线稿只取染色的明暗、不取色相（匾额的预告橙、碎片金光在线稿世界里要是黑白的）。
uniform bool ink_mono_tint = false;
uniform vec4 ink_sky_upper : source_color;
uniform vec4 ink_sky_lower : source_color;
uniform vec4 ink_sky_horizon : source_color;
// 线稿里的佛泪画成母亲的血泪：只换色相，墨线、亮纹和透明度照旧；开着时不再跟水一起变青。
uniform bool ink_blood_tear = false;
uniform vec4 ink_blood_color : source_color = vec4(0.55, 0.12, 0.13, 1.0);

// 按原图 UV 取对应 PSD 区域。透明边缘先预乘后混色，避免过渡时出现灰边。
vec4 dream_paint(vec4 base, vec4 tint, vec2 uv, vec2 screen_uv) {
	float k = ink_coverage(screen_uv);
	if (k <= 0.0) { return base; }
	vec2 sheet_uv = ink_rect.xy + uv * ink_rect.zw;
	vec4 ink_tint = tint;
	if (ink_mono_tint) {
		ink_tint.rgb = vec3(dot(tint.rgb, vec3(0.299, 0.587, 0.114)));
	}
	vec4 line = texture(ink_sheet, sheet_uv) * ink_tint;
	if (any(lessThan(sheet_uv, vec2(0.0))) || any(greaterThan(sheet_uv, vec2(1.0)))) {
		line.a = 0.0;
	}
	// 佛面、横梁上的泪痕在彩稿中分别重绘过，保留各自的流动轮廓。
	if (ink_clip_tear) {
		line = vec4(mix(vec3(dot(base.rgb, vec3(0.30,0.59,0.11))), line.rgb,
			smoothstep(0.0, 0.4, line.a)), base.a);
	}
	// 家丁现身后的线稿水色。保留墨线、亮纹和原来的透明度。
	if (ink_blood_tear) {
		// 线稿泪痕的填色亮度约 0.55，墨线接近 0：填色处正好是血色，更亮的笔触往淡血色提。
		float luma = dot(line.rgb, vec3(0.299, 0.587, 0.114));
		vec3 blood = ink_blood_color.rgb * smoothstep(0.0, 0.55, luma);
		vec3 sheen = mix(ink_blood_color.rgb, vec3(1.0, 0.86, 0.82), 0.35);
		line.rgb = mix(blood, sheen, smoothstep(0.58, 0.75, luma));
	} else if (ink_teal_water) {
		float luma = dot(line.rgb, vec3(0.299, 0.587, 0.114));
		vec3 water = mix(ink_sky_upper.rgb, ink_sky_lower.rgb, smoothstep(0.40, 0.82, luma));
		water = mix(water, ink_sky_horizon.rgb, smoothstep(0.82, 1.0, luma));
		line.rgb = water * smoothstep(0.0, 0.35, luma);
	}
	float a = mix(base.a, line.a, k);
	return vec4(mix(base.rgb * base.a, line.rgb * line.a, k) / max(a, 0.0001), a);
}
