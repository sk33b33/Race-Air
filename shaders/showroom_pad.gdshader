shader_type spatial;
// Showroom turntable pad: a dark glossy disc with a glowing rim, faint inner
// rings and slowly turning tick marks. `front` (0..1) lights it up as its
// car comes to the centre slot. Pattern is drawn from the local position
// (cap radius = `radius`), so it doesn't depend on the mesh's UV layout.

group_uniforms look;
uniform vec3 idle_color : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 front_color : source_color = vec3(1.0, 0.3, 0.8);
uniform float front : hint_range(0.0, 1.0) = 0.0;
uniform float radius = 2.9;
uniform float energy = 2.2;
group_uniforms;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

// Thin glowing ring centred at `at` (fraction of the radius).
float ring(float r, float at, float w) {
	return 1.0 - smoothstep(0.0, w, abs(r - at));
}

void fragment() {
	float r = length(local_pos.xz) / radius;
	float ang = atan(local_pos.z, local_pos.x);
	vec3 col = mix(idle_color, front_color, front);
	// Rim (bright), a second rim just inside, and two faint inner rings.
	float rim = ring(r, 0.965, 0.03) + ring(r, 0.9, 0.008) * 0.6;
	float inner = ring(r, 0.55, 0.006) * 0.35 + ring(r, 0.32, 0.005) * 0.25;
	// 36 tick marks between the rims, turning slowly.
	float ticks = step(0.5, fract((ang + TIME * 0.15) / 6.28318 * 36.0)) * step(0.8, r) * step(r, 0.88);
	// Soft spotlight-like glow in the middle under the car.
	float centre = (1.0 - smoothstep(0.0, 0.7, r)) * 0.12;
	float lit = 0.35 + 0.65 * front;
	ALBEDO = vec3(0.02, 0.025, 0.04);
	METALLIC = 0.6;
	ROUGHNESS = 0.22;
	EMISSION = col * energy * lit * (rim + inner + ticks * 0.35 * (0.4 + front) + centre * front);
}
