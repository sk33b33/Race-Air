shader_type spatial;
// Skyscraper facade for MultiMesh towers: dark glass with a grid of
// randomly lit windows, vertical light seams and a glowing crown.
// INSTANCE_CUSTOM.rgb = accent colour, .a = random seed.

group_uniforms facade;
uniform vec3 facade_color : source_color = vec3(0.025, 0.03, 0.055);
uniform vec2 window_size = vec2(3.0, 4.0);   // metres per window cell (width, height)
uniform float lit_fraction : hint_range(0.0, 1.0) = 0.33;
uniform float window_energy = 2.2;
group_uniforms;

varying vec3 world_pos;
varying vec3 obj_normal;
varying vec4 custom;
varying float top_y;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	obj_normal = NORMAL;
	custom = INSTANCE_CUSTOM;
	top_y = (MODEL_MATRIX * vec4(0.0, 0.5, 0.0, 1.0)).y;
}

void fragment() {
	// Facade coordinates: horizontal along the face, vertical = world height.
	float horiz = abs(obj_normal.x) > 0.5 ? world_pos.z : world_pos.x;
	vec2 cell_uv = vec2(horiz, world_pos.y) / window_size;
	vec2 cell = floor(cell_uv);
	vec2 f = fract(cell_uv);
	float is_side = 1.0 - step(0.5, abs(obj_normal.y));
	float frame = step(0.18, f.x) * step(f.x, 0.82) * step(0.2, f.y) * step(f.y, 0.75);
	float rnd = hash12(cell + custom.a * 97.0 + obj_normal.xz * 13.0);
	float lit = step(1.0 - lit_fraction, rnd) * frame * is_side;
	vec3 warm = vec3(1.0, 0.78, 0.5);
	vec3 win_col = mix(warm, custom.rgb, step(0.75, hash12(cell + 3.7)));
	// Vertical accent seams on a few towers.
	float seam = step(0.97, fract(horiz / 12.0)) * step(0.5, custom.a) * is_side;
	// Crown glow near the top edge.
	float crown = smoothstep(top_y - 2.5, top_y - 0.5, world_pos.y) * is_side;
	ALBEDO = facade_color;
	METALLIC = 0.6;
	ROUGHNESS = 0.25;
	EMISSION = win_col * lit * window_energy * (0.4 + rnd * 0.6)
			+ custom.rgb * (seam * 1.5 + crown * 3.0);
}
