shader_type canvas_item;
// 鱼激起的水纹：几圈压扁的椭圆从中心往外扩，越扩越淡、越细。
// 线条不是画出来的实线，而是把地图描边的铅笔笔触（ripple_brush.png，白色 + alpha
// 颗粒）沿着圈走一遍，再按噪声断开几处，像毛笔/铅笔勾的断续水纹。
// 圈的粗细按屏幕像素算（不随椭圆压扁变得忽粗忽细），只在上下略收一点，带一点透视。
// 精灵贴图只用来撑出画布大小，内容全在这里画；进度 progress 由脚本每帧写入。

uniform sampler2D brush : filter_linear, repeat_enable;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec2 quad_size = vec2(512.0, 192.0);   // 精灵本地尺寸（像素）
uniform float aspect = 0.3;                    // 椭圆 高/宽
uniform float start_radius = 6.0;              // 水平半径，本地像素
uniform float end_radius = 200.0;
uniform int rings = 3;
uniform float ring_delay = 0.2;                // 后一圈晚多少进度出现
uniform float ring_shrink = 0.22;              // 后一圈最终半径少多少（比例）
uniform float line_px = 6.0;                   // 笔触粗细（本地像素）
uniform float thin_out = 0.45;                 // 扩到最大时粗细剩多少
uniform float brush_length = 2208.0;           // 笔触条长度（像素），弧长按它平铺
uniform vec2 brush_rows = vec2(0.25, 0.75);    // 笔触条里有墨的那几行（V 方向范围）
uniform float gap_amount : hint_range(0.0, 1.0) = 0.42;  // 断笔多少
uniform float gap_scale = 1.35;                // 一圈断几段（越小笔段越长）
uniform vec4 ink : source_color = vec4(0.16, 0.2, 0.22, 1.0);
uniform float ink_alpha : hint_range(0.0, 1.0) = 0.5;
uniform vec4 sheen : source_color = vec4(1.0, 1.0, 0.97, 1.0);
uniform float sheen_alpha : hint_range(0.0, 1.0) = 0.0;  // 圈外侧一道淡淡的亮线
uniform float wobble = 0.05;                   // 圈不是正椭圆：半径随角度轻微起伏（比例）
uniform float pressure : hint_range(0.0, 1.0) = 0.55;    // 下笔轻重：粗细沿圈起伏
uniform float far_side_fade : hint_range(0.0, 1.0) = 0.5; // 远侧（上半圈）淡多少、断多少
uniform float brush_gain = 1.5;                // 笔触颗粒的浓度增益
uniform float hold : hint_range(0.0, 1.0) = 0.35;  // 进度过了多少才开始变淡
uniform float seed = 0.0;

varying vec4 sprite_tint;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// 沿圈取笔触：两套接缝错开半圈的采样按角度交叉淡化，圈上看不出接缝。
float brush_ink(float ang, float radius, float v, float offset) {
	float s = radius / brush_length;
	float ua = ang * s + offset;
	float ang_b = ang < 0.0 ? ang + 6.2831853 : ang;   // 接缝挪到右侧
	float ub = (ang_b - 3.1415927) * s + offset + 0.5;
	float wa = smoothstep(2.4, 1.6, abs(ang));          // 左侧（±π）附近用 b
	float tv = mix(brush_rows.x, brush_rows.y, v);
	float a = texture(brush, vec2(ua, tv)).a;
	float b = texture(brush, vec2(ub, tv)).a;
	return mix(b, a, wa);
}

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec2 p = (UV - 0.5) * quad_size;
	vec2 q = vec2(p.x, p.y / aspect);
	float r = max(length(q), 0.0001);
	float ang = atan(q.y, q.x);
	// 椭圆等值线 r(p) 的梯度长度：把 r 上的距离换成屏幕距离。
	float grad = length(vec2(p.x, p.y / (aspect * aspect))) / r;
	vec2 dir = vec2(cos(ang), sin(ang));

	float span = 1.0 - float(rings - 1) * ring_delay;
	float ink_a = 0.0;
	float sheen_a = 0.0;
	for (int i = 0; i < rings; i++) {
		float fi = float(i);
		float t = clamp((progress - fi * ring_delay) / max(span, 0.05), 0.0, 1.0);
		if (t <= 0.0 || t >= 1.0) {
			continue;
		}
		float grow = 1.0 - pow(1.0 - t, 2.2);
		vec2 nseed = vec2(seed * 13.7 + fi * 5.3, seed * 7.1 - fi * 2.9);
		float far = smoothstep(0.0, 1.0, -dir.y);          // 1 = 圈的远侧（上）
		float wob = (vnoise(dir * 1.7 + nseed * 0.31) - 0.5) * 2.0 * wobble;
		float radius = mix(start_radius, end_radius * (1.0 - fi * ring_shrink), grow) * (1.0 + wob);
		// 前半段保持浓度，后半段散开时再淡掉。
		float fade = smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(hold, 1.0, t)) * (1.0 - 0.22 * fi)
				* (1.0 - far_side_fade * far);

		// 断笔：围着圈的连续噪声，断开处两头自然收细；远侧断得更多。
		float g = vnoise(dir * gap_scale + nseed);
		float gap = gap_amount + far_side_fade * 0.18 * far;
		float keep = smoothstep(gap - 0.14, gap + 0.14, g);
		if (keep <= 0.001) {
			continue;
		}
		float press = mix(1.0, 0.45 + 0.9 * vnoise(dir * 3.1 + nseed.yx), pressure);
		float w = line_px * mix(1.0, thin_out, t) * mix(0.35, 1.0, keep) * press
				* mix(1.0, 0.7, abs(dir.y));
		float d = (r - radius) / grad;           // 到这一圈的屏幕距离（像素）
		float v = d / w + 0.5;
		if (v > 0.0 && v < 1.0) {
			float a = clamp(pow(brush_ink(ang, radius, v, seed + fi * 0.37), 0.8) * brush_gain, 0.0, 1.0);
			ink_a = max(ink_a, a * fade * keep);
		}
		if (sheen_alpha > 0.0) {
			float sv = (d - w * 0.9) / (w * 0.8) + 0.5;
			if (sv > 0.0 && sv < 1.0) {
				float s = brush_ink(ang + 0.7, radius, sv, seed + fi * 0.61 + 0.23);
				sheen_a = max(sheen_a, s * fade * keep);
			}
		}
	}
	vec4 ink_col = vec4(ink.rgb, ink_a * ink_alpha);
	vec4 sheen_col = vec4(sheen.rgb, sheen_a * sheen_alpha);
	// 亮线垫在墨线下面。
	float out_a = ink_col.a + sheen_col.a * (1.0 - ink_col.a);
	vec3 out_rgb = out_a > 0.0001
			? (ink_col.rgb * ink_col.a + sheen_col.rgb * sheen_col.a * (1.0 - ink_col.a)) / out_a
			: vec3(0.0);
	COLOR = vec4(out_rgb, out_a) * sprite_tint;
}
