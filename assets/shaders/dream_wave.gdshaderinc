// xy 是丽娘在屏幕中的位置，z 是展开进度，w 是宽高比。所有景深共用同一条波前。
uniform vec4 dream_wave = vec4(0.5, 0.5, 0.0, 1.77778);

float ink_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float ink_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(ink_hash(i), ink_hash(i+vec2(1,0)), f.x),
		mix(ink_hash(i+vec2(0,1)), ink_hash(i+vec2(1,1)), f.x), f.y);
}

float ink_distance(vec2 uv) {
	vec2 aspect = vec2(dream_wave.w, 1.0);
	vec2 p = (uv - dream_wave.xy) * aspect;
	vec2 corner = max(dream_wave.xy, 1.0 - dream_wave.xy) * aspect;
	float radius = mix(-0.09, length(corner) + 0.09, dream_wave.z);
	float fibers = (ink_noise(p * 9.0) - 0.5) * 0.058
		+ (ink_noise(p * vec2(48.0, 96.0)) - 0.5) * 0.021;
	return length(p) + fibers - radius;
}

float ink_coverage(vec2 uv) {
	if (dream_wave.z <= 0.0 || dream_wave.z >= 1.0) {
		return dream_wave.z;
	}
	return 1.0 - smoothstep(-0.028, 0.028, ink_distance(uv));
}
