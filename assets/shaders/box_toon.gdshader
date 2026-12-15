shader_type spatial;
// 拼箱子特写的三渲二材质：亮面 / 暗面 / 深暗面三档硬分界，贴图细节压平一点。
// 颜色最终由 box_post.gdshader 的渐变映射决定，这里只负责“明暗分块”干净。
render_mode cull_back, specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform bool use_normal = false;
// 贴图压平：0 = 原样，1 = 只剩大块颜色（用模糊的 mip 混进去）。
uniform float flatten : hint_range(0.0, 1.0) = 0.75;
uniform float normal_depth : hint_range(0.0, 2.0) = 0.45;
// 两道明暗分界（N·L × 阴影）。
uniform float band_lo : hint_range(0.0, 1.0) = 0.06;
uniform float band_hi : hint_range(0.0, 1.0) = 0.5;
uniform float band_soft : hint_range(0.001, 0.2) = 0.025;
uniform float mid_level : hint_range(0.0, 1.0) = 0.55;
// 漆灰底模拟（2026-12-16 试）：把朱漆贴图换成褪色后露出的浅灰漆底，只在缝隙 / 暗处留一点残红。
// 0 = 原贴图。正式版要的话在 Blender 里重新烘焙，这里只是看效果。
uniform float ground_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ground_tint : source_color = vec4(0.93, 0.9, 0.86, 1.0);
uniform float ground_lo : hint_range(0.0, 1.0) = 0.28;
uniform float ground_gain : hint_range(0.0, 4.0) = 1.2;
// 残红：缝隙里留多少原来的红（色相保留，亮度跟灰底走）。
uniform float residual : hint_range(0.0, 1.0) = 0.6;
// 外轮廓边光（背光那侧的一道亮边）。
uniform float rim : hint_range(0.0, 1.0) = 0.18;

void fragment() {
	vec3 sharp = texture(albedo_tex, UV).rgb;
	vec3 soft = textureLod(albedo_tex, UV, 4.0).rgb;
	vec3 c = mix(sharp, soft, flatten);
	if (ground_amount > 0.0) {
		const vec3 W = vec3(0.2126, 0.7152, 0.0722);
		float l = dot(sharp, W);
		float ls = dot(soft, W);
		float redness = clamp((sharp.r - max(sharp.g, sharp.b)) / max(sharp.r, 0.001), 0.0, 1.0);
		float crev = smoothstep(0.05, 0.45, (ls - l) / max(ls, 0.001));
		vec3 g = ground_tint.rgb * clamp(ground_lo + dot(c, W) * ground_gain, 0.0, 1.0);
		vec3 rc = sharp / max(l, 0.001) * dot(g, W) * 0.85;
		rc = mix(vec3(dot(rc, W)), rc, 0.6);
		float keep = residual * redness * (0.3 + 0.7 * crev);
		c = mix(c, mix(g, rc, keep), ground_amount);
	}
	ALBEDO = albedo.rgb * c;
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		// 补光（点光）：不分档，包裹式的柔光，只把暗部轻轻托起来，不产生新的硬边。
		float wrap = clamp((dot(NORMAL, LIGHT) + 0.6) / 1.6, 0.0, 1.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * wrap / PI;
	} else {
		float lit = max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION;
		float t = smoothstep(band_lo - band_soft, band_lo + band_soft, lit) * mid_level
			+ smoothstep(band_hi - band_soft, band_hi + band_soft, lit) * (1.0 - mid_level);
		DIFFUSE_LIGHT += LIGHT_COLOR * t / PI;
		float r = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * step(0.5, r) * rim * 0.25 / PI;
	}
}
