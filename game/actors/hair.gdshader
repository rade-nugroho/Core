shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://actors/inspect.gdshaderinc"

// Each card holds a lock of strands. UV.x runs across it, UV.y from root to tip, and UV2.x differs for each card.
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
uniform float solid = 0.0;
instance uniform vec3 hair : source_color, instance_index(2) = vec3(0.05, 0.035, 0.03);

void fragment() {
	float strand = texture(wear, vec2(UV.x * 0.33 + UV2.x * 7.0, UV.y * 0.035 + UV2.x * 3.0)).r;
	float thin = texture(wear, vec2(UV.x * 0.9 + UV2.x * 5.0, UV.y * 0.05)).r;
	float edge = smoothstep(0.0, 0.2, UV.x) * smoothstep(1.0, 0.8, UV.x);
	float cover = mix(smoothstep(0.36, 0.5, strand * 0.65 + thin * 0.35 + 0.12 - 0.16 * UV.y) * edge, 1.0, solid);
	ALPHA = cover;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	ALBEDO = hair * (0.5 + 1.3 * thin) * mix(0.55, 1.25, smoothstep(0.0, 0.5, UV.y)) * (0.8 + 0.4 * UV2.x);
	ROUGHNESS = 0.5 + 0.2 * thin;
	SPECULAR = 0.18;
	ANISOTROPY = 0.75;
	ANISOTROPY_FLOW = vec2(0.0, 1.0);
	BACKLIGHT = hair * 0.5;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	if (view > 0) {
		EMISSION = inspect(UV * 0.1, vec3(0.0, 0.0, 1.0), ROUGHNESS) * 0.6;
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
	}
}
