shader_type canvas_item;

uniform float phase;
uniform float tip_sway;
uniform vec2 wind_origin;
uniform float sway_height;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

// 在原图坐标下补上花托和茎尖间的断笔，接缝跟着同一条曲线走。
float joint(vec2 p, vec2 center) {
	return 1.0 - smoothstep(1.35, 2.45, length((p - center) * vec2(1.0, 0.46)));
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	// 根部固定，风沿花丛传递，梢头稍晚跟上。
	float h = clamp((wind_origin.y - p.y) / sway_height, 0.0, 1.0);
	float x = p.x - wind_origin.x;
	float wind = 0.74 * sin(phase - x * 0.002 - h * 0.55)
		+ 0.18 * sin(phase * 0.57 + x * 0.003)
		+ 0.08 * sin(phase * 1.93 - x * 0.009 - h);
	p.x -= tip_sway * h * h * wind;

	vec4 art = texture(TEXTURE, p * TEXTURE_PIXEL_SIZE);
	float stem = max(joint(p, vec2(6414.0, 214.0)),
		max(joint(p, vec2(6312.5, 307.0)), joint(p, vec2(6811.5, 344.0))));
	art.rgb = mix(art.rgb, vec3(0.025), stem * (1.0 - art.a));
	art.a = max(art.a, stem * 0.96);
	COLOR = art * tint;
}
