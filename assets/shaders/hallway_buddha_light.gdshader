shader_type canvas_item;
#include "res://assets/shaders/dream_paint.gdshaderinc"
// 游廊河段远景佛像的立体打光（2026-12-18 第二版）：不再在平面上做浮雕，
// 而是用 tools/bake_buddha_shading.py 烘出来的光影图（法线 + 凹处遮蔽 + 高度，
// 和原画同尺寸同位置）当这颗头的立体形体，给它打一盏柔和的斜光：
//   · 漫反射用"包裹光"（wrap），明暗交界很软，背光那半张脸自然沉下去；
//   · 沿光的方向在高度图里走一段，被前面的鼻子、眉弓、脸颊挡住就落进软阴影；
//   · 眼窝、鼻翼旁、人中这些凹处再压暗一点；
//   · 暗部偏冷紫，亮部加一层暖光。
// 远景空气透视参数同 hallway_distant_art（天空脚本照样改 haze_color，光色也由它改）。

uniform vec4 haze_color : source_color = vec4(0.42, 0.50, 0.53, 1.0);
uniform float haze : hint_range(0.0, 1.0) = 0.3;
uniform float desaturate : hint_range(0.0, 1.0) = 0.35;
uniform float contrast : hint_range(0.0, 1.5) = 0.75;
uniform float low_haze : hint_range(0.0, 1.0) = 0.15;

// 光影图：R、G = 法线 x、y，B = 凹处遮蔽，A = 高度（× height_scale 像素）。
uniform sampler2D shade_map : filter_linear, repeat_disable;
uniform float height_scale = 320.0;
// 光从哪来（x 右、y 下、z 朝镜头）。
uniform vec3 light_dir = vec3(0.9, -0.35, 0.35);
uniform vec4 light_color : source_color = vec4(1.0, 0.86, 0.80, 1.0);
// 暗部乘上的颜色（偏冷紫）；越暗阴影越重。
uniform vec4 shadow_color : source_color = vec4(0.5, 0.46, 0.6, 1.0);
// 包裹光：越大明暗交界越软、暗部越亮。
uniform float wrap : hint_range(0.0, 1.0) = 0.3;
// 亮部暖光叠加的强度。
uniform float key : hint_range(0.0, 1.0) = 0.34;
// 凹处遮蔽强度。
uniform float occlusion : hint_range(0.0, 1.0) = 0.6;
// 软阴影：取样间距（贴图像素）、多高的遮挡算全黑（像素，越大越软）、强度。
uniform float shadow_step = 14.0;
uniform float shadow_softness = 40.0;
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.75;

varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

float lum(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	vec4 sh = texture(shade_map, UV);
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec3 L = normalize(light_dir);

	// 先做远景空气透视（同 hallway_distant_art）；光打在冲淡后的颜色上，
	// 再按雾的浓度打折扣，这样明暗不会被雾整个吃掉。
	vec3 art = src.rgb;
	float l0 = lum(art);
	art = mix(art, vec3(l0), desaturate);
	float pivot = lum(haze_color.rgb);
	art = (art - pivot) * contrast + pivot;
	float fog = clamp(haze + low_haze * UV.y, 0.0, 1.0);
	art = mix(art, haze_color.rgb, fog);
	float reach = 1.0 - fog * 0.5;

	// 形体漫反射（包裹光，交界很软）。
	vec2 nxy = sh.rg * 2.0 - 1.0;
	vec3 N = vec3(nxy, sqrt(max(1.0 - dot(nxy, nxy), 0.0)));
	float diffuse = clamp((dot(N, L) + wrap) / (1.0 + wrap), 0.0, 1.0);

	// 软阴影：朝光走，前面的形体高过光线就挡住一部分。
	float h0 = sh.a * height_scale;
	vec2 dir = normalize(L.xy);
	float rise = L.z / max(length(L.xy), 0.001);
	float blocked = 0.0;
	for (int i = 1; i <= 20; i++) {
		float dist = float(i) * shadow_step;
		float hs = texture(shade_map, UV + dir * dist * px).a * height_scale;
		blocked = max(blocked, (hs - (h0 + dist * rise)) / shadow_softness);
	}
	float shadow = 1.0 - clamp(blocked, 0.0, 1.0) * shadow_strength;

	float light = diffuse * shadow;
	float ao = mix(1.0, sh.b, occlusion);
	vec3 tone = mix(shadow_color.rgb, vec3(1.0), light) * ao;
	art *= mix(vec3(1.0), tone, reach);
	art += light_color.rgb * key * reach * pow(light, 1.4) * (0.5 + 0.5 * l0);

	COLOR = vec4(art, src.a) * sprite_tint;
	COLOR = dream_paint(COLOR, sprite_tint, UV, SCREEN_UV);
}
