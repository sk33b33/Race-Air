shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;
// Glass road deck. UV.x = 0..1 across the road, UV.y = metres along the track.
// - Glass: the city below is refracted through the deck (screen texture,
//   bent by the panel normals, slightly frosted), tinted, with a fresnel
//   sheen at grazing angles and sharp specular from the lamps.
// - Depth: a glowing circuit grid sits *inside* the glass, drawn with
//   parallax from the view direction so it looks embedded, not painted on.
// - Surface: bevelled panel seams and grain (procedural normal map), lane
//   dashes, cat's-eye studs, tyre marks, wet (clearer) patches, edge light
//   strips with pulses rushing forward and direction chevrons.

group_uniforms glass;
uniform vec3 glass_tint : source_color = vec3(0.55, 0.75, 1.0);
uniform float transmission : hint_range(0.0, 1.0) = 0.55;   // how much of the city shows through
uniform float refraction : hint_range(0.0, 0.1) = 0.025;    // screen-space bend from the normals
uniform float frost : hint_range(0.0, 6.0) = 1.6;           // blur (mip level) of the view through
uniform vec3 sheen_color : source_color = vec3(0.45, 0.55, 0.9);
uniform vec3 body_color : source_color = vec3(0.02, 0.025, 0.05);
uniform float fade : hint_range(0.0, 1.0) = 1.0;            // overall opacity (the magnetic ceiling fades in and out)
group_uniforms circuit;
uniform vec3 circuit_color : source_color = vec3(0.15, 0.55, 1.0);
uniform float circuit_depth = 0.25;                          // metres below the surface
uniform float circuit_energy = 0.9;
group_uniforms lights;
uniform vec3 edge_color : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 edge_color_b : source_color = vec3(1.0, 0.3, 0.8);
uniform float pulse_speed = 45.0;
uniform float spill_strength : hint_range(0.0, 2.0) = 0.45;  // rail light glowing onto the deck
uniform float spill_width = 2.2;                               // metres the spill reaches in
group_uniforms detail;
uniform float road_width = 18.0;            // metres, to place studs and tyre marks
uniform float bevel_strength : hint_range(0.0, 4.0) = 1.4;
uniform float grain_strength : hint_range(0.0, 2.0) = 0.35;
uniform float wet_amount : hint_range(0.0, 1.0) = 0.45;
uniform vec3 stud_color : source_color = vec3(1.0, 0.85, 0.5);
group_uniforms;

// Build variant: with NO_REFRACTION defined (Graphics: glass refraction off)
// there is no screen-texture read at all, so no full-screen copy is made;
// the glass is ordinary alpha-blended instead (much cheaper on phones).
#ifndef NO_REFRACTION
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
#endif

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
	float along = abs(fract(my / 8.0) - 0.5) * 8.0;
	float across = abs(fract(mx / (road_width / 3.0)) - 0.5) * (road_width / 3.0);
	float groove_y = smoothstep(3.92, 4.0, along);
	float groove_x = smoothstep(road_width / 6.0 - 0.06, road_width / 6.0, across);
	float grain = vnoise(vec2(mx * 9.0, my * 9.0)) * 0.5 + vnoise(vec2(mx * 31.0, my * 31.0)) * 0.25;
	return -max(groove_x, groove_y) * 0.02 + grain * 0.0015 * grain_strength;
}

