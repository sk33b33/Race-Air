shader_type spatial;
render_mode cull_disabled;
// Road surface. UV.x = 0..1 across the road, UV.y = metres along the track.

uniform vec3 base_color : source_color = vec3(0.045, 0.05, 0.085);
uniform vec3 edge_color : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 sector_color : source_color = vec3(1.0, 0.25, 0.8);

void fragment() {
	float x = UV.x;
	float edge = 1.0 - smoothstep(0.02, 0.035, min(x, 1.0 - x));
	float lane = 1.0 - smoothstep(0.003, 0.006, abs(x - 0.5));
	float dash = lane * step(0.5, fract(UV.y / 10.0));
	float cross_line = step(0.965, fract(UV.y / 8.0));
	float grid = cross_line * 0.25;
	ALBEDO = base_color + edge_color * grid * 0.15;
	ROUGHNESS = 0.4;
	METALLIC = 0.3;
	EMISSION = edge_color * edge * 3.0 + vec3(0.9) * dash * 0.8 + sector_color * grid * 0.25;
}
