shader_type canvas_item;
// 借来的彩色道具压进黑白场景用的调色：去饱和 → 压对比 → 乘一层纸色 → 压亮度。
// 只改颜色，不动 alpha 和位置。
//
// keep_rect（贴图像素，x / y / w / h）里的颜色原样保留——给点燃的香头那粒红火星用，
// 整炉调灰了火星还得是红的，不然看不出点着了。w 或 h 为 0 = 不保留任何区域。

uniform float saturation : hint_range(0.0, 1.0) = 0.2;
// 1 = 原对比；< 1 往中灰收，借来的道具线条比场景里的重，收一点才不跳。
uniform float contrast : hint_range(0.0, 1.5) = 0.85;
uniform float brightness : hint_range(0.0, 2.0) = 0.85;
uniform vec4 tint : source_color = vec4(0.92, 0.86, 0.76, 1.0);
uniform vec4 keep_rect = vec4(0.0, 0.0, 0.0, 0.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float luma = dot(tex.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 rgb = mix(vec3(luma), tex.rgb, saturation);
	rgb = (rgb - 0.5) * contrast + 0.5;
	rgb = clamp(rgb, 0.0, 1.0) * tint.rgb * brightness;

	vec2 px = UV / TEXTURE_PIXEL_SIZE;
	bool keep = keep_rect.z > 0.0 && keep_rect.w > 0.0
		&& px.x >= keep_rect.x && px.x <= keep_rect.x + keep_rect.z
		&& px.y >= keep_rect.y && px.y <= keep_rect.y + keep_rect.w;
	if (keep) {
		rgb = tex.rgb;
	}
	COLOR = vec4(rgb, tex.a) * COLOR;
}
