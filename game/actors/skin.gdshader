shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://actors/inspect.gdshaderinc"

// COLOR tints the skin, and its alpha marks where a beard grows. UV2 holds the scalp and the oily areas.
uniform sampler2D grit : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
instance uniform vec3 skin : source_color, instance_index(1) = vec3(0.7, 0.5, 0.4);
instance uniform vec3 hair : source_color, instance_index(2) = vec3(0.05, 0.035, 0.03);
instance uniform float beard : instance_index(5) = 0.0;
instance uniform float bald : instance_index(6) = 0.0;

void fragment() {
	float patches = texture(wear, UV * 9.0).r;
	float fine = texture(wear, UV * 70.0).r;
	float grain = texture(wear, UV * 190.0).r;
	float spots = texture(wear, UV * 31.0 + 0.37).r;
	vec3 tone = skin * COLOR.rgb;
	tone *= mix(vec3(1.0), vec3(1.04, 0.9, 0.86), smoothstep(0.4, 0.7, patches) * 0.55);
	tone *= 0.93 + 0.14 * fine;
	float stubble = smoothstep(0.38, 0.6, grain * 0.75 + spots * 0.25) * COLOR.a * beard;
	float cropped = UV2.x * (1.0 - bald);
	tone = mix(tone, hair, clamp(stubble * 0.5 + COLOR.a * beard * 0.24 + cropped * 0.94, 0.0, 1.0));
	ALBEDO = tone;
	ROUGHNESS = clamp(0.56 - 0.17 * UV2.y + 0.16 * (fine - 0.5) + 0.3 * cropped, 0.2, 1.0);
	SPECULAR = 0.42 * (1.0 - 0.7 * cropped);
	NORMAL_MAP = texture(grit, UV * 26.0).rgb;
	NORMAL_MAP_DEPTH = 0.34;
	SSS_STRENGTH = 0.32 * (1.0 - cropped);
	if (view > 0) {
		EMISSION = inspect(UV, normalize(vec3((NORMAL_MAP.xy * 2.0 - 1.0) * NORMAL_MAP_DEPTH, 1.0)), ROUGHNESS) * 0.6;
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		SSS_STRENGTH = 0.0;
	}
}
