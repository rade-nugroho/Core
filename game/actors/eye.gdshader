shader_type spatial;
render_mode specular_schlick_ggx;

#include "res://actors/inspect.gdshaderinc"

// UV is the eyeball seen from the front, and UV2.x points forward. The iris is set back under the cornea.
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
instance uniform vec3 iris : source_color, instance_index(3) = vec3(0.22, 0.12, 0.06);
instance uniform vec2 gaze : instance_index(7) = vec2(0.0);
instance uniform float shine : instance_index(8) = 0.0;

varying vec3 inward;

void vertex() {
	inward = normalize((inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz - VERTEX);
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	vec2 from = at - gaze * 0.35 + vec2(-inward.x, -inward.y) * 0.05;
	float reach = UV2.x > 0.0 ? length(from) : 2.0;
	float angle = atan(from.y, from.x);
	float fibers = texture(wear, vec2(angle * 2.2, reach * 0.5)).r;
	float ring = smoothstep(0.5, 0.44, reach);
	float pupil = smoothstep(0.19, 0.165, reach);
	vec3 color = iris * (0.45 + 1.25 * fibers) * mix(1.0, 1.7, smoothstep(0.45, 0.2, reach)) * smoothstep(0.52, 0.4, reach);
	float veins = smoothstep(0.62, 0.75, texture(wear, at * 1.3).r) * smoothstep(0.55, 0.95, length(at));
	vec3 white = mix(vec3(0.66, 0.61, 0.58), vec3(0.5, 0.25, 0.21), veins * 0.5 + 0.45 * smoothstep(0.65, 1.0, abs(at.x)));
	color = mix(white, color, ring) * (1.0 - pupil);
	// The upper lid shades the eye.
	color *= mix(0.3, 1.0, smoothstep(0.62, 0.05, at.y)) * mix(0.55, 1.0, smoothstep(-0.55, -0.2, at.y));
	ALBEDO = color;
	ROUGHNESS = 0.07;
	SPECULAR = 0.6;
	EMISSION = iris * ring * shine;
	if (view > 0) {
		EMISSION = inspect(UV, vec3(0.0, 0.0, 1.0), ROUGHNESS) * 0.6;
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
	}
}
