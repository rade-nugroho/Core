shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://actors/inspect.gdshaderinc"

// UV and UV2.x hold the point's place on the sewn garment, so fabric is projected from three sides and never smears.
// UV2.y is the fabric, plus 16 when it keeps its own color. COLOR.a is low inside folds.
uniform sampler2DArray fabrics : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
uniform float wetness = 0.5;
instance uniform vec3 cloth : source_color, instance_index(0) = vec3(1.0);

// Cotton, denim, wool, knit, nylon, leather, rubber, metal.
const float SIZE[8] = {0.09, 0.075, 0.16, 0.13, 0.1, 0.1, 0.12, 0.2};
const float RELIEF[8] = {0.00022, 0.0003, 0.0005, 0.0011, 0.00016, 0.00042, 0.0002, 0.00008};
const float FUZZ[8] = {0.25, 0.1, 0.55, 0.5, 0.0, 0.0, 0.0, 0.0};

vec3 look(vec3 p, vec3 w, float id) {
	p /= SIZE[int(id)];
	return texture(fabrics, vec3(p.zy, id)).rgb * w.x + texture(fabrics, vec3(p.xz, id)).rgb * w.y + texture(fabrics, vec3(p.xy, id)).rgb * w.z;
}

void fragment() {
	float raw = floor(UV2.y);
	float id = mod(raw, 16.0);
	vec3 p = vec3(UV, UV2.x);
	vec3 px = dFdx(p);
	vec3 py = dFdy(p);
	vec3 w = pow(abs(normalize(cross(px, py) + vec3(1e-9))), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 here = look(p, w, id);
	vec3 side = NORMAL;

	// Turn the height of the weave into a bent normal.
	float near = 1.0 - smoothstep(0.0012, 0.005, max(length(px), length(py)));
	vec3 bent = side;
	if (near > 0.01) {
		float dx = look(p + px, w, id).r - here.r;
		float dy = look(p + py, w, id).r - here.r;
		vec3 a = dFdx(VERTEX);
		vec3 b = dFdy(VERTEX);
		vec3 r1 = cross(b, side);
		vec3 r2 = cross(side, a);
		float area = dot(a, r1);
		bent = normalize(abs(area) * side - sign(area) * (dx * r1 + dy * r2) * RELIEF[int(id)] * near);
	}
	NORMAL = bent;

	float grime = texture(wear, p.xy * 1.3 + p.z).r * 0.6 + texture(wear, p.zy * 4.0).r * 0.4;
	float fold = COLOR.a;
	vec3 color = COLOR.rgb * (raw < 15.5 ? cloth : vec3(1.0));
	color *= here.g * 2.1 * (0.82 + 0.36 * grime);
	color *= mix(0.42, 1.12, smoothstep(0.1, 0.75, fold));
	// Denim and leather fade where they rub.
	float rubbed = smoothstep(0.58, 0.85, fold + 0.25 * (grime - 0.5)) * (abs(id - 1.0) < 0.5 || abs(id - 5.0) < 0.5 ? 1.0 : 0.25);
	color = mix(color, color * 1.7 + 0.012, rubbed * 0.6);
	vec3 up = (vec4(bent, 0.0) * VIEW_MATRIX).xyz;
	float soaked = wetness * smoothstep(0.1, 0.9, up.y) * smoothstep(0.3, 0.6, grime + 0.15);
	ALBEDO = color * (1.0 - 0.35 * soaked);
	ROUGHNESS = clamp(here.b * (1.0 - 0.45 * soaked) - 0.1 * rubbed, 0.08, 1.0);
	METALLIC = id > 6.5 ? 0.85 : 0.0;
	SPECULAR = id > 3.5 && id < 5.5 ? 0.5 : 0.3;
	AO = mix(0.45, 1.0, smoothstep(0.05, 0.5, fold));
	AO_LIGHT_AFFECT = 0.35;
	RIM = FUZZ[int(id)];
	RIM_TINT = 0.7;
	if (view > 0) {
		EMISSION = inspect(p.xy + p.z, normalize(vec3(bent.xy - side.xy, 0.3)), ROUGHNESS) * 0.6;
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		RIM = 0.0;
	}
}
