shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://world/facade.gdshaderinc"

// Two texels for each building: (x, z, half width, half depth) and (bottom, top, seed, hue).
// One row for each block.
uniform sampler2D buildings : filter_nearest;
uniform float traced = 1.0;
uniform float power = 1.0;

varying vec3 world_at;

const float PITCH = 36.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Value noise with one cell per unit, from a texture that repeats every 64 units.
uniform sampler2D cloud : repeat_enable, filter_linear_mipmap;

float noise(vec2 p) {
	return texture(cloud, p / 64.0).r;
}

// Slope of the rings that raindrops leave in standing water.
vec2 ripples(vec2 p, float time) {
	vec2 slope = vec2(0.0);
	for (int layer = 0; layer < 3; layer++) {
		vec2 q = p * (1.7 + float(layer) * 0.6) + float(layer) * 7.3;
		vec2 cell = floor(q);
		float beat = time * 1.3 + hash(cell + float(layer) * 31.0) * 9.0;
		vec2 drop = vec2(hash(cell + floor(beat) * 3.1), hash(cell + floor(beat) * 5.7 + 11.0)) * 0.5 + 0.25;
		vec2 away = fract(q) - drop;
		float reach = length(away);
		float age = fract(beat);
		float ring = sin((reach - age * 0.42) * 55.0) * smoothstep(0.07, 0.0, abs(reach - age * 0.42)) * (1.0 - age) * smoothstep(0.5, 0.36, reach);
		slope += away / max(reach, 0.01) * ring;
	}
	return slope;
}

