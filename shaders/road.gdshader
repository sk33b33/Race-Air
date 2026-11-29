shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;
// Road deck. UV.x = 0..1 across the road, UV.y = metres along the track.
// Glossy dark composite (picks up SSR reflections of the neon), panel
// seams, micro-scratched roughness, lane dashes, edge light strips with
// pulses rushing forward and faint direction chevrons. Detail pass: bevelled
// panel seams and grain (procedural normal map), cat's-eye studs on the lane
// lines, rubbered-in tyre marks on the racing line and wet glossy patches.

group_uniforms surface;
uniform vec3 base_color : source_color = vec3(0.035, 0.04, 0.07);
uniform float base_roughness : hint_range(0.0, 1.0) = 0.16;
uniform float roughness_variation : hint_range(0.0, 0.5) = 0.18;
group_uniforms lights;
uniform vec3 edge_color : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 edge_color_b : source_color = vec3(1.0, 0.3, 0.8);
uniform float pulse_speed = 45.0;
group_uniforms detail;
uniform float road_width = 18.0;            // metres, to place studs and tyre marks
uniform float bevel_strength : hint_range(0.0, 4.0) = 1.4;
uniform float grain_strength : hint_range(0.0, 2.0) = 0.35;
uniform float wet_amount : hint_range(0.0, 1.0) = 0.45;
uniform vec3 stud_color : source_color = vec3(1.0, 0.85, 0.5);
uniform float opacity : hint_range(0.0, 1.0) = 0.62;   // semi-translucent deck; markings stay solid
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

// Height field for the normal map, in metres across (mx) / along (my).
// Panels are 8 m long and a third of the road wide; seams are bevelled
// grooves, plus fine grain.
float height_at(float mx, float my) {
	float along = abs(fract(my / 8.0) - 0.5) * 8.0;               // distance to panel centre (m)
	float across = abs(fract(mx / (road_width / 3.0)) - 0.5) * (road_width / 3.0);
	float groove_y = smoothstep(3.92, 4.0, along);
	float groove_x = smoothstep(road_width / 6.0 - 0.06, road_width / 6.0, across);
	float grain = vnoise(vec2(mx * 9.0, my * 9.0)) * 0.5 + vnoise(vec2(mx * 31.0, my * 31.0)) * 0.25;
	return -max(groove_x, groove_y) * 0.02 + grain * 0.0015 * grain_strength;
}

void fragment() {
	float x = UV.x;
	float y = UV.y;
	float mx = x * road_width;
	float edge_dist = min(x, 1.0 - x);
	// Edge light strips: left cyan, right pink, with travelling pulses.
	float edge = 1.0 - smoothstep(0.018, 0.028, edge_dist);
	float pulse = smoothstep(0.8, 1.0, fract((y - TIME * pulse_speed) / 40.0));
	vec3 edge_col = mix(edge_color, edge_color_b, step(0.5, x));
	// Lane dividers at thirds, dashed.
	float lane_d = min(abs(x - 0.3333), abs(x - 0.6667));
	float lane = 1.0 - smoothstep(0.003, 0.006, lane_d);
	float dash = lane * step(0.55, fract(y / 9.0));
	// Cat's-eye studs: small glowing dots on the lane lines every 6 m.
	vec2 stud_p = vec2(lane_d * road_width, (fract(y / 6.0) - 0.5) * 6.0);
	float stud = 1.0 - smoothstep(0.07, 0.11, length(stud_p));
	float stud_blink = 0.75 + 0.25 * sin(TIME * 4.0 - y * 0.15);
	// Panel seams every 8 m across, and a thin seam inboard of each edge.
	float seam = step(0.985, fract(y / 8.0)) + (1.0 - smoothstep(0.0015, 0.003, abs(edge_dist - 0.06)));
	// Direction chevrons in the centre lane every 50 m.
	float cy = fract(y / 50.0) * 50.0;
	float chev = step(abs(x - 0.5), 0.12) * step(cy, 3.0) * step(abs((cy - 1.5) - abs(x - 0.5) * 12.0 + 0.6), 0.35);
	// Micro detail.
	float n = vnoise(vec2(x * 60.0, y * 3.0)) * 0.6 + vnoise(vec2(x * 220.0, y * 11.0)) * 0.4;
	float sector = step(0.5, fract(y / 120.0));
	// Rubbered-in tyre marks: dark streaks in two bands either side of centre.
	float band = exp(-pow((abs(mx - road_width * 0.5) - 1.9) / 0.9, 2.0));
	float streak = smoothstep(0.35, 0.8, vnoise(vec2(mx * 3.0, y * 0.08)));
	float rubber = band * streak * 0.6;
	// Wet patches: low-frequency noise; darker and mirror-glossy for SSR.
	float wet = smoothstep(0.55, 0.72, vnoise(vec2(mx * 0.12, y * 0.035)) * 0.7 + vnoise(vec2(mx * 0.5, y * 0.13)) * 0.3) * wet_amount;
	// Normal from the height field (central differences, ~2 cm step).
	float e = 0.02;
	float hx = height_at(mx + e, y) - height_at(mx - e, y);
	float hy = height_at(mx, y + e) - height_at(mx, y - e);
	vec3 nrm = normalize(vec3(-hx / (2.0 * e) * bevel_strength, -hy / (2.0 * e) * bevel_strength, 1.0));
	NORMAL_MAP = mix(nrm, vec3(0.0, 0.0, 1.0), wet) * 0.5 + 0.5;
	ALBEDO = base_color * (0.8 + n * 0.4) * (1.0 - seam * 0.5) * (1.0 - rubber * 0.55) * (1.0 - wet * 0.35);
	METALLIC = 0.45;
	ROUGHNESS = clamp(mix(base_roughness + (n - 0.5) * roughness_variation + seam * 0.4 + rubber * 0.25, 0.03, wet), 0.03, 1.0);
	SPECULAR = 0.6;
	EMISSION = edge_col * edge * (2.2 + pulse * 3.0)
			+ vec3(0.8, 0.85, 1.0) * dash * 0.6
			+ stud_color * stud * 3.5 * stud_blink
			+ mix(edge_color, edge_color_b, sector) * chev * 0.9;
	ALPHA = clamp(opacity + edge + dash + stud + chev + seam * 0.2, 0.0, 1.0);
}
