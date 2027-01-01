shader_type spatial;

varying vec3 world_at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x), mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

const float PITCH = 36.0;

void fragment() {
	vec2 p = world_at.xz;
	vec2 local = mod(p + PITCH * 0.5, PITCH) - PITCH * 0.5;
	vec2 reach = abs(local);
	float far = max(reach.x, reach.y);
	float paved = step(far, 14.6);
	float curb = step(14.45, far) * step(far, 14.75);
	vec2 tile = fract(p / 0.9);
	float joint = paved * max(step(tile.x, 0.035), step(tile.y, 0.035));
	float across = min(PITCH * 0.5 - reach.x, PITCH * 0.5 - reach.y);
	float along = reach.x > reach.y ? p.y : p.x;
	float junction = step(14.6, reach.x) * step(14.6, reach.y);
	float dash = step(across, 0.07) * step(0.45, fract(along / 3.2)) * (1.0 - junction);
	float zebra = step(12.6, min(reach.x, reach.y)) * step(min(reach.x, reach.y), 14.4) * (1.0 - paved) * step(0.5, fract((reach.x > reach.y ? p.x : p.y) / 1.1));
	float paint = clamp(dash + zebra, 0.0, 1.0) * step(0.25, noise(p * 3.1));
	float wet = smoothstep(0.42, 0.62, noise(p * 0.22) * 0.65 + noise(p * 0.9) * 0.35) * (1.0 - 0.45 * paved);
	float grain = 0.86 + 0.14 * hash(floor(p * 26.0));
	vec3 dry = mix(vec3(0.085, 0.09, 0.1), vec3(0.165, 0.17, 0.18), paved);
	dry = mix(dry, vec3(0.24, 0.245, 0.25), curb);
	dry = mix(dry, vec3(0.42, 0.42, 0.38), paint);
	dry *= 1.0 - 0.45 * joint;
	ALBEDO = mix(dry, dry * 0.4, wet) * grain;
	ROUGHNESS = mix(0.74, 0.05, wet);
	METALLIC = wet * 0.25;
	SPECULAR = 0.6;
}
