shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Sky searchlight beam: soft cone that fades along its length and toward its
// silhouette edges (fresnel), so it reads as light in hazy air.

uniform vec3 color : source_color = vec3(0.6, 0.7, 1.0);
uniform float intensity = 0.16;
uniform float beam_length = 700.0;

varying float local_y;

void vertex() {
	local_y = VERTEX.y;     // -length/2 at the lamp .. +length/2 at the far end
}

void fragment() {
	float t = clamp(local_y / beam_length + 0.5, 0.0, 1.0);
	float fade = pow(1.0 - t, 1.6);                // bright at the lamp, fading out
	float facing = abs(dot(NORMAL, VIEW));         // soft edges
	ALBEDO = color * intensity * fade * smoothstep(0.0, 0.7, facing);
}
