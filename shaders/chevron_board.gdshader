shader_type spatial;
render_mode unshaded, cull_disabled;
// Corner warning board: chevrons sweeping in the turn direction.
// INSTANCE_CUSTOM.r = direction (+1 / -1), .g = phase offset.

uniform vec3 color : source_color = vec3(1.0, 0.55, 0.08);
uniform vec3 frame_color : source_color = vec3(0.05, 0.05, 0.08);
uniform float speed = 1.6;

varying vec4 custom;

void vertex() {
	custom = INSTANCE_CUSTOM;
}

void fragment() {
	float dir = custom.r < 0.5 ? -1.0 : 1.0;
	vec2 uv = UV;
	float x = uv.x * 6.0 * dir;                 // 6 chevrons per board
	float v = abs(uv.y - 0.5) * 2.0;            // 0 at the middle line, 1 at edges
	// x grows in the driving direction: the tip (v = 0) leads, arms trail.
	float c = fract(x + v * 0.45 - TIME * speed - custom.g);
	float on = step(0.5, c);
	float border = step(0.42, max(abs(uv.x - 0.5) * 0.98, abs(uv.y - 0.5)));
	vec3 col = mix(frame_color, color * (0.3 + on * 1.7), 1.0 - border * 0.85);
	ALBEDO = col;
}
