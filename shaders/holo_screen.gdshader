shader_type spatial;
render_mode unshaded, cull_disabled;
// Animated holographic ad screens on building faces. Each screen cycles
// between the RACE AIR logo and an abstract pattern, with a short glitch at
// the switch. INSTANCE_CUSTOM.rgb = tint, .a = pattern selector + seed.

group_uniforms logo;
uniform sampler2D logo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float logo_aspect = 3.05;          // width / height of the logo image
uniform float cycle = 14.0;                // seconds for logo + pattern
uniform float logo_share : hint_range(0.0, 1.0) = 0.65;  // part of the cycle showing the logo
uniform float logo_energy = 1.25;
group_uniforms;

varying vec4 custom;
varying float screen_aspect;   // screen width / height (instances are scaled quads)

void vertex() {
	custom = INSTANCE_CUSTOM;
	screen_aspect = length(MODEL_MATRIX[0].xyz) / max(length(MODEL_MATRIX[1].xyz), 0.001);
}

// The logo fitted (letterboxed) into the screen; alpha = inside the logo.
vec4 logo(vec2 uv, float aspect) {
	// Fit by width, centred vertically; shrink if the screen is wider than the logo.
	vec2 p = uv - 0.5;
	float s = aspect < logo_aspect ? 0.92 : 0.92 * logo_aspect / aspect;
	p.x /= s;
	p.y = p.y * logo_aspect / (s * aspect);
	vec2 luv = p + 0.5;
	float inside = step(0.0, luv.x) * step(luv.x, 1.0) * step(0.0, luv.y) * step(luv.y, 1.0);
	return vec4(texture(logo_tex, clamp(luv, 0.0, 1.0)).rgb, inside);
}

float hash(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	vec2 uv = UV;
	float seed = custom.a * 10.0;
	int kind = int(floor(custom.a * 4.0));
	float t = TIME + seed * 3.0;
	float p = 0.0;
	if (kind == 0) {         // scrolling bars
		p = step(0.5, fract(uv.x * 6.0 - t * 0.6)) * 0.6 + step(0.92, fract(uv.y * 10.0 + t)) * 0.4;
	} else if (kind == 1) {  // pulsing rings
		float d = length(uv - 0.5);
		p = smoothstep(0.03, 0.0, abs(fract(d * 5.0 - t * 0.8) - 0.5) - 0.2);
	} else if (kind == 2) {  // waveform
		float w = 0.5 + 0.3 * sin(uv.x * 18.0 + t * 3.0) * sin(uv.x * 5.0 - t);
		p = smoothstep(0.04, 0.0, abs(uv.y - w)) + 0.15;
	} else {                 // equaliser blocks
		float col = floor(uv.x * 12.0);
		float h = 0.3 + 0.6 * hash(col + floor(t * 4.0) * 13.0);
		p = step(uv.y, h) * step(0.15, fract(uv.x * 12.0)) * step(0.2, fract(uv.y * 14.0));
	}
	float scan = 0.85 + 0.15 * sin(uv.y * 220.0);
	float frame = step(0.46, max(abs(uv.x - 0.5), abs(uv.y - 0.5)));
	vec3 pattern = custom.rgb * (0.12 + p * 1.6 + frame * 1.2) * scan;
	// Logo phase of the cycle (offset per screen), with a glitchy cut.
	float ph = fract(TIME / cycle + custom.a * 7.31);
	float show = step(ph, logo_share);
	float edge_t = min(min(ph, 1.0 - ph), abs(ph - logo_share)) * cycle;    // seconds from a switch
	float glitch = 1.0 - smoothstep(0.0, 0.25, edge_t);
	vec2 guv = uv;
	guv.x += glitch * (hash(floor(uv.y * 24.0) + floor(TIME * 30.0)) - 0.5) * 0.15;
	vec4 lg = logo(guv, screen_aspect);
	vec3 logo_col = mix(custom.rgb * 0.05, lg.rgb * logo_energy, lg.a) * scan + custom.rgb * frame * 1.2;
	ALBEDO = mix(pattern, logo_col, show);
}
