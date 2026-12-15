shader_type spatial;
// 拼箱子特写的后处理：墨线描边 + 渐变映射 + 竖向染色 + 纸纹 + 外轮廓色边。
// 挂在贴着镜头的全屏四边形上（box_toon_style.gd），只影响拼箱子的 SubViewport。
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;

// 亮度 → 颜色。左 = 最暗，右 = 最亮。
uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
// 亮度先拉一下再查表：把画面的亮度分布摊开到整条渐变上。
uniform float lum_lo : hint_range(0.0, 1.0) = 0.06;
uniform float lum_hi : hint_range(0.0, 1.0) = 0.7;
// 明暗分块：亮度量化成几档（0 = 不量化）。
uniform float posterize : hint_range(0.0, 8.0) = 0.0;

// 箱子自己的颜色（朱漆、铜活、金线）：有颜色的地方保留原来的色相，
// 只把饱和度压低、明度按渐变走，再往色板里靠一点。灰的地方（漆皮剥落、桌面）全走渐变。
uniform float keep_hue : hint_range(0.0, 1.0) = 0.85;
// 保留下来的颜色还剩多少饱和度。
uniform float hue_sat : hint_range(0.0, 1.5) = 0.6;
// 色相整体偏一点（负 = 红往玫瑰 / 紫红偏，贴近游戏里的灰粉调）。
uniform float hue_shift : hint_range(-0.1, 0.1) = -0.015;
// 保留色的明度范围（对应渐变最暗到最亮）。
uniform float hue_v_lo : hint_range(0.0, 1.0) = 0.2;
uniform float hue_v_hi : hint_range(0.0, 1.0) = 0.9;
// 暗部往色板靠多少（暗部偏冷，像画里的阴影）。
uniform float shadow_pull : hint_range(0.0, 1.0) = 0.45;

// 背景（远处没东西的地方）上下渐变。
uniform vec4 bg_top : source_color = vec4(0.08, 0.08, 0.1, 1.0);
uniform vec4 bg_bottom : source_color = vec4(0.18, 0.15, 0.18, 1.0);
// 整屏竖向染色（上冷下暖之类），乘在结果上。
uniform vec4 tint_top : source_color = vec4(1.0);
uniform vec4 tint_bottom : source_color = vec4(1.0);
uniform float tint_amount : hint_range(0.0, 1.0) = 0.0;

// 墨线。
uniform vec4 ink : source_color = vec4(0.12, 0.11, 0.14, 1.0);
uniform float line_px : hint_range(0.5, 4.0) = 1.4;
uniform float depth_gain = 40.0;
uniform float normal_gain = 1.0;
// 法线折角多大才算棱（越大线越少，法线贴图的细碎起伏不出线）。
uniform float normal_lo : hint_range(0.0, 1.0) = 0.4;
uniform float line_alpha : hint_range(0.0, 1.0) = 0.9;
// 外轮廓色边（梦核那种粉 / 青错位），0 = 关。
uniform vec4 fringe_a : source_color = vec4(1.0, 0.45, 0.75, 1.0);
uniform vec4 fringe_b : source_color = vec4(0.35, 0.95, 0.9, 1.0);
uniform float fringe : hint_range(0.0, 1.0) = 0.0;
uniform float fringe_px : hint_range(0.0, 8.0) = 2.5;

uniform float grain : hint_range(0.0, 0.2) = 0.03;

// —— 暗夜（2026-12-16）：往游戏本身的画面靠 ——
// 远处溶进雾里（米，按离镜头的距离）；雾色 = 背景色。桌子边缘就看不见了。
uniform float fog_start = 100.0;
uniform float fog_end = 200.0;
// 背景里慢慢飘的雾（0 = 平的渐变）。
uniform float bg_mist : hint_range(0.0, 1.0) = 0.0;
// 四周压暗，和它的“呼吸”幅度。
uniform float vignette : hint_range(0.0, 1.0) = 0.0;
uniform float vignette_breathe : hint_range(0.0, 0.5) = 0.0;
// 上下黑边（占屏高的比例，和关卡里的电影黑边一致）。
uniform float letterbox : hint_range(0.0, 0.2) = 0.0;
uniform vec4 letterbox_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// 粗颗粒（像画里那种纸面 / 印刷的斑点），乘在颜色上。
uniform float grain_coarse : hint_range(0.0, 0.6) = 0.0;
// 墨线抖动（像素），让线不那么机械。
uniform float wobble : hint_range(0.0, 3.0) = 0.0;
// 亮处的雾状泛光。
uniform float glow : hint_range(0.0, 1.0) = 0.0;
uniform vec4 glow_color : source_color = vec4(0.6, 0.7, 1.0, 1.0);

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

bool is_sky(vec2 uv) {
	return texture(depth_tex, uv).r <= 0.000001;
}

vec3 nrm(vec2 uv) {
	return texture(normal_tex, uv).xyz * 2.0 - 1.0;
}

