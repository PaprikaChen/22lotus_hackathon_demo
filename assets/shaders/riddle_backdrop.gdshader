shader_type canvas_item;
// 灯谜界面的底：把身后的庭院虚化、压成夜色，四周收暗，中间留一点雾一样的亮。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec3 night : source_color = vec3(0.075, 0.07, 0.12);
uniform vec3 haze : source_color = vec3(0.17, 0.165, 0.25);
/// 惊吓时整个压黑。
uniform float gloom : hint_range(0.0, 1.0) = 0.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

float hash(vec2 p) {
	// 不用 sin：同一格点在两边算出的值必须一样，否则雾里会出现方块边。
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	p += 64.0;
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec3 yard = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785398;
		yard += textureLod(screen_tex, SCREEN_UV + vec2(cos(a) * 0.006, sin(a) * 0.011), 3.5).rgb;
	}
	yard /= 8.0;
	float mist = noise(UV * vec2(4.0, 2.4) + vec2(TIME * 0.03, 0.0)) * 0.6
			+ noise(UV * vec2(9.0, 6.0) - vec2(TIME * 0.04, 0.0)) * 0.4;
	float middle = 1.0 - smoothstep(0.1, 0.72, length((UV - vec2(0.5, 0.42)) * vec2(1.0, 0.85)));
	vec3 color = night + yard * 0.34 + haze * middle * (0.35 + mist * 0.6);
	color *= mix(0.32, 1.0, middle);
	color += (hash(FRAGCOORD.xy) - 0.5) * 0.012;
	COLOR = vec4(color * (1.0 - gloom * 0.93), tint.a);
}
