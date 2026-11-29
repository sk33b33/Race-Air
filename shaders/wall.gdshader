shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;
// Side barrier: solid dark kerb at the bottom, translucent energy-glass
// panel with a hex pattern above, sector colour along the track.
// UV.x = metres along the track, UV.y = 0 bottom .. 1 top.

group_uniforms colors;
uniform vec3 base_color : source_color = vec3(0.05, 0.055, 0.1);
uniform vec3 cyan : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 pink : source_color = vec3(1.0, 0.25, 0.8);
group_uniforms glass;
uniform float kerb_height : hint_range(0.0, 1.0) = 0.22;
uniform float glass_alpha : hint_range(0.0, 1.0) = 0.12;
uniform float hex_scale = 1.6;
group_uniforms;

// Distance to the nearest hex-cell edge (0 at the edge).
float hex_edge(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 q = abs(g);
	return 0.5 - max(dot(q, normalize(vec2(1.0, 1.7320508))), q.x);
}

void fragment() {
	float sector = step(0.5, fract(UV.x / 60.0));
	vec3 glow = mix(cyan, pink, sector);
	float kerb = 1.0 - step(kerb_height, UV.y);
	// Kerb gets a lit chevron band; glass gets hex lines that fade upwards.
	float kerb_line = smoothstep(0.03, 0.0, abs(UV.y - kerb_height + 0.04));
	float hex = smoothstep(0.06, 0.0, hex_edge(vec2(UV.x, UV.y * 3.0) * hex_scale));
	float glass_glow = hex * (1.0 - UV.y) * 0.8 + smoothstep(0.92, 1.0, UV.y) * 1.5;
	float rib = step(0.96, fract(UV.x / 6.0));
	ALBEDO = mix(base_color * 0.4, base_color, kerb);
	METALLIC = 0.6;
	ROUGHNESS = mix(0.05, 0.4, kerb);
	EMISSION = glow * (kerb_line * 2.5 + (1.0 - kerb) * (glass_glow + rib * 0.6) * 0.9);
	ALPHA = mix(glass_alpha + hex * 0.25 + rib * 0.3, 1.0, kerb);
}
