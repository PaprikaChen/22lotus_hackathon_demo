shader_type canvas_item;
// 水中倒影：贴在人物脚下的镜像。思路参照常见的 2D 水面倒影（Kingdom 系列那种）：
//   · 贴脚：每一列都贴着这一列自己的下沿镜像（裙摆下沿是一道弧，中间低两边高），
//     所以整条裙边都和倒影接上，不留缝。每列下沿由 water_reflection.gd 扫出来，
//     存在 contact_profile 里（相对最高那列下沿的行数）。
//   · 近处像镜子、远处才乱：脚边 still_px 内完全不扭，往下逐渐横向扭开，
//     两层不同速度的波叠在一起，相位钉在世界坐标上（人走过去，水纹不跟着走）。
//   · 竖向拖长：水面有起伏时倒影是被竖着拉开的，所以越往下竖向模糊越大，横向只一点毛边。
//   · 横向断纹：越往下越多一道道细的横向空隙（浪尖反的是天光，不是人）。
//   · 颜色：降饱和、稍压暗、往水色靠；越往下越淡。
//     人物本身套了入景调色（sprite_scene_grade.gdshader）时，倒影读的是原画，
//     用 source_gamma / ink_lift_color 做同样的提亮和抬黑，倒影才不会比人还黑。
// 贴图可以是 AtlasTexture（AnimatedSprite2D 的帧）；region_uv 由脚本写入当前帧在图集里
// 的范围，采样被夹在里面，不会串到隔壁帧。

uniform float fade_length = 190.0;        // 从下沿往下多远（世界 px）完全消失
uniform float fade_power = 1.5;
uniform float max_alpha : hint_range(0.0, 1.0) = 0.8;
uniform vec4 water_tint : source_color = vec4(0.52, 0.74, 0.72, 1.0);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.3;
uniform float brightness : hint_range(0.0, 1.5) = 0.9;
uniform float saturation : hint_range(0.0, 1.0) = 0.7;
uniform float line_soften : hint_range(0.0, 1.0) = 0.55;  // 倒影里的铅笔描线压淡多少
uniform float source_gamma : hint_range(0.3, 2.0) = 1.0;  // 跟人物调色的 gamma 一致（1 = 原画）
uniform vec4 ink_lift_color : source_color = vec4(0.0, 0.0, 0.0, 1.0); // 跟人物调色的 ink_color 一致（黑 = 原画）
uniform float still_px = 5.0;             // 脚边这么多世界 px 内完全不扭
uniform float wave_grow_px = 90.0;        // 扭动在这个深度长满
uniform float wave_amplitude = 9.0;       // 横向扭动（贴图像素）
uniform float wave_frequency = 0.12;      // 每世界 px
uniform float wave_speed = 1.4;
uniform float smear_texels = 8.0;         // 最深处的竖向拖长半径（贴图像素）
uniform float fuzz_texels = 1.5;          // 横向毛边半径（贴图像素）
uniform float streak_strength : hint_range(0.0, 1.0) = 0.7;
uniform float streak_scale = 0.22;        // 横向断纹的疏密（每世界 px）
uniform vec4 region_uv = vec4(0.0, 0.0, 1.0, 1.0); // xy = 左上，zw = 右下（图集 UV）
uniform sampler2D contact_profile : filter_linear, repeat_disable;
uniform bool use_profile = false;
uniform float contact_row = 0.0;          // 镜面在帧里的行（贴图像素，最高那列下沿的下边缘）
uniform float texel_world = 0.5;          // 一个贴图像素在世界里多高

varying vec2 world_pos;
varying vec4 sprite_tint;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// 只夹 UV，不把 TEXTURE 当参数传进函数（4.4 的着色器编译器不支持传内置采样器）。
vec2 in_frame(vec2 uv, vec2 px) {
	return clamp(uv, region_uv.xy + px * 0.5, region_uv.zw - px * 0.5);
}

void vertex() {
	sprite_tint = COLOR;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	float col_u = (UV.x - region_uv.x) / max(region_uv.z - region_uv.x, 1e-6);
	float shift = use_profile ? texture(contact_profile, vec2(col_u, 0.5)).r : 0.0;
	// 节点按镜面行整体翻过来；这一列的下沿比镜面低 shift 行，就再往下错开 2×shift 行采样。
	float ty = (UV.y - region_uv.y) / px.y;
	float below = contact_row - ty - shift;   // 这一列下沿往下第几行（贴图像素）
	if (below < 0.0) {
		COLOR = vec4(0.0);
	} else {
		float depth = below * texel_world;     // 世界 px
		float grow = smoothstep(still_px, wave_grow_px, depth);
		float t = TIME * wave_speed;
		float wy = world_pos.y;
		float wave = sin(wy * wave_frequency + t) * 0.55
				+ sin(wy * wave_frequency * 2.17 - t * 1.31 + 1.7) * 0.3;
		float n = noise(vec2(wy * 0.09 + world_pos.x * 0.004, t * 0.5)) - 0.5;
		vec2 uv = vec2(UV.x + (wave + n) * wave_amplitude * grow * px.x, UV.y + 2.0 * shift * px.y);

		// 竖向拖长 + 一点横向毛边：预乘累加，避免透明像素的颜色把边缘染黑。
		float sm = 0.5 + smear_texels * grow;
		float fz = fuzz_texels * (0.3 + grow);
		vec4 acc = vec4(0.0);
		float wsum = 0.0;
		for (int k = -3; k <= 3; k++) {
			float fk = float(k);
			float w = 1.0 - abs(fk) * 0.22;
			float jx = (hash(floor(world_pos) + fk * 7.3) - 0.5) * 2.0 * fz;
			vec4 s = texture(TEXTURE, in_frame(uv + vec2(jx, fk / 3.0 * sm) * px, px));
			acc += vec4(s.rgb * s.a, s.a) * w;
			wsum += w;
		}
		acc /= wsum;
		vec3 rgb = acc.a > 0.0001 ? acc.rgb / acc.a : vec3(0.0);
		rgb = pow(max(rgb, vec3(0.0)), vec3(source_gamma));
		rgb = ink_lift_color.rgb + rgb * (vec3(1.0) - ink_lift_color.rgb);

		float luma = dot(rgb, vec3(0.299, 0.587, 0.114));
		rgb = mix(vec3(luma), rgb, saturation) * brightness;
		rgb = mix(rgb, water_tint.rgb, tint_strength);
		// 描线（很暗的像素）往水色提亮，倒影里不该有一条条清楚的铅笔线；越往下压得越多。
		float ink = 1.0 - smoothstep(0.18, 0.55, luma);
		rgb = mix(rgb, mix(rgb, water_tint.rgb * 0.85, 0.75), ink * line_soften * (0.4 + 0.6 * grow));

		float fade = pow(clamp(1.0 - depth / fade_length, 0.0, 1.0), fade_power);
		float s1 = noise(vec2(world_pos.x * 0.025 + t * 0.35, wy * streak_scale + t * 0.9));
		float s2 = noise(vec2(world_pos.x * 0.06 - t * 0.2, wy * streak_scale * 1.9 - t * 0.6 + 3.1));
		float streak = smoothstep(0.6, 0.85, max(s1, s2 * 0.95)) * streak_strength
				* smoothstep(8.0, 60.0, depth);
		COLOR = vec4(rgb, acc.a * fade * (1.0 - streak) * max_alpha) * sprite_tint;
	}
}
