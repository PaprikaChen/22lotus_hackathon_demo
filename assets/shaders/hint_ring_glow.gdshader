shader_type canvas_item;
render_mode unshaded, blend_add;
// 可点机关的提示光圈：一圈细亮线 + 内外两侧的柔光，慢慢呼吸。纯表现，不参与点击。
// 尺寸都按 UV（0..1）算，节点是正方形时就是正圆。
// 节点（和父节点）的 modulate 透明度照常生效，用来淡入淡出。

uniform vec4 glow_color : source_color = vec4(1.0, 0.93, 0.78, 1.0);
// 亮线所在的半径。
uniform float ring_radius : hint_range(0.05, 0.5) = 0.23;
// 亮线的半宽。
uniform float ring_width : hint_range(0.001, 0.2) = 0.03;
// 柔光从亮线向两侧衰减的距离，和柔光相对亮线的强度。
uniform float halo_width : hint_range(0.001, 0.3) = 0.06;
uniform float halo_strength : hint_range(0.0, 3.0) = 0.45;
uniform float intensity : hint_range(0.0, 2.0) = 0.32;
// 呼吸：角速度（弧度 / 秒）和最暗时降掉的比例，0 = 不呼吸。
uniform float pulse_speed = 2.6;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	float r = length(UV - vec2(0.5));
	float d = abs(r - ring_radius);
	// 高斯截面：亮线中间最亮、两侧柔和地化开，不出硬边。
	float line = exp(-(d * d) / (ring_width * ring_width));
	float halo = exp(-d / halo_width) * halo_strength;
	float edge = 1.0 - smoothstep(0.42, 0.5, r);
	float pulse = 1.0 - pulse_amount * (0.5 + 0.5 * sin(TIME * pulse_speed));
	float a = (line + halo) * edge * intensity * pulse * COLOR.a;
	COLOR = vec4(glow_color.rgb * a, 1.0);
}
