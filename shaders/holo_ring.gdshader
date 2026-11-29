shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Holographic ring arch: bright core with segments chasing around it.

uniform vec3 color : source_color = vec3(0.1, 0.9, 1.0);
uniform float energy = 2.2;

void fragment() {
	float seg = step(0.35, fract(UV.x * 24.0 - TIME * 1.5));
	ALBEDO = color * energy * (0.35 + seg * 0.9);
}
