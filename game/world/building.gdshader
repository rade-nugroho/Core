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
	float side = step(abs(world_normal.y), 0.5);
	float shop = step(wall.y, 3.3) * side;
	vec2 grid = wall / mix(vec2(1.55, 2.9), vec2(3.4, 3.3), shop);
	vec2 cell = floor(grid);
	vec2 inside = fract(grid);
	float kind = hash(vec2(cell.x, 77.0));
	vec2 low = mix(vec2(0.24 + 0.1 * kind, 0.34), vec2(0.07, 0.08), shop);
	vec2 high = mix(vec2(0.78, 0.76), vec2(0.93, 0.72), shop);
	float opening = step(low.x, inside.x) * step(inside.x, high.x) * step(low.y, inside.y) * step(inside.y, high.y) * side;
	float frame = step(low.x - 0.05, inside.x) * step(inside.x, high.x + 0.05) * step(low.y - 0.035, inside.y) * step(inside.y, high.y + 0.03) * side - opening;
	float bars = step(abs(fract(inside.x * 2.0) - 0.5), 0.03) * opening;
	float shutter = shop * step(0.45, hash(cell + 21.0));
	float slats = 0.7 + 0.3 * step(0.5, fract(wall.y * 7.0));
	float blind = step(mix(low.y, high.y, hash(cell + 5.0)), inside.y);
	float lit = step(mix(0.72, 0.5, shop), hash(cell)) * (1.0 - shutter);
	float warm = step(0.42, hash(cell + 9.0));
	float stain = smoothstep(0.35, 1.0, hash(vec2(floor(wall.x * 3.0), floor(wall.y * 0.25))));
	float ledge = side * step(0.93, fract(wall.y / 2.9)) * (1.0 - shop);
	float pipe = side * step(abs(fract(wall.x / 6.2) - 0.5), 0.012);
	vec3 concrete = mix(vec3(0.15, 0.16, 0.18), vec3(0.2, 0.165, 0.145), step(0.6, fract(seed * 0.37))) * (1.0 - 0.3 * stain);
	concrete *= 1.0 + 0.35 * ledge - 0.5 * pipe;
	vec3 glass = vec3(0.025, 0.03, 0.042);
	vec3 metal = vec3(0.11, 0.12, 0.135) * slats;
	float open_glass = opening * (1.0 - shutter) * (1.0 - bars);
	vec3 glow = mix(tint, vec3(1.0, 0.62, 0.3), warm) * (0.35 + 0.9 * hash(cell + 3.0));
	glow *= mix(1.0, 0.35, blind) * mix(1.0, 0.75 + 0.5 * inside.y, shop);
	ALBEDO = mix(concrete, glass, open_glass);
	ALBEDO = mix(ALBEDO, metal, clamp(frame + bars + opening * shutter, 0.0, 1.0));
	ROUGHNESS = mix(0.82, 0.12, open_glass);
	METALLIC = 0.35 * open_glass + 0.5 * clamp(frame + opening * shutter, 0.0, 1.0);
	EMISSION = glow * open_glass * lit * power;
}
