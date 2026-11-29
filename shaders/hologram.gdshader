shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
// Holographic sign panel: scanlines, edge frame and a slow flicker.

group_uniforms look;
uniform vec3 tint : source_color = vec3(0.1, 0.85, 1.0);
uniform float intensity = 0.7;
uniform float scan_density = 90.0;
group_uniforms;

void fragment() {
	vec2 uv = UV;
	float scan = 0.55 + 0.45 * sin((uv.y + TIME * 0.05) * scan_density);
	float edge = 1.0 - smoothstep(0.0, 0.02, min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y) * 4.0));
	float sweep = smoothstep(0.04, 0.0, abs(fract(uv.x - TIME * 0.12) - 0.5) - 0.45);
	float flicker = 0.9 + 0.1 * sin(TIME * 23.0) * sin(TIME * 7.0);
	ALBEDO = tint * (0.18 * scan + edge * 2.0 + sweep * 0.4) * intensity * flicker;
}
