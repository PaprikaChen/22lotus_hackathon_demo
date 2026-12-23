shader_type canvas_item;
// 乘法混合：投影只压暗墙面，墙纸铅笔纹理的明暗关系原样保留。
render_mode unshaded, blend_mul;
#include "res://assets/shaders/dream_wave.gdshaderinc"

uniform sampler2D silhouette : filter_linear, repeat_disable;
uniform sampler2D wall_a : filter_linear, repeat_disable;
uniform sampler2D wall_b : filter_linear, repeat_disable;
uniform vec4 wall_a_rect;
uniform vec4 wall_b_rect;
uniform vec2 frame_start;
// 终击补间图集：相邻两格按小数进度混合，慢放也不跳格。平时为 0。
uniform vec2 frame_next;
uniform float frame_mix;
uniform vec2 sprite_offset;
uniform bool flip_shadow;
uniform float scene_strength;
uniform vec4 candle;
uniform float nightmare = 0.;
uniform vec4 hem;
uniform float dissolve;
uniform vec2 grip_local;
varying vec2 local_point;
varying vec2 world;

const vec2 FRAME_SIZE = vec2(512., 568.);
const vec2 FRAME_ORIGIN = vec2(256., 312.);
// 墙底约 0.72 时与旧版薄墨（0.155, 0.125, 0.19）压暗量相同，偏冷紫。
const vec3 WALL_SHADE = vec3(0.785, 0.826, 0.736);
const vec3 LINE_SHADE = vec3(0.70, 0.71, 0.67);

void vertex() {
	local_point = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float wall_edge(vec2 uv, vec2 size) {
	vec2 edge = min(uv, vec2(1.) - uv) * size;
	return smoothstep(0., 3., min(edge.x, edge.y));
}

float silhouette_at(vec2 p) {
	// 上身照抄丽娘，只把膝下裙摆拉到身后的地面线。
	float slope_x = clamp(p.x / 112., -1., 1.);
	float floor_y = slope_x < 0. ? mix(hem.y, hem.x, -slope_x) : mix(hem.y, hem.z, slope_x);
	float knee_y = hem.w - 144.;
	if (p.y > knee_y) {
		p.y = knee_y + (p.y - knee_y) * 144. / max(floor_y - knee_y, 24.);
	}
	vec2 frame = p - sprite_offset + FRAME_ORIGIN;
	if (flip_shadow) {
		frame.x = FRAME_SIZE.x - frame.x;
	}
	vec2 valid = step(vec2(0.), frame) * step(frame, FRAME_SIZE - 0.01);
	vec2 sheet = vec2(textureSize(silhouette, 0));
	float shape = texture(silhouette, (frame_start + frame) / sheet).r;
	if (frame_mix > 0.) {
		shape = mix(shape, texture(silhouette, (frame_next + frame) / sheet).r, frame_mix);
	}
	return shape * valid.x * valid.y;
}

void fragment() {
	vec2 p = local_point;
	float ink = ink_coverage(SCREEN_UV);
	// 裙脚和演出扣点不动。只有正常跟随的上半身随焰心轻轻偏移。
	float warmth = (1. - ink) * candle.z;
	p.x += candle.w * 1.65 * smoothstep(90., 430., -p.y) * warmth * (1. - scene_strength);
	float keep = 1.;
	float rim = 0.;
	if (dissolve > 0.) {
		// 影子被扣住的手吸走：离掌心越远、越靠近脚边越先散，掌下最后。
		vec2 to_grip = grip_local - local_point;
		float reach = length(to_grip);
		vec2 toward = to_grip / max(reach, 1.);
		float angle = atan(toward.y, toward.x);
		float flow = reach * 0.011 + dissolve * 2.4;
		float fiber = 0.62 * ink_noise(vec2(angle * 9., flow))
			+ 0.38 * ink_noise(vec2(angle * 23. + 5., flow * 2.3));
		float paper = 0.5 * ink_noise(world * 0.31) + 0.5 * ink_noise(world * 0.77 + 9.);
		float far = clamp(reach / 300., 0., 1.);
		float feet = clamp(1. + local_point.y / 320., 0., 1.);
		float life = 0.48 * (1. - far) + 0.14 * (1. - feet) + 0.28 * fiber + 0.10 * paper;
		// 掌下留到最后，但留下的一团跟着纤维起毛、越散越小，不剩一块圆墨。
		// 只往身子那侧拖出墨丝，掌心另一侧收得短，不炸成一圈放射线。
		float behind = clamp(flip_shadow ? -toward.x : toward.x, 0., 1.);
		float hold = mix(64., 20., smoothstep(0.3, 0.9, dissolve)) * (0.6 + 0.8 * fiber)
			* (0.45 + 0.55 * behind);
		life = mix(life, 1.02, 1. - smoothstep(hold * 0.3, hold, reach));
		float edge = mix(-0.08, 1.06, dissolve);
		keep = smoothstep(edge - 0.015, edge + 0.11, life);
		rim = exp(-pow((life - edge - 0.03) / 0.035, 2.)) * keep;
		// 散开的墨顺着纤维往掌心挪。
		p -= toward * 30. * smoothstep(0., 1., dissolve) * far;
	}
	float shadow = silhouette_at(p) * keep;
	vec2 wall_a_uv = (world - wall_a_rect.xy) / wall_a_rect.zw;
	vec2 wall_b_uv = (world - wall_b_rect.xy) / wall_b_rect.zw;
	float receiver = max(texture(wall_a, wall_a_uv).r * wall_edge(wall_a_uv, wall_a_rect.zw),
		texture(wall_b, wall_b_uv).r * wall_edge(wall_b_uv, wall_b_rect.zw));
	float pool = 1. - smoothstep(32., 219., distance(world, candle.xy));
	float light = warmth * pool;
	float pigment = (0.24 + scene_strength * 0.20 - ink * 0.065
		+ .047 * light - .055 * (1. - pool) * warmth) * (1. + 0.55 * rim);
	// 遮住当前色温的反光，影里仍能看见墙本来的冷紫色和纸纹。
	vec3 blocked = mix(vec3(.19, .067, -.04), vec3(.20, -.022, .135), nightmare);
	vec3 shade = mix(WALL_SHADE, LINE_SHADE, ink) + blocked * light;
	COLOR = vec4(vec3(1.) - shade * clamp(shadow * pigment * receiver, 0., 1.), 1.);
}
