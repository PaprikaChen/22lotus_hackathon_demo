shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/dream_wave.gdshaderinc"
uniform vec4 candle;
uniform float nightmare = 0.;
uniform vec2 flame_pixel;
varying vec2 from_flame;

void vertex() {
	from_flame = (MODEL_MATRIX * vec4(VERTEX, 0., 1.)).xy - candle.xy;
}

void fragment() {
	vec3 original = COLOR.rgb;
	// 迎光面和发梢只染反光，保留勾线。
	vec2 p = from_flame;
	float d2 = dot(p, p);
	float paper = smoothstep(0.06, 0.76, dot(COLOR.rgb, vec3(.30, .58, .12)));
	vec2 toward = -p * inversesqrt(d2 + 1.);
	float edge = 1. - texture(TEXTURE, UV + toward * TEXTURE_PIXEL_SIZE * 3.).a;
	float light = exp(-d2 / 4700.) * candle.z;
	vec3 bounce = mix(vec3(.22, .071, -.061), vec3(.22, -.062, .115), nightmare);
	vec3 rim = mix(vec3(.17, .088, .026), vec3(.19, .035, .125), nightmare);
	COLOR.rgb += (bounce * paper + rim * edge) * light;
	float fire = exp(-dot(p * vec2(1., .74), p * vec2(1., .74)) / 12.);
	COLOR.rgb = mix(COLOR.rgb, vec3(1., .94, .67), fire * min(1., candle.z));
	if (nightmare > 0. && candle.z > 0. && d2 < 625.) {
		// 用原画坐标覆盖向后飘的外焰和断开的火星，斜坡上也不把蜡身涂成粉色。
		vec2 q = UV / TEXTURE_PIXEL_SIZE - flame_pixel;
		float mask = (1. - smoothstep(6., 9., q.y)) * (1. - smoothstep(17., 23., length(p)));
		float core = exp(-dot(p * vec2(1., .63), p * vec2(1., .63)) / 2.55);
		vec3 rose = mix(vec3(.95, .043, .48), vec3(1., .55, .76), core);
		COLOR.rgb = mix(COLOR.rgb, rose, mask * smoothstep(.15, .74, COLOR.r) * nightmare);
	}
	// 波纹扫过时连同焰心着色和衣袖反光一起撤掉，露出角色原画。
	COLOR.rgb = mix(COLOR.rgb, original, ink_coverage(SCREEN_UV));
}
