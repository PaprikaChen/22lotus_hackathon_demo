shader_type canvas_item;
#include "res://assets/shaders/dream_paint.gdshaderinc"

uniform vec4 candle;
uniform float nightmare = 0.;
uniform float gain = 1.;
uniform sampler2D floor_profile : filter_linear, repeat_disable;
uniform bool wall_wash = false;
uniform bool path_surface = false;
uniform bool wall_rail = false;
varying vec4 tint;
varying vec2 world;

void vertex() {
	tint = COLOR;
	world = (MODEL_MATRIX * vec4(VERTEX, 0., 1.)).xy;
}

void fragment() {
	vec2 p = world - candle.xy;
	p.x += candle.w * 2.4;
	p.y = (p.y + 9.) * .90;
	float d2 = dot(p, p);
	// 颜料受光后再叠线稿，波前自然带走环境色，窗洞和纸上墨线保持原样。
	if (candle.z > 0. && d2 < 90000. && dream_wave.z < 1.) {
		float pool = (.71 * exp(-d2 / 23900.) + .29 * exp(-d2 / 5800.))
			* (1. - smoothstep(62500., 90000., d2));
		float paper = dot(COLOR.rgb, vec3(.30, .58, .12));
		float tooth = .95 + .10 * ink_noise(world * vec2(.34, .15));
		float bounce = gain * pool * candle.z * tooth * smoothstep(.02, .44, paper);
		// 高光留纸白，反光主要落在中间调。
		vec3 reflected = mix(vec3(.219, .111, .033), vec3(.231, .038, .159), nightmare);
		COLOR.rgb += reflected * bounce * (1. - .65 * COLOR.rgb);
	}
	COLOR = dream_paint(COLOR, tint, UV, SCREEN_UV);
	// 波前只改变纸色与墨色，积墨的位置始终跟着地形，透明窗洞保留原来的 alpha。
	if (wall_wash || path_surface) {
		float x = world.x / float(textureSize(floor_profile, 0).x);
		float height = texture(floor_profile, vec2(x, .5)).r - world.y;
		float ink = ink_coverage(SCREEN_UV);
		if (wall_wash && height < 175.) {
			float pool = ink_noise(world * vec2(.034, .055)) - .5;
			// 纸纹随墙固定。细碎的干笔打散墨边，墙根保留原画的笔触。
			float grain = ink_hash(floor(world * 1.6)) - .5;
			float tooth = ink_noise(world * vec2(.56, .33)) - .5;
			float edge = height + pool * 17. + tooth * 20. + grain * 10.;
			float wash = 1. - smoothstep(-8., 126., edge);
			vec3 pigment = mix(vec3(.075, .048, .115), vec3(.125), ink);
			float strength = mix(.69, .59, ink) + pool * .075 + tooth * .15 + grain * .10;
			COLOR.rgb = mix(COLOR.rgb, pigment * tint.rgb, wash * strength);
		} else if (path_surface) {
			// 只抬起路面的中间调，保留手绘轮廓。立面保留岩石纹理和排线。
			float top = 1. - smoothstep(17., 30., -height);
			float light = smoothstep(.065, .40, dot(COLOR.rgb, vec3(.30, .58, .12)));
			vec3 paper = mix(vec3(.91, .67, .64), vec3(.99), ink);
			COLOR.rgb = mix(COLOR.rgb, paper * tint.rgb, light * top * mix(.24, .64, ink));
			COLOR.rgb *= 1. - (1. - top) * mix(.08, .22, ink);
		}
	} else if (wall_rail) {
		float ink = ink_coverage(SCREEN_UV);
		vec3 muted = mix(vec3(.32, .245, .32), vec3(.62), ink);
		COLOR.rgb = mix(COLOR.rgb, muted * tint.rgb, .28);
		COLOR.a *= .78;
	}
}