// 某点的边缘：x = 深度断层（外轮廓），y = 法线折角（棱）。
vec2 edge_at(vec2 uv, vec2 px, mat4 inv_proj) {
	float dc = linear_depth(uv, inv_proj);
	vec3 nc = nrm(uv);
	float e_d = 0.0;
	float e_n = 0.0;
	vec2 offs[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	for (int i = 0; i < 4; i++) {
		float d = linear_depth(uv + offs[i], inv_proj);
		e_d = max(e_d, abs(d - dc) / max(dc, 0.001));
		e_n = max(e_n, 1.0 - dot(nc, nrm(uv + offs[i])));
	}
	return vec2(smoothstep(0.02, 0.05, e_d * depth_gain * 0.025),
		smoothstep(normal_lo, normal_lo + 0.15, e_n * normal_gain));
}

vec3 to_srgb(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// 全部在 sRGB 里算（和画师调色时看到的一样），最后再转回线性交给引擎。
	vec2 uv = SCREEN_UV;
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec3 src = to_srgb(textureLod(screen_tex, uv, 0.0).rgb);
	bool sky = is_sky(uv);

	vec3 col;
	vec3 bg = mix(to_srgb(bg_top.rgb), to_srgb(bg_bottom.rgb), uv.y);
	if (bg_mist > 0.0) {
		float m = vnoise(uv * vec2(3.0, 5.0) + vec2(TIME * 0.015, TIME * 0.006))
			* 0.6 + vnoise(uv * vec2(7.0, 11.0) - vec2(TIME * 0.01, 0.0)) * 0.4;
		bg = mix(bg, bg * 1.6 + 0.02, (m - 0.35) * bg_mist);
	}
	if (sky) {
		col = bg;
	} else {
		float lum = dot(src, vec3(0.299, 0.587, 0.114));
		float t = clamp((lum - lum_lo) / max(lum_hi - lum_lo, 0.001), 0.0, 1.0);
		if (posterize > 0.5) {
			t = (floor(t * posterize) + 0.5) / posterize;
		}
		vec3 mapped = to_srgb(texture(ramp, vec2(t, 0.5)).rgb);
		// 有颜色的地方保留色相。
		vec3 hsv = rgb2hsv(src);
		float chroma_mask = smoothstep(0.15, 0.4, hsv.y) * smoothstep(0.05, 0.14, hsv.z);
		vec3 kept = hsv2rgb(vec3(fract(hsv.x + hue_shift), clamp(hsv.y * hue_sat, 0.0, 1.0),
			mix(hue_v_lo, hue_v_hi, t)));
		kept = mix(kept, mapped, 0.08 + shadow_pull * (1.0 - t));
		mapped = mix(mapped, kept, chroma_mask * keep_hue);
		col = mix(src, mapped, amount);
		float dist = linear_depth(uv, INV_PROJECTION_MATRIX);
		col = mix(col, bg, smoothstep(fog_start, fog_end, dist));
	}
	if (glow > 0.0) {
		vec3 haze = to_srgb(textureLod(screen_tex, uv, 5.0).rgb);
		float hl = dot(haze, vec3(0.299, 0.587, 0.114));
		col += to_srgb(glow_color.rgb) * smoothstep(0.25, 0.8, hl) * glow * 0.35;
	}

	// 整屏竖向染色。
	vec3 tint = mix(to_srgb(tint_top.rgb), to_srgb(tint_bottom.rgb), uv.y);
	col = mix(col, col * tint * 1.12, tint_amount);

	// 墨线：外轮廓 + 棱。色边只跟外轮廓走，左右错开。
	vec2 lp = px * line_px;
	vec2 euv = uv;
	if (wobble > 0.0) {
		euv += (vec2(vnoise(FRAGCOORD.xy * 0.035), vnoise(FRAGCOORD.xy * 0.035 + 17.0)) - 0.5) * px * wobble * 2.0;
	}
	// 线和色边都跟着雾淡出；开了远雾时天空一侧不画（不然桌面尽头会留一条地平线），物体那一侧照样有线。
	float line_fade = sky ? (fog_end < 100.0 ? 0.0 : 1.0)
		: 1.0 - smoothstep(fog_start, fog_end, linear_depth(uv, INV_PROJECTION_MATRIX));
	vec2 e = edge_at(euv, lp, INV_PROJECTION_MATRIX) * line_fade;
	float line = max(e.x, e.y * 0.75);
	if (fringe > 0.0) {
		vec2 fo = vec2(px.x * fringe_px, 0.0);
		float ea = edge_at(uv - fo, lp, INV_PROJECTION_MATRIX).x;
		float eb = edge_at(uv + fo, lp, INV_PROJECTION_MATRIX).x;
		col = mix(col, to_srgb(fringe_a.rgb), ea * line_fade * (1.0 - line) * fringe * 0.75);
		col = mix(col, to_srgb(fringe_b.rgb), eb * line_fade * (1.0 - line) * fringe * 0.75);
	}
	col = mix(col, to_srgb(ink.rgb), line * line_alpha);

	col += (hash(floor(FRAGCOORD.xy)) - 0.5) * grain;
	if (grain_coarse > 0.0) {
		float speck = vnoise(FRAGCOORD.xy * 0.45) * 0.55 + hash(floor(FRAGCOORD.xy * 0.5)) * 0.45;
		col *= 1.0 - grain_coarse * smoothstep(0.45, 0.95, speck);
	}
	if (vignette > 0.0) {
		float d = length((uv - 0.5) * vec2(1.25, 1.0));
		float breathe = 1.0 + vignette_breathe * sin(TIME * 0.5);
		col *= 1.0 - clamp(vignette * breathe * smoothstep(0.25, 0.8, d), 0.0, 1.0);
	}
	if (uv.y < letterbox || uv.y > 1.0 - letterbox) {
		col = to_srgb(letterbox_color.rgb);
	}
	ALBEDO = to_linear(clamp(col, 0.0, 1.0));
}