// Circuit-board style traces in metres: a 1.5 m grid with some cells
// carrying diagonal links and junction pads.
float circuit(vec2 p) {
	vec2 cell = floor(p / 1.5);
	vec2 f = fract(p / 1.5);
	float r = hash12(cell);
	float lines = 0.0;
	if (r > 0.45) lines = max(lines, 1.0 - smoothstep(0.015, 0.035, abs(f.y - 0.5)));
	if (r < 0.55) lines = max(lines, 1.0 - smoothstep(0.015, 0.035, abs(f.x - 0.5)));
	if (r > 0.85) lines = max(lines, 1.0 - smoothstep(0.02, 0.04, abs(f.x - f.y)));
	float pad = 1.0 - smoothstep(0.06, 0.09, length(f - 0.5));
	return max(lines * 0.7, pad * step(0.7, hash12(cell + 7.0)));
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
	// Lane dividers at thirds, dashed; cat's-eye studs every 6 m.
	float lane_d = min(abs(x - 0.3333), abs(x - 0.6667));
	float lane = 1.0 - smoothstep(0.003, 0.006, lane_d);
	float dash = lane * step(0.55, fract(y / 9.0));
	vec2 stud_p = vec2(lane_d * road_width, (fract(y / 6.0) - 0.5) * 6.0);
	float stud = 1.0 - smoothstep(0.07, 0.11, length(stud_p));
	float stud_blink = 0.75 + 0.25 * sin(TIME * 4.0 - y * 0.15);
	// Rumble kerb: alternating light blocks just inside the edge strip.
	float edge_m = edge_dist * road_width;
	float kerb = step(0.55, edge_m) * step(edge_m, 1.05) * step(0.5, fract(y / 3.0));
	// Panel seams, chevrons.
	float seam = step(0.985, fract(y / 8.0)) + (1.0 - smoothstep(0.0015, 0.003, abs(edge_dist - 0.06)));
	float cy = fract(y / 50.0) * 50.0;
	// Chevron "^" every 50 m: the tip is ahead (larger y = driving direction),
	// the arms trail back toward the road edges.
	// Drawn as a glowing outline with a faint fill; a pulse runs forward.
	float chev_d = abs((cy - 1.5) + abs(x - 0.5) * 12.0 - 0.6);         // metres from the V's centre line
	float chev_in = step(abs(x - 0.5), 0.12) * step(cy, 3.0) * (1.0 - smoothstep(0.3, 0.34, chev_d));
	float chev_edge = smoothstep(0.18, 0.3, chev_d) * chev_in;
	float chev_pulse = 0.65 + 0.35 * sin(TIME * 7.0 - y * 0.6);
	float chev = (chev_edge + chev_in * 0.15) * chev_pulse;
	float sector = step(0.5, fract(y / 120.0));
	// Tyre marks (cloud the glass) and wet patches (clearer, glossier).
	float band = exp(-pow((abs(mx - road_width * 0.5) - 1.9) / 0.9, 2.0));
	float rubber = band * smoothstep(0.35, 0.8, vnoise(vec2(mx * 3.0, y * 0.08))) * 0.6;
	float wet = smoothstep(0.55, 0.72, vnoise(vec2(mx * 0.12, y * 0.035)) * 0.7 + vnoise(vec2(mx * 0.5, y * 0.13)) * 0.3) * wet_amount;

	// Surface normal from the height field (central differences).
	float e = 0.02;
	float hx = height_at(mx + e, y) - height_at(mx - e, y);
	float hy = height_at(mx, y + e) - height_at(mx, y - e);
	vec3 nrm = normalize(vec3(-hx / (2.0 * e) * bevel_strength, -hy / (2.0 * e) * bevel_strength, 1.0));
	nrm = mix(nrm, vec3(0.0, 0.0, 1.0), wet);
	NORMAL_MAP = nrm * 0.5 + 0.5;

	// View direction in the deck's tangent space (for parallax).
	vec3 vt = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL));
	float facing = clamp(abs(vt.z), 0.0, 1.0);

	// Refracted view of whatever is below the glass.
	vec2 bend = nrm.xy * refraction + vt.xy * refraction * 0.3;
	float blur = frost * (1.0 - wet * 0.8) + rubber * 2.0;
#ifdef NO_REFRACTION
	vec3 behind = vec3(0.0);
#else
	vec3 behind = textureLod(screen_tex, SCREEN_UV + bend, blur).rgb;
#endif

	// Circuit grid embedded circuit_depth below the surface (parallax).
	vec2 deep = vec2(mx, y) - vt.xy / max(facing, 0.25) * circuit_depth;
	float c = circuit(deep);
	float c_pulse = 0.6 + 0.4 * sin(y * 0.2 - TIME * 3.0);

	// Fresnel: more mirror-like at grazing angles.
	float fres = pow(1.0 - facing, 4.0);
	float solid = clamp(edge + dash + stud + chev + seam * 0.5 + kerb * 0.6, 0.0, 1.0);
	// Lane lights chase forward (the dashes pulse in sequence).
	float chase = 0.5 + 0.5 * pow(0.5 + 0.5 * sin(y * 0.35 - TIME * 9.0), 3.0);
	// Flecks of light deep in the glass that twinkle.
	vec2 fc = floor(vec2(mx * 9.0, y * 9.0));
	float fleck = 0.0;  // twinkling flecks removed: they read as stray squares
	vec3 through = behind * glass_tint * transmission * (1.0 - rubber * 0.7) * (1.0 - fres * 0.7);
	ALBEDO = body_color * (1.0 - wet * 0.5);
	METALLIC = 0.0;
	ROUGHNESS = clamp(0.06 + seam * 0.3 + rubber * 0.3 - wet * 0.04, 0.02, 1.0);
	SPECULAR = 0.9;
	// Neon spill: the edge strips light the glass near them, in streaks
	// along the road (like a wet reflection), brightening with the pulses.
	float spill = exp(-edge_m / spill_width) * (0.55 + 0.45 * vnoise(vec2(mx * 1.3, y * 0.09)));
	vec3 spill_col = edge_col * spill * spill_strength * (0.8 + pulse * 1.2) * (1.0 - fres * 0.5);
	EMISSION = spill_col * (1.0 - solid) + through * (1.0 - solid)
			+ sheen_color * fres * 0.35
			+ circuit_color * c * circuit_energy * c_pulse * (1.0 - solid) * (1.0 - fres)
			+ edge_col * edge * (2.2 + pulse * 3.0)
			+ vec3(0.8, 0.85, 1.0) * dash * 0.6 * chase * 1.5
			+ edge_col * kerb * (0.8 + pulse * 1.2)
			+ vec3(0.7, 0.85, 1.0) * fleck * 1.1 * (1.0 - solid)
			+ stud_color * stud * 3.5 * stud_blink
			+ mix(edge_color, edge_color_b, sector) * chev * 0.9;
	// The refracted background is drawn by the shader itself, so the deck
	// can be fully opaque in the blend (no sorting artefacts).
#ifdef NO_REFRACTION
	ALPHA = clamp(0.72 + solid + rubber * 0.3, 0.0, 1.0) * fade;
#else
	ALPHA = fade;   // the shader draws what's behind itself (refraction)
#endif
}
