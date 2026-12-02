shader_type sky;
// Night sky: gradient, horizon glow, twinkling stars, faint nebula, aurora
// and shooting stars. All procedural, no textures.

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
group_uniforms sun;
uniform float sun_strength = 0.0;            // 0 = no sun (night themes)
uniform vec3 sun_dir = vec3(-0.88, 0.09, -0.4);
uniform vec3 sun_color : source_color = vec3(1.0, 0.78, 0.45);
uniform float sun_size = 0.05;               // angular radius of the disc (radians)
group_uniforms clouds;
uniform float cloud_strength : hint_range(0.0, 1.0) = 0.55;   // low cloud bank lit from below
uniform vec3 cloud_color : source_color = vec3(0.615, 0.148, 0.715);   // colour of the cloud undersides
uniform float cloud_top : hint_range(0.1, 1.0) = 0.42;         // how high the bank reaches (1 = overhead)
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

	// Sun: a hot disc with a soft halo and a wide warm glow along the horizon.
	if (sun_strength > 0.0) {
		vec3 sd = normalize(sun_dir);
		float ang = acos(clamp(dot(d, sd), -1.0, 1.0));
		float disc = smoothstep(sun_size, sun_size * 0.8, ang);
		float halo = exp(-pow(ang / (sun_size * 3.2), 2.0));
		float wide = exp(-ang * 2.4);
		col += sun_color * (disc * 7.0 + halo * 1.1 + wide * 0.45) * sun_strength;
	}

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

	// Low cloud bank: stretched noise near the horizon, lit from below by the
	// city's glow (bright underside near the horizon, darker higher up). It
	// drifts slowly in the visible sky; the lighting capture sees it still.
	if (h > 0.0 && h < cloud_top) {
		float drift = (animate && !AT_CUBEMAP_PASS) ? TIME * 0.01 : 0.0;
		float cn = fbm(vec3(d.x * 5.0 + drift, d.y * 18.0, d.z * 5.0 - drift * 0.6));
		float cl = smoothstep(0.5, 0.78, cn) * smoothstep(0.01, 0.07, h) * (1.0 - smoothstep(cloud_top * 0.38, cloud_top, h));
		vec3 under = cloud_color;
		if (sun_strength > 0.0) {
			// Clouds near the sun catch its light.
			under += sun_color * sun_strength * pow(max(dot(d, normalize(sun_dir)), 0.0), 6.0) * 1.6;
		}
		col = mix(col, under * (0.18 + 1.1 * exp(-h * (cloud_top > 0.5 ? 3.0 : 8.0))), cl * cloud_strength);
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

	COLOR = col;
}
