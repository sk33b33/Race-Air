shader_type canvas_item;
// Screen-space speed lines streaming from the centre, a warm boost tint at
// the edges, a soft vignette and, while boosting, chromatic aberration
// (red/blue split growing toward the screen edges).

group_uniforms effect;
uniform float amount : hint_range(0.0, 1.0) = 0.0;   // speed lines strength
uniform float boost : hint_range(0.0, 1.0) = 0.0;    // boost edge glow
uniform float vignette : hint_range(0.0, 1.0) = 0.35;
uniform vec3 line_color : source_color = vec3(0.75, 0.9, 1.0);
uniform vec3 boost_color : source_color = vec3(1.0, 0.45, 0.15);
uniform float aberration = 0.006;            // max red/blue split at the edges while boosting
uniform float kick : hint_range(0.0, 1.0) = 0.0;     // brief surge when the boost lights (decays)
uniform float blur_amount : hint_range(0.0, 1.0) = 0.0;  // radial motion blur at the screen edges while boosting (0 = off)
group_uniforms;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void fragment() {
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	vec2 p = (UV - vec2(0.5, 0.45)) * aspect;
	float r = length(p);
	float ang = atan(p.y, p.x);
	// 140 angular slots; each slot holds one streak at a random speed.
	float slot = floor((ang / 6.28318 + 0.5) * 220.0);
	float in_slot = fract((ang / 6.28318 + 0.5) * 220.0);
	float rnd = hash11(slot);
	float along = fract(r * 1.4 - TIME * (1.6 + rnd * 2.0) + rnd * 10.0);
	float thin = 1.0 - smoothstep(0.08, 0.2, abs(in_slot - 0.5));
	float streak = step(0.72, rnd) * thin * smoothstep(0.82, 1.0, along) * smoothstep(0.32, 0.7, r);
	float lines = streak * amount * 0.22;
	float edge = smoothstep(0.35, 0.95, r);
	float bst = max(boost, kick);
	vec3 add = line_color * lines + boost_color * bst * edge * (0.35 + kick * 0.5);
	float dark = vignette * smoothstep(0.45, 1.05, r);
	// Mix blending gives out = rgb * a + screen * (1 - a). Choosing
	// rgb = add / a yields out = add + screen * (1 - a): the vignette darkens
	// by `dark` and the streaks/boost glow are added on top.
	if (bst > 0.01) {
		vec2 off = SCREEN_UV - 0.5;
		// Radial motion blur: a few taps toward the centre, strongest at the
		// edges (off when blur_amount is 0, so it costs nothing then).
		vec3 base;
		float blur = blur_amount * bst * smoothstep(0.12, 0.8, length(off * aspect)) * 0.026;
		if (blur > 0.0005) {
			base = vec3(0.0);
			for (int i = 0; i < 5; i++) {
				base += texture(screen_tex, SCREEN_UV - off * blur * float(i)).rgb;
			}
			base *= 0.2;
		} else {
			base = texture(screen_tex, SCREEN_UV).rgb;
		}
		// Chromatic aberration: red and blue pushed apart along the direction
		// from the centre, scaled by boost (and the ignition kick).
		vec2 dir = off * edge * aberration * bst * (2.0 + kick * 3.0);
		vec3 ab = vec3(mix(base.r, texture(screen_tex, SCREEN_UV + dir).r, 0.7),
				base.g,
				mix(base.b, texture(screen_tex, SCREEN_UV - dir).b, 0.7));
		COLOR = vec4(ab * (1.0 - dark) + add, 1.0);
	} else {
		float a = clamp(dark + length(add) * 0.6, 0.0, 1.0);
		COLOR = vec4(add / max(a, 0.001), a);
	}
}
