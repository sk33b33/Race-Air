shader_type spatial;
// City floor far below the track: wet, glossy ground (reflects the towers,
// signs and searchlights through SSR on High) with mirror-like puddles,
// glowing fine/coarse grid lines, a slow pulse wave rolling outward and
// street traffic streaks, all faded into the distance.

group_uniforms grid;
uniform vec3 line_color : source_color = vec3(0.35, 0.1, 0.7);
uniform vec3 pulse_color : source_color = vec3(0.1, 0.8, 1.0);
uniform float cell = 40.0;
uniform vec2 center = vec2(85.0, -50.0);
group_uniforms ground;
uniform vec3 ground_color : source_color = vec3(0.012, 0.012, 0.028);
uniform float wet_roughness : hint_range(0.0, 1.0) = 0.06;
uniform float dry_roughness : hint_range(0.0, 1.0) = 0.35;
group_uniforms traffic;
uniform vec3 head_color : source_color = vec3(1.0, 0.92, 0.75);
uniform vec3 tail_color : source_color = vec3(1.0, 0.12, 0.15);
uniform float traffic_speed = 0.05;   // street lengths per second
group_uniforms;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

// Moving light streaks along the coarse grid lines (street traffic seen from
// above). `along` is the coordinate along the street, `street` its index.
float traffic(float along, float street, float dir) {
	float r = hash11(street * 7.13 + dir * 3.1);
	float s = fract(along / (cell * 6.0) - TIME * traffic_speed * dir * (0.6 + r) + r * 9.0);
	return smoothstep(0.0, 0.02, s) * (1.0 - smoothstep(0.02, 0.05, s)) * step(0.35, r);
}

float h12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h12(i), h12(i + vec2(1, 0)), f.x), mix(h12(i + vec2(0, 1)), h12(i + vec2(1, 1)), f.x), f.y);
}

float grid_line(vec2 p, float size) {
	vec2 g = abs(fract(p / size - 0.5) - 0.5) / fwidth(p / size);
	return 1.0 - min(min(g.x, g.y), 1.0);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float fine = grid_line(wp.xz, cell * 0.25) * 0.25;
	float coarse = grid_line(wp.xz, cell);
	float dist = length(wp.xz - center);
	float pulse = smoothstep(18.0, 0.0, abs(fract(dist / 400.0 - TIME * 0.05) * 400.0 - 200.0));
	float fade = 1.0 - smoothstep(300.0, 1400.0, length(wp.xz - CAMERA_POSITION_WORLD.xz));
	vec3 c = line_color * max(fine, coarse) * 1.5 + pulse_color * coarse * pulse * 2.5;
	// Street traffic on streets every 40 m: one direction white, the other red.
	vec2 g = wp.xz / cell;
	float on_x = 1.0 - smoothstep(0.0, 0.03, abs(fract(g.y + 0.5) - 0.5));   // street running along X
	float on_z = 1.0 - smoothstep(0.0, 0.03, abs(fract(g.x + 0.5) - 0.5));   // street running along Z
	float tx = traffic(wp.x, floor(g.y + 0.5), 1.0) * on_x;
	float tx2 = traffic(-wp.x, floor(g.y + 0.5), -1.0) * on_x;
	float tz = traffic(wp.z, floor(g.x + 0.5), 1.0) * on_z;
	c += (head_color * (tx + tz) + tail_color * tx2) * 2.2;
	// Wet ground: puddles (low-frequency noise) are mirror-smooth.
	float puddle = smoothstep(0.5, 0.62, vn(wp.xz / 55.0) * 0.7 + vn(wp.xz / 13.0) * 0.3);
	ALBEDO = ground_color * (1.0 - puddle * 0.5);
	METALLIC = 0.15;
	ROUGHNESS = mix(dry_roughness, wet_roughness, puddle);
	SPECULAR = 0.7;
	EMISSION = c * fade;
}
