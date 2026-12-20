shader_type canvas_item;
// 云朵缓慢翻涌，三层变化叠在一起：
//   · 扭动：用平滑噪声轻轻扭动贴图采样，轮廓像在慢慢变形；
//   · 边缘长消：只动半透明的喷枪颗粒边，按缓慢流动的噪声让一段边鼓出来、另一段缩回去，
//     云的外形一直在变，但实心的云身不受影响；
//   · 呼吸：整朵云的浓淡隔二十来秒慢慢起落一次。
// 不透明度底子仍走节点的 modulate / self_modulate。
// 每朵云用自己的材质、给不同的 noise_seed，几朵云就不会同步；种子不跟位置走，
// 所以平移的云翻涌速度也不会变。
// 贴图四周要有透明边（≥ warp_pixels），否则扭到边界外会拖出条纹。

uniform vec2 noise_seed = vec2(0.0, 0.0);
uniform float warp_pixels = 12.0;     // 最大扭动距离（贴图像素）
uniform float warp_scale = 0.004;     // 噪声频率（每贴图像素），越小起伏越大块
uniform float warp_speed = 0.08;      // 翻涌快慢
uniform float edge_breath : hint_range(0.0, 1.0) = 0.6;   // 边缘长消的强度
uniform float edge_scale = 0.006;     // 边缘长消的块大小（每贴图像素）
uniform float edge_speed = 0.06;
uniform float opacity_breath : hint_range(0.0, 1.0) = 0.18; // 浓淡起落的幅度（比例）
uniform float opacity_breath_seconds = 23.0;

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

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec2 px = UV / TEXTURE_PIXEL_SIZE;
	float t = TIME * warp_speed;
	vec2 q = px * warp_scale + noise_seed;
	vec2 w = vec2(
			noise(q + vec2(t, 0.0)) + 0.5 * noise(q * 2.1 + vec2(0.0, -t * 1.3)),
			noise(q + vec2(5.2, 1.3) - vec2(0.0, t)) + 0.5 * noise(q * 2.3 + vec2(t * 1.1, 3.7))) / 1.5 - 0.5;
	vec2 uv = UV + w * 2.0 * warp_pixels * TEXTURE_PIXEL_SIZE;
	vec4 c = texture(TEXTURE, uv);

	// 边缘长消：4a(1-a) 只在半透明处不为零，实心和全透明都不动。
	float te = TIME * edge_speed;
	vec2 e = px * edge_scale + noise_seed * 1.7;
	float grow = (noise(e + vec2(te, -te * 0.6)) * 0.65 + noise(e * 2.3 - vec2(te * 0.8, 0.0)) * 0.35) - 0.5;
	float a = c.a;
	a = clamp(a + grow * 2.0 * edge_breath * 4.0 * a * (1.0 - a), 0.0, 1.0);

	float breath = 1.0 - opacity_breath * (0.5 + 0.5 * sin(TIME * TAU / max(opacity_breath_seconds, 0.1)
			+ noise_seed.x * 3.1 + noise_seed.y * 1.3));
	COLOR = vec4(c.rgb, a * breath) * sprite_tint;
}
