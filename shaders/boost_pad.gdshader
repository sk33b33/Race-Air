shader_type spatial;
render_mode unshaded, cull_disabled;
// Animated chevrons pointing along -Z (the driving direction).
// PlaneMesh UV.y grows toward +Z, so the tip is at smaller UV.y and the
// arms trail toward larger UV.y; the stripes also travel toward -Z.

uniform vec3 color : source_color = vec3(1.0, 0.55, 0.08);

void fragment() {
	vec2 uv = UV;
	float chevron = fract(uv.y * 3.0 - abs(uv.x - 0.5) * 1.5 + TIME * 2.0);
	float on = step(0.55, chevron);
	float border = step(0.45, max(abs(uv.x - 0.5), abs(uv.y - 0.5)));
	float pulse = 0.85 + 0.15 * sin(TIME * 6.0 - uv.y * 9.0);
	ALBEDO = color * (0.12 + on * 0.9 + border * 0.8) * pulse;
}
