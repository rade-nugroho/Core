shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://world/facade.gdshaderinc"

// Facades with recessed windows. Each lit window shows a room with depth, traced in the shader.
// 1.0 when the district has power, 0.0 after a blackout.
uniform float power = 1.0;
instance uniform float seed = 0.0;
instance uniform vec3 tint : source_color = vec3(0.3, 0.6, 0.9);

varying vec3 world_at;
varying vec3 world_normal;

float hash(vec2 p) {
	return wall_hash(p, seed);
}

// Value noise with one cell per unit, from a texture that repeats every 64 units.
uniform sampler2D cloud : repeat_enable, filter_linear_mipmap;

float noise(vec2 p) {
	return texture(cloud, p / 64.0).r;
}

float inside(vec2 p, vec2 low, vec2 high, vec2 soft) {
	vec2 a = smoothstep(low - soft, low + soft, p) * (1.0 - smoothstep(high - soft, high + soft, p));
	return a.x * a.y;
}

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	// Towers are never turned, so the wall's own axes serve as its tangent space.
	TANGENT = abs(NORMAL.x) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	BINORMAL = abs(NORMAL.y) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
}

// The color of the room behind the glass. `from` is measured from the lower left corner of the room.
vec3 room(vec2 from, vec3 ray, vec2 size, float depth, vec2 cell, float shop) {
	vec3 far = vec3(ray.x > 0.0 ? size.x : 0.0, ray.y > 0.0 ? size.y : 0.0, depth);
	vec3 reach = (far - vec3(from, 0.0)) / (ray + vec3(0.00001));
	float t = min(reach.x, min(reach.y, reach.z));
	vec3 hit = vec3(from, 0.0) + ray * t;
	float shade = 0.55;
	if (t == reach.z) {
		float shelf = step(hash(cell + vec2(floor(hit.x * 3.0), floor(hit.y * 3.0)) + 40.0), 0.55) * step(0.25, fract(hit.y * 3.0));
		float cupboard = step(hit.y, 0.7 + 1.1 * hash(cell + vec2(floor(hit.x * 1.4), 8.0)));
		shade = 0.95 - 0.6 * mix(cupboard, shelf, shop);
	} else if (t == reach.y) {
		shade = ray.y > 0.0 ? 1.0 + 2.5 * step(abs(hit.x - size.x * 0.5), 0.16) * step(abs(hit.z - depth * 0.45), 0.5) : 0.3;
	} else {
		shade = 0.62 + 0.16 * step(0.5, fract(hit.z * 1.3));
	}
	return vec3(shade * (1.1 - 0.5 * hit.z / depth) * (0.6 + 0.4 * hit.y / size.y));
}

