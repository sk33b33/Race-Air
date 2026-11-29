shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;
// 360-degree tunnel: translucent glass pipe with a hex pattern, glowing
// rings every 6 m (with light pulses racing through), neon lane lines
// running round the pipe, and a darker road band along the bottom.
// UV.x = 0..1 around the pipe (0.5 = road centre), UV.y = metres along.

group_uniforms look;
uniform vec3 glass_color : source_color = vec3(0.04, 0.05, 0.1);
uniform vec3 ring_color : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 lane_color : source_color = vec3(1.0, 0.3, 0.8);
uniform float glass_opacity : hint_range(0.0, 1.0) = 0.16;
uniform float road_opacity : hint_range(0.0, 1.0) = 0.62;
uniform float pulse_speed = 55.0;
group_uniforms;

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
	float u = UV.x;
	float y = UV.y;
	float around = abs(u - 0.5);                              // 0 bottom .. 0.5 top
	float road = 1.0 - smoothstep(0.17, 0.2, around);        // the driving band
	// Distance from the middle of each 6 m section: rings sit at the ends (~3 m).
	float ring = smoothstep(2.8, 2.95, abs(fract(y / 6.0) - 0.5) * 6.0);
	float pulse = smoothstep(0.85, 1.0, fract((y - TIME * pulse_speed) / 60.0));
	float lane = 1.0 - smoothstep(0.0, 0.0045, abs(fract(u * 8.0 + 0.5) - 0.5));
	float centre_dash = (1.0 - smoothstep(0.002, 0.004, around)) * step(0.5, fract(y / 9.0));
	float hex = smoothstep(0.06, 0.0, hex_edge(vec2(u * 40.0, y * 0.6)));
	float lines = clamp(ring + lane * (1.0 - road) + centre_dash, 0.0, 1.0);
	ALBEDO = glass_color * (1.0 + road * 0.3);
	METALLIC = 0.4;
	ROUGHNESS = 0.12;
	EMISSION = ring_color * ring * (0.9 + pulse * 2.5)
			+ lane_color * lane * (1.0 - road) * 1.2
			+ vec3(0.9) * centre_dash * 0.7
			+ ring_color * hex * (1.0 - road) * 0.08;
	ALPHA = clamp(mix(glass_opacity, road_opacity, road) + lines * 0.7 + hex * 0.06, 0.0, 1.0);
}
