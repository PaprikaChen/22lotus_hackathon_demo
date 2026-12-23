shader_type canvas_item;

// 灯谜版长卷上的三盏灯。坐标按原稿，导入缩放不影响落笺位置。
uniform float elapsed = 2.0;

void fragment() {
	vec2 p = UV * vec2(16366.0, 1080.0);
	float start = 0.0;
	float top = 440.0;
	float bottom = 700.0;
	bool middle = abs(p.x - 11831.0) < 56.0;
	if (middle) {
		start = 0.32;
		top = 432.0;
		bottom = 625.0;
	} else if (abs(p.x - 12014.0) < 56.0) {
		start = 0.64;
		top = 258.0;
		bottom = 539.0;
	}
	if (middle || abs(p.x - 12014.0) < 56.0 || abs(p.x - 11327.0) < 56.0) {
		float t = elapsed - start;
		float edge = mix(top, bottom + 6.0, smoothstep(0.1, 0.59, t));
		// 两张长图都烘有淡淡的蓝光。只让灯和纸变亮暗，避免把光晕切成方块。
		float ink = smoothstep(0.17, 0.52, COLOR.a);
		COLOR.a *= 1.0 - smoothstep(edge, edge + 3.0, p.y) * smoothstep(0.18, 0.40, COLOR.a);
		float flash = smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.14, 0.65, t));
		float lamp = 1.0 - smoothstep(top - 24.0, top, p.y);
		COLOR.rgb *= 1.0 + ink * lamp * flash * 0.82;
	}
}
