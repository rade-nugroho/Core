// The studio's views, shared by every character shader. 0 is the finished look.
// 1 UV checker, 2 normal map, 3 roughness.
uniform int view = 0;

vec3 inspect(vec2 uv, vec3 bump, float rough) {
	if (view == 1) {
		vec2 square = floor(uv * 20.0);
		vec2 big = fract(uv * 2.5);
		return mix(vec3(0.05), vec3(0.75), mod(square.x + square.y, 2.0)) * vec3(0.35 + 0.65 * big.x, 0.35 + 0.65 * big.y, 0.6);
	}
	return view == 2 ? pow(bump * 0.5 + 0.5, vec3(2.2)) : vec3(rough);
}
