shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;
// Underside of the road deck: dark plated metal with structural ribs and a
// centre light strip, seen from below and when flying over the gap.
// UV.x = 0..1 across (skirts at 0 and 1), UV.y = metres along the track.

uniform vec3 plate_color : source_color = vec3(0.05, 0.055, 0.08);
uniform vec3 light_color : source_color = vec3(0.1, 0.85, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.4;

void fragment() {
	float rib = step(0.9, fract(UV.y / 5.0));
	float strip = 1.0 - smoothstep(0.004, 0.01, abs(UV.x - 0.5));
	float skirt = step(UV.x, 0.081) + step(0.919, UV.x);
	float skirt_line = skirt * step(0.5, fract(UV.y / 3.0));
	ALBEDO = plate_color * (1.0 - rib * 0.4);
	METALLIC = 0.8;
	ROUGHNESS = 0.45;
	EMISSION = light_color * (strip * 3.0 + skirt_line * 0.6);
	ALPHA = clamp(opacity + strip + skirt_line * 0.5 + rib * 0.3, 0.0, 1.0);
}
