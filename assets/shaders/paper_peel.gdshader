shader_type canvas_item;
// 从一角掀起的纸签：折线外侧的纸卷过来，背面朝上盖在没掀的部分上，折边补一道墨线，
// 掀起的部分往右下落一层软影。掀开露出来的地方是透明的，底下画什么由场景决定。
// 所有长度都是纸签图的像素；画布（ColorRect）比图大一圈，给翻过来的纸和影子留位置。

uniform sampler2D front : source_color, filter_linear;
uniform sampler2D back : source_color, filter_linear;
uniform vec2 art_size = vec2(479.0, 224.0);
uniform vec2 quad_size = vec2(939.0, 900.0);
// 图的左上角在画布里的位置。
uniform vec2 art_origin = vec2(420.0, 320.0);
// 被掀的那个角，和往里掀的方向（单位向量）。
uniform vec2 corner = vec2(462.0, 30.0);
uniform vec2 inward = vec2(-0.952, 0.306);
// 角被拉离原位多远。0 = 平贴。
uniform float pull = 0.0;
uniform float curl_radius = 24.0;
uniform float ink_width = 5.0;
uniform vec2 shadow_offset = vec2(7.0, 11.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.45;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

vec4 art(sampler2D sheet, vec2 at) {
	vec2 uv = at / art_size;
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	return textureLod(sheet, uv, 0.0) * inside.x * inside.y;
}

float radius() {
	return clamp(pull * 0.25, 0.01, curl_radius);
}

// 到折线的距离，正 = 被掀的那一侧。
float side(vec2 at) {
	return 0.5 * (pull + PI * radius()) - dot(at - corner, inward);
}

// 翻过来的那层纸在这一点露出的是原图哪里。
vec2 flap_source(vec2 at, float s) {
	float r = radius();
	float along = PI * r - (s <= 0.0 ? s : r * asin(min(s / r, 1.0)));
	return at - inward * (along - s);
}

float flap_alpha(vec2 at) {
	float s = side(at);
	return s < radius() ? art(back, flap_source(at, s)).a : 0.0;
}

vec4 over(vec4 top, vec4 under) {
	float a = top.a + under.a * (1.0 - top.a);
	return vec4((top.rgb * top.a + under.rgb * under.a * (1.0 - top.a)) / max(a, 0.0001), a);
}

void fragment() {
	vec2 p = UV * quad_size - art_origin;
	vec4 result;
	if (pull < 0.5) {
		result = art(front, p);
	} else {
		float r = radius();
		float s = side(p);
		result = vec4(0.0);
		if (s <= 0.0) {
			result = art(front, p);
		} else if (s < r) {
			result = art(front, p - inward * (r * asin(s / r) - s));
			result.rgb *= mix(1.0, 0.7, s / r);
		}

		// 采样圈每个像素转一个随机角度，影子边上是颗粒，不是一层层的圈。
		float turn = fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453) * TAU;
		float shade = 0.0;
		for (int i = 0; i < 12; i++) {
			float angle = turn + float(i) * 2.399963;
			vec2 spread = vec2(cos(angle), sin(angle)) * 13.0 * sqrt((float(i) + 0.5) / 12.0);
			shade += flap_alpha(p - shadow_offset + spread);
		}
		shade *= shadow_strength / 12.0 * smoothstep(0.0, 60.0, pull);
		result = over(vec4(0.03, 0.02, 0.04, shade), result);

		if (s < r) {
			vec4 flap = art(back, flap_source(p, s));
			// 卷起来的地方暗一些，翻平了恢复。
			flap.rgb *= mix(1.0, 0.68, smoothstep(-r * 0.9, r, s));
			float run = dot(p, vec2(-inward.y, inward.x));
			float width = min(ink_width, r * 0.5) * (0.85 + 0.2 * sin(run * 0.083) + 0.12 * sin(run * 0.31 + 1.7));
			flap.rgb = mix(flap.rgb, vec3(0.02, 0.015, 0.02), smoothstep(r - width - 1.0, r - width + 0.6, s));
			flap.a *= smoothstep(r, r - 1.2, s);
			result = over(flap, result);
		}
	}
	COLOR = result * tint;
}
