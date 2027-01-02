shader_type spatial;
render_mode cull_back, shadows_disabled, depth_draw_always;

// Warden is a picture painted by the implant, so he shows scan lines and no weight.
instance uniform vec3 cloth : source_color, instance_index(0) = vec3(1.0);
instance uniform vec3 accent : source_color, instance_index(4) = vec3(1.0);

varying vec3 world_at;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float slip = step(0.985, fract(sin(floor(TIME * 9.0) * 12.9) * 4375.5)) * step(0.5, fract(world_at.y * 3.0 + TIME));
	VERTEX.x += slip * 0.05;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float line = 0.6 + 0.4 * step(0.4, fract(world_at.y * 70.0 - TIME * 1.5));
	ALBEDO = cloth * 0.3;
	ROUGHNESS = 0.9;
	EMISSION = vec3(0.55, 0.68, 1.0) * (0.07 + rim * 1.1 + UV2.x) * line;
	ALPHA = clamp(0.28 + rim * 0.5 + UV2.x, 0.0, 1.0) * line;
}
