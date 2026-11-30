shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;
// 360-degree tunnel in glass: the city (and cars inside, seen from outside)
// show through, refracted and tinted, with a fresnel sheen; glowing rings
// every 6 m with light pulses racing through, neon lane lines running round
// the pipe, a faint hex pattern in the glass and a darker road band.
// UV.x = 0..1 around the pipe (0.5 = road centre), UV.y = metres along.

group_uniforms glass;
uniform vec3 glass_tint : source_color = vec3(0.6, 0.85, 1.0);
uniform float transmission : hint_range(0.0, 1.0) = 0.8;
uniform float road_transmission : hint_range(0.0, 1.0) = 0.5;
uniform float refraction : hint_range(0.0, 0.1) = 0.02;
uniform vec3 sheen_color : source_color = vec3(0.4, 0.6, 1.0);
group_uniforms look;
uniform vec3 ring_color : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 lane_color : source_color = vec3(1.0, 0.3, 0.8);
uniform float pulse_speed = 55.0;
group_uniforms;

// Build variant: with NO_REFRACTION defined (Graphics: glass refraction off)
// there is no screen-texture read at all, so no full-screen copy is made;
// the glass is ordinary alpha-blended instead (much cheaper on phones).
#ifndef NO_REFRACTION
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
#endif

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
	float around = abs(u - 0.5);                               // 0 bottom .. 0.5 top
	float road = 1.0 - smoothstep(0.17, 0.2, around);
	// Rings sit at the ends of each 6 m section (distance ~3 m from its middle).
	float ring = smoothstep(2.8, 2.95, abs(fract(y / 6.0) - 0.5) * 6.0);
	float pulse = smoothstep(0.85, 1.0, fract((y - TIME * pulse_speed) / 60.0));
	float lane = 1.0 - smoothstep(0.0, 0.0045, abs(fract(u * 8.0 + 0.5) - 0.5));
	float centre_dash = (1.0 - smoothstep(0.002, 0.004, around)) * step(0.5, fract(y / 9.0));
	float hex = smoothstep(0.05, 0.0, hex_edge(vec2(u * 40.0, y * 0.6)));
	float solid = clamp(ring + lane * (1.0 - road) + centre_dash, 0.0, 1.0);
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - facing, 3.0);
	vec2 bend = NORMAL.xy * refraction * (1.0 + hex * 2.0);
#ifdef NO_REFRACTION
	vec3 behind = vec3(0.0);
#else
	vec3 behind = textureLod(screen_tex, SCREEN_UV + bend, 0.6).rgb;
#endif
	float trans = mix(transmission, road_transmission, road);
	ALBEDO = vec3(0.02, 0.025, 0.05);
	METALLIC = 0.0;
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
	EMISSION = behind * glass_tint * trans * (1.0 - solid) * (1.0 - fres * 0.6)
			+ sheen_color * fres * 0.4
			+ ring_color * ring * (0.9 + pulse * 2.5)
			+ lane_color * lane * (1.0 - road) * 1.2
			+ vec3(0.9) * centre_dash * 0.7
			+ ring_color * hex * (1.0 - road) * 0.1;
#ifdef NO_REFRACTION
	ALPHA = clamp(mix(0.18, 0.55, road) + solid * 0.8, 0.0, 1.0);
#else
	ALPHA = 1.0;   // the shader draws what's behind itself (refraction)
#endif
}
