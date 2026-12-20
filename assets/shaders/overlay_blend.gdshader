shader_type canvas_item;
// 叠加（Overlay）混合：还原 PSD 里混合模式为“叠加”的图层。
// 把本贴图当作混合色，叠在它下面已经画好的画面上；不透明度走节点的
// modulate / self_modulate 的 alpha（PSD 图层透明度）。
// 2D 画面在 sRGB 空间合成，和 Photoshop 的默认算法一致。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 layer = texture(TEXTURE, UV) * sprite_tint;
	vec3 base = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec3 low = 2.0 * base * layer.rgb;
	vec3 high = 1.0 - 2.0 * (1.0 - base) * (1.0 - layer.rgb);
	COLOR = vec4(mix(low, high, step(0.5, base)), layer.a);
}
