shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Soft headlight beam in the night air: bright at the lamp, fading along
// the beam and toward its silhouette edges.

uniform vec3 color : source_color = vec3(0.85, 0.92, 1.0);
uniform float intensity = 0.09;
uniform float beam_length = 22.0;

varying float local_y;

void vertex() {
	local_y = VERTEX.y;
}

void fragment() {
	float t = clamp(local_y / beam_length + 0.5, 0.0, 1.0);   // 0 at the lamp
	float facing = abs(dot(NORMAL, VIEW));
	ALBEDO = color * intensity * pow(1.0 - t, 1.8) * smoothstep(0.0, 0.8, facing);
}
