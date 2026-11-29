shader_type spatial;
render_mode unshaded, cull_disabled;
// Animated holographic ad screens on building faces (abstract, original
// patterns). INSTANCE_CUSTOM.rgb = tint, .a = pattern selector + seed.

varying vec4 custom;

void vertex() {
	custom = INSTANCE_CUSTOM;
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
	ALBEDO = custom.rgb * (0.12 + p * 1.6 + frame * 1.2) * scan;
}
