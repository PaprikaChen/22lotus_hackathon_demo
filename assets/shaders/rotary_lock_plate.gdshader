shader_type canvas_item;
// 旋锁背板：正在转的那一层转过几格，就从正上方起**逆时针**亮起几瓣；
// 每瓣的三个圆孔分别记三层锁已经转到第几格，从起点那侧数起由内到外：瓶 / 圆环 / 花。
// 只染底色，铅笔线保持黑。数值由 rotary_lock_plate.gd 喂。

uniform float sweep = 0.0;        // 转过的格数，可带小数
uniform float light_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 light_color : source_color = vec4(0.43, 0.40, 0.76, 1.0);
uniform vec3 hole_counts = vec3(0.0); // 由内到外：x 瓶 / y 圆环 / z 花
uniform vec4 vase_color : source_color = vec4(0.27, 0.11, 0.44, 1.0);
uniform vec4 flower_color : source_color = vec4(0.86, 0.84, 0.88, 1.0);
uniform vec4 ring_color : source_color = vec4(0.52, 0.40, 0.84, 1.0);

const float TEX = 960.0;          // 素材边长，图心 = 锁心
const float CELLS = 8.0;
const float BASE_LUMA = 0.43;     // 背板底色亮度，归一用
const float HOLE_RADIUS = 19.5;

// 圆孔圆心：格内角度（度）和半径。相邻两瓣左右镜像。
vec2 hole_polar(int i, bool mirrored) {
	int k = mirrored ? 2 - i : i;
	vec2 p = k == 0 ? vec2(9.25, 404.0) : (k == 1 ? vec2(22.4, 406.7) : vec2(35.3, 377.0));
	if (mirrored) { p.x = 45.0 - p.x; }
	return p;
}

void fragment() {
	vec4 tex = COLOR; // 4.x 里已经是 贴图 × 顶点色，别再乘一遍
	vec2 p = (UV - 0.5) * TEX;
	float turn = fract(atan(-p.x, -p.y) / TAU); // 正上方 0，逆时针增大
	float cell = min(floor(turn * CELLS), CELLS - 1.0);
	float ink = clamp(dot(tex.rgb, vec3(0.299, 0.587, 0.114)) / BASE_LUMA, 0.0, 1.15);

	// 整格亮足；正在转的那一格按进度半亮，转满才跳到全亮。
	float part = clamp(sweep - cell, 0.0, 1.0);
	float lit = part >= 0.999 ? 1.0 : part * 0.5;
	vec3 col = mix(tex.rgb, light_color.rgb * ink, lit * light_amount * 0.92);

	bool mirrored = mod(cell, 2.0) > 0.5;
	for (int i = 0; i < 3; i++) {
		if (cell + 0.5 > hole_counts[i]) { continue; }
		vec2 h = hole_polar(i, mirrored);
		float a = radians(cell * 45.0 + h.x);
		float d = distance(p, vec2(-sin(a), -cos(a)) * h.y);
		vec3 hc = i == 0 ? vase_color.rgb : (i == 1 ? ring_color.rgb : flower_color.rgb);
		col = mix(col, hc * ink, 1.0 - smoothstep(HOLE_RADIUS, HOLE_RADIUS + 3.0, d));
		col += hc * 0.22 * (1.0 - smoothstep(HOLE_RADIUS, HOLE_RADIUS + 18.0, d)) * ink;
	}
	COLOR = vec4(col, tex.a);
}
