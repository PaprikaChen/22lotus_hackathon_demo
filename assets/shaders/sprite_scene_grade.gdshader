shader_type canvas_item;
// 角色入景调色：人物原画的墨线 / 黑发是纯黑，放进高饱和、浅色的场景里会显得又暗又重。
// 这里把纯黑抬成 ink_color（场景里最深的颜色那一档），中间调按 gamma 提亮，
// 再整体乘一层环境色、调饱和度。白的地方保持白，透明度不动。
// 节点的 modulate / self_modulate 照常生效。

// 纯黑被抬到的颜色（墨线、黑发最深处）。越亮越不黑。
uniform vec4 ink_color : source_color = vec4(0.07, 0.05, 0.08, 1.0);
// 中间调提亮（1 = 原画，越小越亮）。
uniform float gamma : hint_range(0.3, 2.0) = 0.85;
// 环境色：整体乘上它，往场景色调靠。
uniform vec4 ambient_color : source_color = vec4(1.0, 0.90, 0.95, 1.0);
uniform float ambient_strength : hint_range(0.0, 1.0) = 0.4;
// 饱和度（1 = 原画）。
uniform float saturation : hint_range(0.0, 2.0) = 1.0;

varying vec4 node_tint;

void vertex() {
	node_tint = COLOR;
}

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	vec3 c = pow(max(src.rgb, vec3(0.0)), vec3(gamma));
	// 色阶：黑 → ink_color，白 → 白。
	c = ink_color.rgb + c * (vec3(1.0) - ink_color.rgb);
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, saturation);
	c *= mix(vec3(1.0), ambient_color.rgb, ambient_strength);
	COLOR = vec4(c, src.a) * node_tint;
}
