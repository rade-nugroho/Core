shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Painted by world/shape.gd, which explains UV and UV2.
uniform sampler2D weave : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grit : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
uniform float power = 1.0;
uniform float wetness = 0.5;
// 0 finished, 1 UV checker, 2 surface direction, 3 roughness. Used by the 3D studio.
uniform int view = 0;
instance uniform vec3 cloth : source_color, instance_index(0) = vec3(1.0);
instance uniform vec3 accent : source_color, instance_index(4) = vec3(1.0);
instance uniform vec3 skin : source_color, instance_index(1) = vec3(1.0);

varying vec3 at;
varying vec3 up;

void vertex() {
	at = VERTEX;
	up = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float metal = floor(UV2.x * 0.5);
	float rough = UV2.x - metal * 2.0;
	float dye = floor(UV2.y / 16.0);
	float glow = UV2.y - dye * 16.0 - 0.5;
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	bool fabric = abs(dye - 1.0) < 0.5 || abs(dye - 4.0) < 0.5;
	bool hair = dye > 4.5;
	bool flesh = abs(dye - 3.0) < 0.5;
	paint *= flesh ? skin : (abs(dye - 1.0) < 0.5 ? cloth : (abs(dye - 2.0) < 0.5 ? accent : vec3(1.0)));
	float grime = texture(wear, UV * 0.9).r * 0.55 + texture(wear, UV * 5.3).r * 0.45;
	float soaked = wetness * clamp(up.y * 0.7 + 0.45, 0.0, 1.0) * smoothstep(0.35, 0.65, texture(wear, UV * vec2(1.7, 0.5)).r);
	if (flesh) {
		grime = 0.45 + 0.1 * grime;
	}
	ALBEDO = paint * (0.68 + 0.64 * grime) * (1.0 - 0.3 * soaked);
	ROUGHNESS = clamp(rough * (0.8 + 0.4 * grime) * (1.0 - 0.6 * soaked), 0.04, 1.0);
	METALLIC = metal / 20.0;
	SPECULAR = 0.5;
	if (hair) {
		float strand = texture(wear, UV * vec2(9.0, 0.35)).r * 0.6 + texture(wear, UV * vec2(31.0, 0.8)).r * 0.4;
		ALBEDO = paint * (0.25 + 1.6 * smoothstep(0.3, 0.75, strand));
	}
	NORMAL_MAP = hair ? texture(grit, UV * vec2(16.0, 0.5)).rgb : fabric ? texture(weave, UV * 60.0).rgb : texture(grit, UV * (flesh ? 22.0 : 3.0)).rgb;
	NORMAL_MAP_DEPTH = hair ? 1.3 : fabric ? 0.9 : (flesh ? 0.25 : mix(0.45, 0.15, METALLIC) * (1.0 - 0.7 * soaked));
	EMISSION = paint * max(glow, 0.0) * power;
	if (view > 0) {
		vec3 shown = vec3(ROUGHNESS);
		if (view == 1) {
			vec2 square = floor(UV * 20.0);
			vec2 big = fract(UV * 2.5);
			shown = mix(vec3(0.05), vec3(0.75), mod(square.x + square.y, 2.0)) * vec3(0.35 + 0.65 * big.x, 0.35 + 0.65 * big.y, 0.6);
		} else if (view == 2) {
			vec3 bump = NORMAL_MAP * 2.0 - 1.0;
			bump.xy *= NORMAL_MAP_DEPTH;
			shown = pow(normalize(vec3(bump.xy, 1.0)) * 0.5 + 0.5, vec3(2.2));
		}
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
		METALLIC = 0.0;
		EMISSION = shown * 0.6;
	}
}