void fragment() {
	bool flank = abs(world_normal.x) > 0.5;
	vec2 wall = flank ? world_at.zy : world_at.xy;
	vec3 look = normalize(world_at - CAMERA_POSITION_WORLD);
	vec3 ray = vec3(flank ? look.z : look.x, look.y, max(-dot(look, world_normal), 0.03));
	float side = step(abs(world_normal.y), 0.5);
	float shop = step(wall.y, 3.3) * side;
	vec2 size = window_size(shop);
	vec2 grid = wall / size;
	vec2 soft = fwidth(wall) / size * 0.75;
	vec2 cell = floor(grid);
	vec2 at = fract(grid);
	vec2 low;
	vec2 high;
	window_frame(cell, shop, seed, low, high);
	float opening = inside(at, low, high, soft) * side;
	float shutter = shuttered(cell, shop, seed);
	// Look past the wall surface to the glass, set back into the facade.
	vec2 deep = at + ray.xy / ray.z * mix(0.2, 0.12, shop) * (1.0 - 0.7 * shutter) / size;
	float pane = inside(deep, low + 0.02, high - 0.01, soft);
	float split = mix(0.5, 0.3333, shop);
	vec2 mullion = abs(fract((deep.x - low.x) / (high.x - low.x) / split + 0.5) - 0.5) * split * (high.x - low.x) * size.xx;
	float bars = (1.0 - smoothstep(0.025, 0.025 + soft.x * size.x * 1.5, mullion.x)) * pane * (1.0 - shutter);
	float glass = opening * pane * (1.0 - bars) * (1.0 - shutter);
	float frame = opening * clamp(bars + pane * shutter, 0.0, 1.0);
	float reveal = opening * (1.0 - pane);
	float surround = inside(at, low - vec2(0.05, 0.03), high + vec2(0.05, 0.025), soft) * side * (1.0 - opening);

	// Three kinds of wall: cast panels, brick, and tile.
	float style = floor(fract(seed * 0.37) * 3.0);
	vec3 base = wall_paint(seed);
	float near = 1.0 - smoothstep(0.01, 0.06, max(soft.x * size.x, soft.y * size.y));
	float joint = 0.0;
	vec2 slope = vec2(0.0);
	if (style < 0.5) {
		vec2 panel = fract(wall / vec2(3.1, 2.9) + vec2(0.0, 0.07));
		joint = max(step(panel.x, 0.01), step(panel.y, 0.01));
		slope = (smoothstep(0.03, 0.0, panel) - smoothstep(0.97, 1.0, panel)) * 0.8;
	} else {
		vec2 unit = style < 1.5 ? vec2(0.26, 0.085) : vec2(0.3, 0.3);
		vec2 course = wall / unit;
		course.x += style < 1.5 ? 0.5 * mod(floor(course.y), 2.0) : 0.0;
		vec2 gap = fract(course);
		joint = max(step(gap.x, 0.05), step(gap.y, style < 1.5 ? 0.13 : 0.05)) * near;
		slope = (smoothstep(0.16, 0.0, gap) - smoothstep(0.84, 1.0, gap)) * 0.7 * near;
		base *= 1.0 + (hash(floor(course)) - 0.5) * 0.35 * near;
	}
	float streak = smoothstep(0.35, 0.85, noise(vec2(wall.x * 2.6, wall.y * 0.16)) * 0.7 + noise(wall * 1.3) * 0.3);
	float foot = (1.0 - smoothstep(0.0, 1.6, world_at.y)) * (0.5 + 0.5 * noise(wall * 2.0));
	vec3 skin = base * (1.0 - 0.42 * streak) * (1.0 - 0.5 * foot) * (1.0 - 0.4 * joint) * (0.88 + 0.24 * noise(wall * 9.0));
	if (side < 0.5) {
		skin = vec3(0.055, 0.058, 0.064) * (0.7 + 0.6 * noise(world_at.xz * 1.7));
	}
	skin = mix(skin, base * 1.25, surround * 0.8);
	skin = mix(skin, base * 0.45, reveal);

	float curtain = step(mix(low.y, high.y, 0.25 + 1.3 * hash(cell + 5.0)), deep.y) * (1.0 - shop);
	vec3 lamp = window_lamp(cell, shop, seed, tint);
	vec3 view = vec3(0.0);
	if (glass * (lamp.r + lamp.b) > 0.01) {
		view = room(deep * size, ray, size, mix(3.0, 5.0, shop), cell, shop);
	}
	vec3 folds = vec3(0.32 + 0.1 * sin(deep.x * size.x * 60.0));
	float slats = 0.55 + 0.45 * smoothstep(0.1, 0.5, fract(wall.y * 9.0));

	ALBEDO = mix(skin, vec3(0.012, 0.015, 0.02), glass);
	ALBEDO = mix(ALBEDO, vec3(0.1, 0.11, 0.125) * slats, frame);
	ROUGHNESS = mix(mix(0.78, 0.5, streak), 0.06, glass);
	ROUGHNESS = mix(ROUGHNESS, 0.45, frame);
	METALLIC = 0.5 * frame;
	SPECULAR = mix(0.4, 0.8, glass);
	EMISSION = lamp * mix(view, folds, curtain) * glass * power * mix(1.15, 1.35, shop);
	slope += (vec2(noise(wall * 23.0), noise(wall * 23.0 + 50.0)) - 0.5) * 0.5 * near;
	slope = mix(slope, vec2(0.0, (fract(wall.y * 9.0) - 0.5) * 1.1 * shutter), opening);
	NORMAL_MAP = normalize(vec3(-slope.x, slope.y, 1.0)) * 0.5 + 0.5;
}
