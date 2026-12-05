shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// A swirling portal disc. UV is 0..1 across a square quad; the disc fills it.
// Additive and unshaded: no screen-texture read, so it is cheap on phones.

group_uniforms portal;
uniform vec3 color : source_color = vec3(0.2, 0.8, 1.0);
uniform vec3 color_core : source_color = vec3(1.0, 1.0, 1.0);
uniform float arms : hint_range(1.0, 8.0) = 4.0;        // spiral arms
uniform float twist : hint_range(0.0, 30.0) = 12.0;     // how tightly the arms wind
uniform float speed : hint_range(0.0, 10.0) = 3.0;      // rotation speed
uniform float intensity : hint_range(0.0, 4.0) = 1.6;
uniform float flash : hint_range(0.0, 3.0) = 0.0;        // extra brightness when a car goes through

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	float a = atan(p.y, p.x);
	// Logarithmic-style spiral: bands follow angle * arms + r * twist, drifting inwards over time.
	float band = 0.5 + 0.5 * sin(a * arms + r * twist - TIME * speed);
	band = pow(band, 2.0);
	// Bright rim, dark-ish hollow centre that glows white at the very middle.
	float rim = smoothstep(0.78, 0.95, r) * (1.0 - smoothstep(0.95, 1.0, r));
	float core = 1.0 - smoothstep(0.0, 0.35, r);
	float body = band * (1.0 - smoothstep(0.7, 1.0, r)) * 0.8;
	vec3 col = color * (body + rim * 1.5) + color_core * core * 0.8;
	ALBEDO = col * (intensity + flash);
	ALPHA = clamp(body + rim + core, 0.0, 1.0);
}
