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

void fragment() {
	vec2 p = world_at.xz;
	float wet = smoothstep(0.42, 0.62, noise(p * 0.22) * 0.65 + noise(p * 0.9) * 0.35);
	float grain = 0.85 + 0.15 * hash(floor(p * 22.0));
	ALBEDO = mix(vec3(0.075, 0.08, 0.09), vec3(0.028, 0.032, 0.04), wet) * grain;
	ROUGHNESS = mix(0.72, 0.06, wet);
	METALLIC = wet * 0.25;
	SPECULAR = 0.6;
}
