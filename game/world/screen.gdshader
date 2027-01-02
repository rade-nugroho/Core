shader_type spatial;
render_mode unshaded;

// A running display: street billboards, terminals, and vending machines.
uniform float power = 1.0;
instance uniform vec3 tint : source_color = vec3(0.4, 0.8, 1.0);
instance uniform float mode = 0.0;
instance uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233)) + seed) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	float tear = step(0.985, hash(vec2(floor(TIME * 7.0), 1.0))) * step(0.5, fract(uv.y * 3.0 + TIME));
	uv.x = fract(uv.x + tear * 0.06);
	float ink = 0.0;
	if (mode < 0.5) {
		float wave = sin(uv.x * 7.0 + TIME * 0.5 + seed) * 0.12 + sin(uv.x * 17.0 - TIME * 0.8) * 0.04;
		ink = 0.1 + 0.5 * smoothstep(0.02, 0.0, abs(uv.y - 0.72 - wave)) + 0.32 * smoothstep(0.0, 0.5, uv.y - 0.62 - wave);
		ink += 0.3 * step(0.93, uv.y) * step(0.3, hash(vec2(floor(uv.x * 60.0 + TIME * 6.0), 3.0)));
	} else {
		float row = floor(uv.y * 11.0 + floor(TIME * 1.5));
		float text = step(uv.x, 0.25 + 0.65 * hash(vec2(row, 5.0))) * step(0.06, uv.x) * step(0.35, fract(uv.y * 11.0)) * step(0.3, hash(vec2(floor(uv.x * 34.0), row)));
		ink = 0.1 + 0.9 * text;
	}
	float grille = 0.75 + 0.25 * sin(uv.y * 420.0);
	vec2 edge = smoothstep(vec2(0.0), vec2(0.03), UV) * smoothstep(vec2(0.0), vec2(0.03), 1.0 - UV);
	ALBEDO = tint * ink * grille * (0.3 + 0.7 * edge.x * edge.y) * 1.7 * power + vec3(0.008);
}
