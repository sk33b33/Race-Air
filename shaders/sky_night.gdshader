shader_type sky;
// Night sky: gradient, horizon glow, twinkling stars, faint nebula and a
// large ringed planet. All procedural, no textures.

group_uniforms gradient;
uniform vec3 top_color : source_color = vec3(0.005, 0.005, 0.03);
uniform vec3 horizon_color : source_color = vec3(0.09, 0.03, 0.16);
uniform vec3 glow_color : source_color = vec3(0.55, 0.12, 0.55);
group_uniforms stars;
uniform float star_density : hint_range(0.9, 0.999) = 0.982;
uniform float star_brightness = 3.0;
group_uniforms nebula;
uniform vec3 nebula_a : source_color = vec3(0.25, 0.05, 0.45);
uniform vec3 nebula_b : source_color = vec3(0.02, 0.25, 0.45);
group_uniforms planet;
uniform vec3 planet_dir = vec3(-0.45, 0.42, -0.79);
uniform float planet_radius = 0.1;
uniform vec3 planet_color : source_color = vec3(0.35, 0.2, 0.6);
uniform vec3 ring_color : source_color = vec3(0.9, 0.6, 1.0);
group_uniforms aurora;
uniform vec3 aurora_a : source_color = vec3(0.1, 0.9, 0.7);
uniform vec3 aurora_b : source_color = vec3(0.7, 0.2, 1.0);
uniform float aurora_strength = 0.35;
group_uniforms motion;
uniform bool animate = true;     // false: no aurora, shooting stars or twinkle (Graphics: sky animation)
group_uniforms;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i);
	float n100 = hash13(i + vec3(1, 0, 0));
	float n010 = hash13(i + vec3(0, 1, 0));
	float n110 = hash13(i + vec3(1, 1, 0));
	float n001 = hash13(i + vec3(0, 0, 1));
	float n101 = hash13(i + vec3(1, 0, 1));
	float n011 = hash13(i + vec3(0, 1, 1));
	float n111 = hash13(i + vec3(1, 1, 1));
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
			mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise3(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, smoothstep(-0.05, 0.55, h));
	col += glow_color * exp(-abs(h) * 12.0) * 0.6;

	if (h > -0.02) {
		// Nebula band: domain-warped noise, strongest mid-sky.
		float n = fbm(d * 3.0 + vec3(0.0, 0.0, fbm(d * 2.0)));
		float band = smoothstep(0.45, 0.85, n) * smoothstep(0.0, 0.3, h) * (1.0 - smoothstep(0.6, 1.0, h));
		col += mix(nebula_a, nebula_b, fbm(d * 5.0 + 7.0)) * band * 0.45;

		// Stars: one candidate per cell of a 3D grid on the view direction.
		vec3 p = d * 220.0;
		vec3 cell = floor(p);
		float r = hash13(cell);
		if (r > star_density) {
			vec3 center = cell + 0.5 + (vec3(hash13(cell + 1.7), hash13(cell + 3.1), hash13(cell + 5.3)) - 0.5) * 0.6;
			float dist = length(p - center);
			float twinkle = (AT_CUBEMAP_PASS || !animate) ? 0.8 : 0.6 + 0.4 * sin(TIME * (1.0 + r * 4.0) + r * 60.0);
			float star = smoothstep(0.35, 0.0, dist) * twinkle * smoothstep(0.0, 0.15, h);
			vec3 tint = mix(vec3(0.7, 0.8, 1.0), vec3(1.0, 0.8, 0.9), hash13(cell + 9.0));
			col += tint * star * star_brightness;
		}
	}

	// Aurora: hanging curtains high in the sky that slowly sway. Animated
	// only for the visible sky (not the lighting capture) to stay cheap.
	if (animate && h > 0.12 && !AT_CUBEMAP_PASS) {
		float az = atan(d.z, d.x);
		float sway = fbm(vec3(az * 1.5, TIME * 0.03, 3.0));
		float curtain = smoothstep(0.35, 0.0, abs(fract(az * 2.2 + sway * 0.8) - 0.5) * 2.0 - 0.15);
		float rays = 0.6 + 0.4 * sin(az * 140.0 + TIME * 0.4 + sway * 20.0);
		float height = smoothstep(0.12, 0.25, h) * (1.0 - smoothstep(0.35, 0.7, h));
		vec3 ac = mix(aurora_a, aurora_b, smoothstep(0.2, 0.55, h));
		col += ac * curtain * rays * height * aurora_strength;
	}

	// Shooting star: one every few seconds across a random patch of sky.
	if (animate && h > 0.05 && !AT_CUBEMAP_PASS) {
		float slot = floor(TIME / 5.0);
		float p = fract(TIME / 5.0) / 0.18;            // streak lasts ~0.9 s of each 5 s
		if (p < 1.0) {
			vec3 a = normalize(vec3(hash13(vec3(slot, 1.0, 2.0)) - 0.5, 0.35 + hash13(vec3(slot, 3.0, 1.0)) * 0.4, hash13(vec3(slot, 5.0, 7.0)) - 0.5));
			vec3 b = normalize(a + vec3(hash13(vec3(slot, 9.0, 4.0)) - 0.5, -0.25, hash13(vec3(slot, 2.0, 8.0)) - 0.5) * 0.6);
			float streak = 0.0;
			for (int k = 0; k < 6; k++) {
				float q = p - float(k) * 0.035;
				if (q > 0.0) {
					vec3 pt = normalize(mix(a, b, q));
					streak += exp(-pow(length(d - pt) / 0.0025, 2.0)) * (1.0 - float(k) / 6.0);
				}
			}
			col += vec3(0.9, 0.95, 1.0) * streak * 2.5 * (1.0 - p);
		}
	}

	// Ringed planet.
	vec3 pd = normalize(planet_dir);
	float cosang = dot(d, pd);
	vec3 ax = normalize(cross(pd, vec3(0.2, 1.0, 0.1)));
	vec3 ay = cross(ax, pd);
	vec2 q = vec2(dot(d, ax), dot(d, ay));          // planar offset around the planet
	float pr = length(q);
	bool on_planet = cosang > 0.0 && pr < planet_radius;
	// Tilted ring: ellipse in the planet's local plane.
	vec2 rq = vec2(q.x * 0.94 + q.y * 0.34, (q.y * 0.94 - q.x * 0.34) / 0.22);
	float rr = length(rq) / planet_radius;
	float ring = smoothstep(1.35, 1.4, rr) * (1.0 - smoothstep(2.1, 2.2, rr)) * (0.6 + 0.4 * sin(rr * 40.0));
	bool ring_front = rq.y < 0.0;
	if (on_planet) {
		float z = sqrt(max(0.0, 1.0 - pow(pr / planet_radius, 2.0)));
		vec3 nrm = normalize(vec3(q / planet_radius, z));
		float lit = clamp(dot(nrm, normalize(vec3(0.6, 0.4, 0.7))), 0.0, 1.0);
		float bands = 0.75 + 0.25 * sin(q.y / planet_radius * 18.0 + fbm(vec3(q * 20.0, 1.0)) * 3.0);
		vec3 pcol = planet_color * (0.08 + lit * 0.9) * bands;
		pcol += glow_color * pow(1.0 - z, 3.0) * 0.8; // atmosphere rim
		col = pcol;
		if (ring_front) col += ring_color * ring * 0.5;
	} else if (cosang > 0.0) {
		col += ring_color * ring * 0.4;
		col += glow_color * smoothstep(planet_radius * 1.6, planet_radius, pr) * 0.15; // halo
	}
	COLOR = col;
}
