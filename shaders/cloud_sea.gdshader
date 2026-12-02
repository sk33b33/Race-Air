shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
// Sea of cloud far below the track (Sunset Highlands). Billowing cloud tops
// built from layered noise, lit by the low sun from one side (lit slopes
// glow warm, the far sides sink into violet shade) with slow drifting and a
// brighter rim where the clouds thin out. Fades to the horizon colour with
// distance so it merges with the sky.

group_uniforms look;
uniform vec3 lit_color : source_color = vec3(1.0, 0.62, 0.38);
uniform vec3 shade_color : source_color = vec3(0.3, 0.16, 0.42);
uniform vec3 far_color : source_color = vec3(0.95, 0.4, 0.25);
uniform vec2 sun_xz = vec2(-0.9, -0.4);        // horizontal direction toward the sun
uniform float scale = 420.0;                    // metres per large cloud cell
uniform float drift = 0.012;                    // drift speed
group_uniforms;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 5; i++) {
		v += a * vn(p);
		p = p * 2.03 + 11.7;
		a *= 0.5;
	}
	return v;
}

// Cloud height field: billows (1 - |2n - 1|) mixed with plain noise.
float cloud_h(vec2 p) {
	float n = fbm(p);
	float b = 1.0 - abs(2.0 * n - 1.0);
	return mix(n, b, 0.45);
}

void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = w.xz / scale + vec2(TIME * drift, TIME * drift * 0.4);
	float h = cloud_h(p);
	// Lighting: compare the height field with itself shifted toward the sun.
	vec2 sd = normalize(sun_xz) * 0.12;
	float lit = clamp(0.5 + (h - cloud_h(p + sd)) * 5.0, 0.0, 1.0);
	float body = smoothstep(0.25, 0.8, h);
	vec3 col = mix(shade_color, lit_color, lit * (0.4 + 0.6 * body));
	// Thin spots show darker depths; thick ones glow.
	col *= 0.55 + 0.75 * body;
	// A warm rim where clouds are lit edge-on.
	col += lit_color * pow(lit, 4.0) * 0.18;
	float dist = length(w.xz - CAMERA_POSITION_WORLD.xz);
	col = mix(col, far_color, 1.0 - exp(-dist / 2600.0));
	ALBEDO = col;
}
