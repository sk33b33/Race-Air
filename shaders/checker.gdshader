shader_type spatial;
render_mode unshaded, cull_disabled;

void fragment() {
	vec2 c = floor(UV * vec2(18.0, 2.0));
	float k = mod(c.x + c.y, 2.0);
	ALBEDO = vec3(k * 1.6 + 0.05);
}
