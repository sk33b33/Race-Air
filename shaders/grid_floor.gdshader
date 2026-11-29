shader_type spatial;
render_mode unshaded;
// Far-below glowing grid: fine and coarse lines, a slow pulse wave rolling
// outward from the centre, faded into the distance.

group_uniforms grid;
uniform vec3 line_color : source_color = vec3(0.35, 0.1, 0.7);
uniform vec3 pulse_color : source_color = vec3(0.1, 0.8, 1.0);
uniform float cell = 40.0;
uniform vec2 center = vec2(85.0, -50.0);
group_uniforms;

float grid_line(vec2 p, float size) {
	vec2 g = abs(fract(p / size - 0.5) - 0.5) / fwidth(p / size);
	return 1.0 - min(min(g.x, g.y), 1.0);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float fine = grid_line(wp.xz, cell * 0.25) * 0.25;
	float coarse = grid_line(wp.xz, cell);
	float dist = length(wp.xz - center);
	float pulse = smoothstep(18.0, 0.0, abs(fract(dist / 400.0 - TIME * 0.05) * 400.0 - 200.0));
	float fade = 1.0 - smoothstep(300.0, 1400.0, length(wp.xz - CAMERA_POSITION_WORLD.xz));
	vec3 c = line_color * max(fine, coarse) * 1.5 + pulse_color * coarse * pulse * 2.5;
	ALBEDO = vec3(0.005, 0.004, 0.02) + c * fade;
}
