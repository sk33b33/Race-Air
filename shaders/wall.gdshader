shader_type spatial;
render_mode cull_disabled;
// Side barrier. UV.x = metres along the track, UV.y = 0 bottom .. 1 top.

uniform vec3 base_color : source_color = vec3(0.06, 0.07, 0.13);
uniform vec3 cyan : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 pink : source_color = vec3(1.0, 0.25, 0.8);

void fragment() {
	float top = smoothstep(0.86, 0.9, UV.y);
	float sector = step(0.5, fract(UV.x / 60.0));
	vec3 glow = mix(cyan, pink, sector);
	float rib = step(0.94, fract(UV.x / 4.0)) * (1.0 - top);
	ALBEDO = base_color;
	ROUGHNESS = 0.5;
	METALLIC = 0.5;
	EMISSION = glow * top * 2.5 + glow * rib * 0.35;
}
