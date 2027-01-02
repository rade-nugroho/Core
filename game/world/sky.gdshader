shader_type sky;

// Low cloud lit from below by the city. It does not move, so reflections are only computed once.
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x), mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}

void sky() {
	float height = max(EYEDIR.y, 0.0);
	vec2 p = EYEDIR.xz / (height + 0.25);
	float cloud = noise(p * 1.6) * 0.5 + noise(p * 3.7 + 9.0) * 0.28 + noise(p * 8.5 + 4.0) * 0.15 + noise(p * 19.0) * 0.07;
	vec3 deep = mix(vec3(0.016, 0.024, 0.042), vec3(0.05, 0.062, 0.088), smoothstep(0.3, 0.75, cloud));
	vec3 city = mix(vec3(0.085, 0.07, 0.085), vec3(0.03, 0.05, 0.08), smoothstep(-0.6, 0.6, EYEDIR.x));
	COLOR = deep + city * exp(-height * 4.5) * (0.6 + 0.8 * cloud);
}
