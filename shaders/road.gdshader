shader_type spatial;
render_mode cull_disabled;
// Road deck. UV.x = 0..1 across the road, UV.y = metres along the track.
// Glossy dark composite (picks up SSR reflections of the neon), panel
// seams, micro-scratched roughness, lane dashes, edge light strips with
// pulses rushing forward and faint direction chevrons.

group_uniforms surface;
uniform vec3 base_color : source_color = vec3(0.035, 0.04, 0.07);
uniform float base_roughness : hint_range(0.0, 1.0) = 0.16;
uniform float roughness_variation : hint_range(0.0, 0.5) = 0.18;
group_uniforms lights;
uniform vec3 edge_color : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 edge_color_b : source_color = vec3(1.0, 0.3, 0.8);
uniform float pulse_speed = 45.0;
group_uniforms;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x),
			mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float x = UV.x;
	float y = UV.y;
	float edge_dist = min(x, 1.0 - x);
	// Edge light strips: left cyan, right pink, with travelling pulses.
	float edge = 1.0 - smoothstep(0.018, 0.028, edge_dist);
	float pulse = smoothstep(0.8, 1.0, fract((y - TIME * pulse_speed) / 40.0));
	vec3 edge_col = mix(edge_color, edge_color_b, step(0.5, x));
	// Lane dividers at thirds, dashed.
	float lane = (1.0 - smoothstep(0.003, 0.006, abs(x - 0.3333))) + (1.0 - smoothstep(0.003, 0.006, abs(x - 0.6667)));
	float dash = lane * step(0.55, fract(y / 9.0));
	// Panel seams every 8 m across, and a thin seam inboard of each edge.
	float seam = step(0.985, fract(y / 8.0)) + (1.0 - smoothstep(0.0015, 0.003, abs(edge_dist - 0.06)));
	// Direction chevrons in the centre lane every 50 m.
	float cy = fract(y / 50.0) * 50.0;
	float chev = step(abs(x - 0.5), 0.12) * step(cy, 3.0) * step(abs((cy - 1.5) - abs(x - 0.5) * 12.0 + 0.6), 0.35);
	// Micro detail.
	float n = vnoise(vec2(x * 60.0, y * 3.0)) * 0.6 + vnoise(vec2(x * 220.0, y * 11.0)) * 0.4;
	float sector = step(0.5, fract(y / 120.0));
	ALBEDO = base_color * (0.8 + n * 0.4) * (1.0 - seam * 0.5);
	METALLIC = 0.45;
	ROUGHNESS = clamp(base_roughness + (n - 0.5) * roughness_variation + seam * 0.4, 0.04, 1.0);
	SPECULAR = 0.6;
	EMISSION = edge_col * edge * (2.2 + pulse * 3.0)
			+ vec3(0.8, 0.85, 1.0) * dash * 0.6
			+ mix(edge_color, edge_color_b, sector) * chev * 0.9;
}
