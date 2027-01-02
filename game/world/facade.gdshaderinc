// What a facade looks like at a point. Shared by the buildings and by the reflections traced in the street,
// so a lit window and its reflection always agree.
float wall_hash(vec2 p, float seed) {
	vec3 q = fract(vec3(p.xyx) * 0.1031 + seed * 0.0137);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec2 window_size(float shop) {
	return mix(vec2(1.55, 2.9), vec2(3.4, 3.3), shop);
}

void window_frame(vec2 cell, float shop, float seed, out vec2 low, out vec2 high) {
	low = mix(vec2(0.22 + 0.06 * wall_hash(vec2(cell.x, 77.0), seed), 0.32), vec2(0.07, 0.08), shop);
	high = mix(vec2(0.8, 0.78), vec2(0.93, 0.74), shop);
}

float shuttered(vec2 cell, float shop, float seed) {
	return shop * step(0.48, wall_hash(cell + 21.0, seed));
}

vec3 window_lamp(vec2 cell, float shop, float seed, vec3 tint) {
	float lit = step(mix(0.7, 0.38, shop), wall_hash(cell, seed));
	float warm = step(0.38, wall_hash(cell + 9.0, seed));
	return lit * mix(tint, vec3(1.0, 0.6, 0.27), warm) * (0.5 + 0.8 * wall_hash(cell + 3.0, seed));
}

vec3 wall_paint(float seed) {
	float style = floor(fract(seed * 0.37) * 3.0);
	vec3 base = style < 0.5 ? vec3(0.2, 0.205, 0.215) : (style < 1.5 ? vec3(0.2, 0.115, 0.09) : vec3(0.125, 0.17, 0.175));
	return base * (0.8 + 0.45 * fract(seed * 0.713));
}