vec3 hue_color(float hue) {
	vec3 k = clamp(abs(fract(hue + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return pow(mix(vec3(1.0), k, 0.5), vec3(2.2));
}

// Light from the building that a reflected ray hits. Alpha is 0 when it reaches the sky.
// Walks the ray block by block and tests the few buildings in each.
vec4 trace(vec3 from, vec3 ray) {
	vec3 inverse = 1.0 / (ray + vec3(0.00001));
	vec2 grid = from.xz / PITCH + 2.5;
	vec2 cell = floor(grid);
	vec2 way = sign(ray.xz);
	vec2 stride = abs(PITCH * inverse.xz);
	vec2 next = (cell + max(way, vec2(0.0)) - grid) * PITCH * inverse.xz;
	for (int hop = 0; hop < 7; hop++) {
		float best = 1e6;
		vec4 found = vec4(0.0);
		vec3 side = vec3(0.0);
		if (cell.x >= 0.0 && cell.y >= 0.0 && cell.x < 5.0 && cell.y < 5.0) {
			int row = int(cell.y) * 5 + int(cell.x);
			for (int i = 0; i < 8; i++) {
				vec4 plan = texelFetch(buildings, ivec2(i * 2, row), 0);
				if (plan.z <= 0.0) {
					break;
				}
				vec4 rise = texelFetch(buildings, ivec2(i * 2 + 1, row), 0);
				vec3 half_size = vec3(plan.z, (rise.y - rise.x) * 0.5, plan.w);
				vec3 middle = (vec3(plan.x, (rise.x + rise.y) * 0.5, plan.y) - from) * inverse;
				vec3 thick = abs(inverse) * half_size;
				vec3 near = middle - thick;
				vec3 far = middle + thick;
				float enter = max(near.x, max(near.y, near.z));
				if (enter > 0.0 && enter < min(far.x, min(far.y, far.z)) && enter < best) {
					best = enter;
					found = rise;
					side = step(near.yzx, near.xyz) * step(near.zxy, near.xyz);
				}
			}
		}
		if (best < 1e5) {
			vec3 hit = from + ray * best;
			vec2 wall = side.x > 0.5 ? hit.zy : hit.xy;
			float shop = step(wall.y, 3.3);
			vec2 at = wall / window_size(shop);
			vec2 pane = floor(at);
			vec2 low;
			vec2 high;
			window_frame(pane, shop, found.z, low, high);
			vec2 within = step(low, fract(at)) * step(fract(at), high);
			float glass = within.x * within.y * (1.0 - shuttered(pane, shop, found.z));
			vec3 seen = wall_paint(found.z) * vec3(0.1, 0.125, 0.17) * (1.0 - 0.9 * glass);
			seen += window_lamp(pane, shop, found.z, hue_color(found.w)) * glass * power * 0.75;
			return vec4(mix(vec3(0.014, 0.02, 0.032), seen, exp(-best * 0.016)), 1.0);
		}
		if (next.x < next.y) {
			next.x += stride.x;
			cell.x += way.x;
		} else {
			next.y += stride.y;
			cell.y += way.y;
		}
		if (from.y + ray.y * min(next.x, next.y) > 60.0) {
			break;
		}
	}
	return vec4(0.0);
}

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_at.xz;
	float blur = max(fwidth(p.x), fwidth(p.y));
	float near = 1.0 - smoothstep(0.02, 0.09, blur);
	vec2 local = mod(p + PITCH * 0.5, PITCH) - PITCH * 0.5;
	vec2 reach = abs(local);
	float far = max(reach.x, reach.y);
	float paved = 1.0 - smoothstep(14.6 - blur, 14.6 + blur, far);
	float curb = smoothstep(14.42 - blur, 14.42 + blur, far) * (1.0 - smoothstep(14.72 - blur, 14.72 + blur, far));
	float gutter = smoothstep(14.7, 14.76, far) * (1.0 - smoothstep(14.8, 15.3, far));
	vec2 slab = p / 0.9;
	vec2 tile = fract(slab);
	float gap = 0.03 + blur;
	float joint = paved * clamp(max(1.0 - smoothstep(0.02, gap, min(tile.x, 1.0 - tile.x)), 1.0 - smoothstep(0.02, gap, min(tile.y, 1.0 - tile.y))), 0.0, 1.0) * (1.0 - smoothstep(0.04, 0.16, blur));
	float across = min(PITCH * 0.5 - reach.x, PITCH * 0.5 - reach.y);
	bool upright = reach.x > reach.y;
	float along = upright ? p.y : p.x;
	float edge = min(reach.x, reach.y);
	float junction = step(14.6, edge);
	float dash = (1.0 - smoothstep(0.06, 0.06 + blur, across)) * step(0.45, fract(along / 3.2)) * step(edge, 11.2);
	float zebra = step(11.9, edge) * step(edge, 14.1) * step(14.95, far) * step(0.5, fract((upright ? p.x : p.y) / 1.1 + 0.1));
	float stop = step(11.15, edge) * step(edge, 11.5) * step(14.95, far);
	float worn = smoothstep(0.2, 0.5, noise(p * 5.0) * 0.5 + noise(p * 17.0) * 0.5);
	float paint = clamp(dash + zebra + stop, 0.0, 1.0) * (1.0 - paved) * (0.3 + 0.7 * worn);

	float coarse = noise(p * 0.22) * 0.65 + noise(p * 0.9) * 0.35;
	float wet = smoothstep(0.44, 0.6, coarse + 0.16 * gutter - 0.1 * paved - 0.05 * paint);
	float grain = mix(0.5, noise(p * 60.0) * 0.5 + noise(p * 140.0) * 0.5, near);
	vec2 patch_cell = floor(p / vec2(4.3, 3.1));
	float repaired = step(0.8, hash(patch_cell)) * (1.0 - paved);
	float crack = (1.0 - smoothstep(0.0, 0.02 + blur, abs(noise(p * 0.75 + noise(p * 2.0) * 0.6) - 0.5))) * (1.0 - paved) * step(0.45, noise(p * 0.13)) * near;

	vec3 dry = mix(vec3(0.062, 0.066, 0.074) * (1.0 - 0.3 * repaired), vec3(0.15, 0.153, 0.16) * (0.82 + 0.36 * hash(floor(slab))), paved);
	dry = mix(dry, vec3(0.23, 0.235, 0.24), curb);
	dry = mix(dry, vec3(0.44, 0.44, 0.4), paint);
	dry *= (1.0 - 0.55 * joint) * (1.0 - 0.5 * crack) * (0.7 + 0.6 * grain) * (0.8 + 0.4 * noise(p * 0.5));

	// One manhole in each stretch of street.
	vec2 stretch = vec2(upright ? round(p.x / PITCH - 0.5) * PITCH + PITCH * 0.5 : round(p.x / PITCH) * PITCH + 5.0, upright ? round(p.y / PITCH) * PITCH - 4.0 : round(p.y / PITCH - 0.5) * PITCH + PITCH * 0.5);
	float cover = length(p - stretch - vec2(1.4, 1.1));
	float lid = 1.0 - smoothstep(0.42, 0.42 + blur, cover);
	float rim = lid * smoothstep(0.35, 0.37, cover) + lid * step(0.5, fract((p.x + p.y) * 9.0)) * 0.5;
	dry = mix(dry, vec3(0.1, 0.098, 0.095) * (0.5 + rim), lid);

	ALBEDO = mix(dry, dry * 0.42, wet);
	ROUGHNESS = mix(mix(0.62, 0.4, grain * 0.5), 0.035, wet);
	ROUGHNESS = mix(ROUGHNESS, 0.38, lid * (1.0 - wet));
	METALLIC = lid * 0.6;
	SPECULAR = 0.55;
	vec2 slope = vec2(noise(p * 60.0 + 3.0) - 0.5, noise(p * 60.0 + 29.0) - 0.5) * 0.35 * (1.0 - wet) * near;
	float calm = wet * (1.0 - smoothstep(0.01, 0.05, blur));
	if (calm > 0.01) {
		slope += ripples(p, TIME) * 0.16 * calm;
	}
	slope += vec2(noise(p * 1.7 + TIME * 0.4) - 0.5, noise(p * 1.7 - TIME * 0.3) - 0.5) * 0.012 * wet;
	vec3 facing = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(facing, 0.0)).xyz);
	if (traced > 0.5 && wet > 0.45) {
		vec3 ray = reflect(normalize(world_at - CAMERA_POSITION_WORLD), normalize(mix(vec3(0.0, 1.0, 0.0), facing, 0.6)));
		ray.y = max(ray.y, 0.002);
		vec4 seen = trace(world_at, ray);
		// Replaces the sky reflection. Screen-space reflections still draw on top where they have data.
		RADIANCE = vec4(seen.rgb * 2.0, seen.a * smoothstep(0.45, 0.95, wet));
	}
}
