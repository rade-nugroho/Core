shader_type spatial;

// 1.0 when the district has power, 0.0 after a blackout.
uniform float power = 1.0;
instance uniform float seed = 0.0;
instance uniform vec3 tint : source_color = vec3(0.3, 0.6, 0.9);

varying vec3 world_at;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.3) * 43758.5453);
}

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 wall = abs(world_normal.x) > 0.5 ? world_at.zy : world_at.xy;
	vec2 grid = wall / vec2(2.1, 3.1);
	vec2 cell = floor(grid);
	vec2 inside = fract(grid);
	float side = step(abs(world_normal.y), 0.5);
	float window = step(0.2, inside.x) * step(inside.x, 0.8) * step(0.3, inside.y) * step(inside.y, 0.78) * side;
	float lit = step(0.74, hash(cell));
	float warm = step(0.5, hash(cell + 9.0));
	float grime = 0.75 + 0.25 * hash(floor(wall * 1.7));
	float seam = side * (step(inside.y, 0.05) + step(inside.x, 0.03));
	vec3 concrete = vec3(0.105, 0.115, 0.135) * grime * (1.0 - 0.45 * min(seam, 1.0));
	vec3 glow = mix(tint, vec3(1.0, 0.66, 0.34), warm);
	ALBEDO = mix(concrete, vec3(0.02, 0.025, 0.035), window);
	ROUGHNESS = mix(0.85, 0.15, window);
	METALLIC = window * 0.4;
	EMISSION = glow * window * lit * power * (0.5 + 0.9 * hash(cell + 3.0));
}
