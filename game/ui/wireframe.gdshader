shader_type spatial;
render_mode unshaded, wireframe, shadows_disabled, fog_disabled;

void vertex() {
	VERTEX += NORMAL * 0.0012;
}

void fragment() {
	ALBEDO = vec3(0.25, 0.95, 1.0);
}
