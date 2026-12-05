shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// A crackling plasma ball: a fresnel glow shell plus animated bright
// "lightning" lines where a drifting 3D noise field crosses its mid value.

group_uniforms look;
uniform vec3 color : source_color = vec3(0.25, 0.8, 1.0);
uniform float intensity : hint_range(0.0, 6.0) = 2.2;
uniform float bolt_density : hint_range(1.0, 8.0) = 3.5;
uniform float flash = 0.0;   // 0..1: brighter right after a hit

varying vec3 lp;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Value noise (trilinear blend of hashed lattice corners).
float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
				   mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
				   mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	// Two noise layers; a bolt is a thin band around the field's mid value.
	float n1 = vnoise(lp * bolt_density + vec3(0.0, TIME * 2.5, TIME * 1.3));
	float n2 = vnoise(lp * bolt_density * 1.9 - vec3(TIME * 2.1, 0.0, TIME * 3.0));
	float bolt = smoothstep(0.045, 0.0, abs(n1 - 0.5)) + 0.7 * smoothstep(0.04, 0.0, abs(n2 - 0.5));
	float flicker = 0.8 + 0.2 * sin(TIME * 47.0) * sin(TIME * 31.0);
	vec3 c = color * (fres * 1.1 + 0.18) + vec3(0.8, 0.95, 1.0) * bolt;
	ALBEDO = c * intensity * flicker * (1.0 + flash * 2.0);
	ALPHA = clamp(fres * 0.9 + bolt + 0.25, 0.0, 1.0);
}
