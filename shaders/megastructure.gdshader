shader_type spatial;
// Distant megastructure spire: dark hull with storeys of lit windows (sparse,
// by height and angle around the spire), glowing accent bands and vertical
// edge seams, so the silhouettes read through the haze.

group_uniforms look;
uniform vec3 hull_color : source_color = vec3(0.03, 0.028, 0.055);
uniform vec3 accent : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 window_color : source_color = vec3(1.0, 0.8, 0.55);
uniform float seed = 0.0;
group_uniforms;

varying vec3 local_pos;

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float ang = atan(local_pos.z, local_pos.x) / 6.28318 + 0.5;    // 0..1 around
	float y = local_pos.y;
	vec2 cell = floor(vec2(ang * 90.0, y / 7.0));
	vec2 f = fract(vec2(ang * 90.0, y / 7.0));
	float lit = step(0.72, h21(cell + seed * 31.0)) * step(0.2, f.x) * step(f.x, 0.8) * step(0.25, f.y) * step(f.y, 0.7);
	float band = step(0.985, fract(y / 60.0 + seed));
	float seam = 1.0 - smoothstep(0.0, 0.004, abs(fract(ang * 6.0) - 0.5) - 0.495);
	float top_fade = smoothstep(-0.5, 0.5, y / 400.0);
	ALBEDO = hull_color;
	METALLIC = 0.6;
	ROUGHNESS = 0.3;
	EMISSION = window_color * lit * 1.6 + accent * (band * 3.0 + seam * 1.2 * top_fade);
}
