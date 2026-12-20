shader_type canvas_item;

// beginpage_background_noanim 的右侧墙头上方仍画着一截云影。
// 取这块天空上下两端的干净底色补出渐变，保留墙头的深色描线。
void fragment() {
	vec2 px = UV / TEXTURE_PIXEL_SIZE;
	// 沿右边的斜墙收窄范围，避开窗洞。
	float right_edge = 1380.0 - (px.y - 320.0);
	if (px.x > 910.0 && px.x < right_edge && px.y > 300.0 && px.y < 456.0) {
		vec3 top = texture(TEXTURE, vec2(1060.5, 310.5) * TEXTURE_PIXEL_SIZE).rgb;
		vec3 bottom = texture(TEXTURE, vec2(1140.5, 450.5) * TEXTURE_PIXEL_SIZE).rgb;
		vec3 sky = mix(top, bottom, clamp((px.y - 310.5) / 140.0, 0.0, 1.0));
		vec2 feather = smoothstep(vec2(910.0, 300.0), vec2(980.0, 325.0), px)
				* (1.0 - smoothstep(vec2(right_edge - 8.0, 450.0), vec2(right_edge, 456.0), px));
		float mask = 1.0 - smoothstep(0.125, 0.155, distance(COLOR.rgb, sky));
		mask *= smoothstep(0.0, 0.012, COLOR.r - COLOR.g);
		COLOR.rgb = mix(COLOR.rgb, sky, mask * feather.x * feather.y);
	}
}
