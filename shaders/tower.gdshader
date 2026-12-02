shader_type spatial;
// Skyscraper facade for MultiMesh towers: dark glass with a grid of
// randomly lit windows, vertical light seams and a glowing crown.
// INSTANCE_CUSTOM.rgb = accent colour, .a = random seed.
// Windows use interior mapping: the view ray is traced into a fake box room
// behind each window, so you see back walls, side walls, floors and ceiling
// lights in perspective as you move.

group_uniforms facade;
uniform vec3 facade_color : source_color = vec3(0.025, 0.03, 0.055);
uniform vec2 window_size = vec2(3.0, 4.0);   // metres per window cell (width, height)
uniform float lit_fraction : hint_range(0.0, 1.0) = 0.33;
uniform float window_energy = 2.2;
uniform vec3 warm_color : source_color = vec3(1.0, 0.78, 0.5);   // colour of most lit windows
uniform float room_depth = 1.2;              // fake room depth, in window widths (interior mapping)
group_uniforms menu;
uniform float dim : hint_range(0.0, 1.0) = 1.0;   // 1 = normal; lower dims the whole skyline (garage menu)
group_uniforms street;
uniform float floor_y = -40.0;               // height of the city floor
uniform float street_height = 24.0;          // metres of lit shopfronts / glow above the floor
group_uniforms;

varying vec3 world_pos;
varying vec3 obj_normal;
varying vec4 custom;
varying float top_y;
varying vec3 obj_pos;      // object-space position scaled to metres (towers can be rotated)
varying vec3 w_tangent;    // world-space direction along the facade
varying vec3 w_normal;     // world-space facade normal

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	obj_normal = NORMAL;
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	obj_pos = VERTEX * sc;
	bool xf = abs(NORMAL.x) > 0.5;
	w_tangent = normalize((MODEL_MATRIX * vec4(xf ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0), 0.0)).xyz);
	w_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	custom = INSTANCE_CUSTOM;
	top_y = (MODEL_MATRIX * vec4(0.0, 0.5, 0.0, 1.0)).y;
}

// Interior mapping: trace the view ray from the window (cell position f,
// depth 0) into a unit-wide room of depth room_depth; return a shade per
// surface hit (back wall brightest, floor darkest) and the hit point.
vec4 room(vec2 f, vec3 d) {
	vec3 o = vec3(f, 0.0);
	float tx = ((d.x > 0.0 ? 1.0 : 0.0) - o.x) / (abs(d.x) > 1e-4 ? d.x : 1e-4);
	float ty = ((d.y > 0.0 ? 1.0 : 0.0) - o.y) / (abs(d.y) > 1e-4 ? d.y : 1e-4);
	float tz = room_depth / max(d.z, 1e-4);
	float t = min(min(tx, ty), tz);
	vec3 p = o + d * t;
	float shade = 1.0;                         // back wall
	if (t == tx) shade = 0.6;                  // side walls
	else if (t == ty) shade = d.y > 0.0 ? 0.9 : 0.35;   // ceiling / floor
	return vec4(p, shade);
}

void fragment() {
	// Facade coordinates: horizontal along the face, vertical = world height.
	bool x_face = abs(obj_normal.x) > 0.5;
	float horiz = x_face ? obj_pos.z : obj_pos.x;
	vec2 cell_uv = vec2(horiz, world_pos.y) / window_size;
	vec2 cell = floor(cell_uv);
	vec2 f = fract(cell_uv);
	float is_side = 1.0 - step(0.5, abs(obj_normal.y));
	float frame = step(0.12, f.x) * step(f.x, 0.88) * step(0.15, f.y) * step(f.y, 0.85);
	float rnd = hash12(cell + custom.a * 97.0 + obj_normal.xz * 13.0);
	// Street level: shopfronts and lobbies are mostly lit.
	float street = 1.0 - smoothstep(0.0, street_height, world_pos.y - floor_y);
	float lit = step(1.0 - lit_fraction - street * 0.5, rnd);
	vec3 warm = warm_color;
	vec3 win_col = mix(warm, custom.rgb, step(0.75, hash12(cell + 3.7)));
	// View ray in the facade's frame: along the face, up, into the building.
	vec3 dir = normalize(world_pos - CAMERA_POSITION_WORLD);
	vec3 t_axis = w_tangent;
	vec3 n = w_normal;
	vec3 d = vec3(dot(dir, t_axis) / window_size.x, dot(dir, vec3(0.0, 1.0, 0.0)) / window_size.y, dot(dir, -n) / window_size.x);
	// Map the window opening (frame 0.12..0.88) to the room's 0..1.
	vec2 wf = clamp((f - vec2(0.12, 0.15)) / vec2(0.76, 0.7), 0.0, 1.0);
	vec4 r = room(wf, normalize(d));
	float ceiling_light = (1.0 - smoothstep(0.08, 0.14, abs(r.x - 0.5))) * step(0.99, r.y) * lit;
	// A silhouette (furniture / person) on the back wall in some rooms.
	float on_back_wall = step(0.999 * room_depth, r.z);
	float figure_x = 0.2 + fract(hash12(cell) * 3.0) * 0.6;
	float figure = step(0.6, hash12(cell + 11.0)) * on_back_wall
			* (1.0 - smoothstep(0.08, 0.1, abs(r.x - figure_x))) * step(r.y, 0.55);
	vec3 interior = win_col * r.w * (lit * (0.45 + rnd * 0.55) + (1.0 - lit) * 0.035);
	interior *= 1.0 - figure * 0.85;
	interior += win_col * ceiling_light * 1.5;
	// Blinds: some lit rooms have a blind pulled part way down (soft glow
	// through the fabric, drawn on the window plane, not in the room).
	float blind_h = step(0.55, hash12(cell + 5.3)) * hash12(cell + 9.1) * 0.8;
	float blind = step(1.0 - blind_h, wf.y);
	float slats = 0.75 + 0.25 * step(0.5, fract(wf.y * 18.0));
	interior = mix(interior, win_col * lit * 0.32 * slats, blind);
	// A few rooms with a TV: flickering cool light.
	float tv = step(0.93, hash12(cell + 17.0)) * lit;
	float flick = 0.6 + 0.4 * sin(TIME * 9.0 + rnd * 40.0) * sin(TIME * 3.7 + rnd * 11.0);
	interior = mix(interior, vec3(0.45, 0.6, 1.0) * r.w * flick, tv * 0.8);
	// Vertical accent seams on a few towers; crown glow near the top edge.
	float seam = step(0.97, fract(horiz / 12.0)) * step(0.5, custom.a) * is_side;
	float crown = smoothstep(top_y - 2.5, top_y - 0.5, world_pos.y) * is_side;
	// LED floor bands every 8 floors on about a third of the towers.
	float band_tower = step(0.25, custom.a) * step(custom.a, 0.58);
	float band = step(0.965, fract(cell_uv.y / 8.0)) * band_tower * is_side;
	band *= 0.75 + 0.25 * sin(horiz * 0.15 - TIME * 2.0);   // slow chase along the band
	ALBEDO = facade_color;
	METALLIC = 0.6;
	ROUGHNESS = mix(0.25, 0.05, frame);       // window glass is glossier than the frame
	// A soft glow where the tower meets the street.
	float base_glow = pow(street, 2.0) * is_side * (0.5 + 0.5 * sin(horiz * 0.35 + custom.a * 20.0));
	EMISSION = (interior * frame * is_side * window_energy
			+ custom.rgb * (seam * 1.5 + crown * 3.0 + band * 2.2 + base_glow * 0.9)) * dim;
}
