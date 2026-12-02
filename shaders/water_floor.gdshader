shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Night-harbour water (Chrome Docklands): near-black, glassy, with procedural
// ripples (a normal map built from summed waves) so screen-space reflections
// (High) and the sky probe break up realistically. A cheap fake keeps Low
// presets looking right: a fresnel sheen of the sky, and long glints that
// stretch toward the camera like reflected lamps and neon, tinted cyan /
// orange. Fades into the mist with distance.

group_uniforms look;
uniform vec3 deep_color : source_color = vec3(0.006, 0.02, 0.035);
uniform vec3 sheen_color : source_color = vec3(0.07, 0.16, 0.26);
uniform vec3 glint_a : source_color = vec3(0.2, 0.9, 1.0);
uniform vec3 glint_b : source_color = vec3(1.0, 0.55, 0.15);
uniform float ripple_strength = 0.55;
uniform float glint_strength = 1.0;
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

// Water height: a few crossing sine swells plus fine noise ripples.
float height(vec2 p) {
	float t = TIME;
	float h = sin(p.x * 0.11 + t * 0.7) * 0.5 + sin(p.y * 0.09 - t * 0.55 + p.x * 0.03) * 0.5;
	h += (vn(p * 0.35 + vec2(t * 0.25, -t * 0.2)) - 0.5) * 0.9;
	h += (vn(p * 1.1 + vec2(-t * 0.5, t * 0.35)) - 0.5) * 0.35;
	return h;
}

void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = w.xz;
	float dist = length(w - CAMERA_POSITION_WORLD);
	// Ripples flatten with distance (no shimmering in the far field).
	float k = ripple_strength * (1.0 - smoothstep(250.0, 1400.0, dist));
	float e = 0.4;
	float h0 = height(p);
	float hx = height(p + vec2(e, 0.0));
	float hz = height(p + vec2(0.0, e));
	vec3 nw = normalize(vec3((h0 - hx) / e * k, 1.0, (h0 - hz) / e * k));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);

	float fres = pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = deep_color;
	METALLIC = 0.2;
	ROUGHNESS = 0.045;
	SPECULAR = 0.9;
	// Glints: noise stretched along the view direction (reflections of lights
	// on rippled water are long vertical streaks).
	vec2 vd = normalize(CAMERA_POSITION_WORLD.xz - w.xz + vec2(1e-3));
	vec2 perp = vec2(-vd.y, vd.x);
	float u = dot(p, vd);
	float v = dot(p, perp);
	float g1 = vn(vec2(v * 0.7, u * 0.045 + h0 * 0.9));
	float g2 = vn(vec2(v * 1.7 + 5.0, u * 0.06 + h0 * 1.4));
	float streak = pow(smoothstep(0.78, 1.0, g1), 3.0) + pow(smoothstep(0.82, 1.0, g2), 3.0) * 0.7;
	float which = step(0.5, vn(vec2(floor(v * 0.7 * 0.6), 3.0)));
	vec3 gcol = mix(glint_a, glint_b, which);
	float far = smoothstep(60.0, 220.0, dist) * (1.0 - smoothstep(900.0, 2200.0, dist));
	EMISSION = sheen_color * fres * 1.6 + gcol * streak * far * glint_strength * 1.8;
}
