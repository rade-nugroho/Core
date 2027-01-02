shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float wound = 0.0;
uniform float glitch = 0.0;
uniform float trance = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float band = step(0.9, hash(vec2(floor(uv.y * 42.0), floor(TIME * 14.0))));
	uv.x += band * glitch * 0.035 * (hash(vec2(floor(TIME * 14.0), 2.0)) - 0.5) * 2.0;
	vec2 away = uv - 0.5;
	float split = 0.0012 + glitch * 0.006 + trance * 0.004;
	vec3 color = vec3(texture(screen, uv + away * split).r, texture(screen, uv).g, texture(screen, uv - away * split).b);
	float edge = smoothstep(0.32, 0.86, length(away * vec2(1.15, 1.0)));
	color = mix(color, vec3(dot(color, vec3(0.3, 0.59, 0.11))), clamp(wound * 0.6 + trance * 0.75, 0.0, 1.0));
	color = mix(color, vec3(0.22, 0.01, 0.01), edge * wound * 0.85);
	color = mix(color, color * vec3(1.15, 1.18, 1.3), trance);
	color *= 1.0 - edge * 0.42;
	color += (hash(uv * 900.0 + TIME) - 0.5) * 0.022;
	COLOR = vec4(color, 1.0);
}
