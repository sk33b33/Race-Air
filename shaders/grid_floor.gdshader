shader_type spatial;
render_mode unshaded;
// Far-below glowing grid that gives a sense of height and speed.

uniform vec3 line_color : source_color = vec3(0.35, 0.1, 0.7);
uniform float cell = 40.0;

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 g = abs(fract(wp.xz / cell - 0.5) - 0.5) / fwidth(wp.xz / cell);
	float line = 1.0 - min(min(g.x, g.y), 1.0);
	float fade = 1.0 - smoothstep(300.0, 1200.0, length(wp.xz - CAMERA_POSITION_WORLD.xz));
	ALBEDO = vec3(0.01, 0.01, 0.03) + line_color * line * fade * 1.5;
}
