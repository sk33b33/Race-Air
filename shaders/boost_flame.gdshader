shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Boost exhaust flame. Used on a unit cylinder (radius 1, height 1, axis
// Y, no caps): the vertex stage shapes it into a flame (narrow nozzle,
// swelling body, tapering tip, with a flicker) and the fragment stage paints
// it: a white-hot core fading to the flame colour, turbulent streaks that
// scroll toward the tip, and bright "shock diamonds" along the axis like a
// rocket exhaust. The node is scaled along Y for the flame's length.
// t = 0 at the nozzle, 1 at the tip.

group_uniforms look;
uniform vec3 flame_color : source_color = vec3(1.0, 0.5, 0.15);
uniform vec3 core_color : source_color = vec3(1.0, 0.95, 0.8);
uniform float width = 0.19;                              // metres, at the widest
uniform float core_bias : hint_range(0.0, 1.0) = 0.0;    // 1 = mostly white-hot (inner flame)
uniform float intensity : hint_range(0.0, 1.0) = 1.0;    // fades the whole flame
uniform float brightness = 1.0;                          // overall strength (the flames overlap and add up)
uniform float speed = 6.0;                               // streak scroll speed
uniform float diamonds : hint_range(0.0, 2.0) = 1.0;
group_uniforms;

varying float t;
varying float ang;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Value noise that wraps around the flame (period 6 in x) so there is no seam.
float wnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, 6.0);
	float x1 = mod(i.x + 1.0, 6.0);
	return mix(mix(hash12(vec2(x0, i.y)), hash12(vec2(x1, i.y)), f.x),
			mix(hash12(vec2(x0, i.y + 1.0)), hash12(vec2(x1, i.y + 1.0)), f.x), f.y);
}

void vertex() {
	t = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	ang = atan(VERTEX.z, VERTEX.x);
	// Radius profile: small at the nozzle, fullest about a quarter of the way
	// along, then tapering to a point.
	float prof = mix(0.45, 1.0, smoothstep(0.0, 0.22, t)) * (1.0 - smoothstep(0.3, 1.0, t));
	prof = pow(max(prof, 0.0), 0.8);
	float wob = sin(TIME * 43.0 + t * 9.0) * 0.5 + sin(TIME * 29.0 - t * 5.0) * 0.5;
	VERTEX.xz *= width * prof * (1.0 + 0.12 * wob * t);
	// The tip whips about a little.
	VERTEX.x += sin(TIME * 31.0 + t * 6.0) * 0.03 * t * t;
	VERTEX.z += cos(TIME * 27.0 + t * 5.0) * 0.03 * t * t;
}

void fragment() {
	float u = ang / 6.28318 * 6.0 + 3.0;
	float scroll = TIME * speed;
	float n1 = wnoise(vec2(u, t * 4.0 - scroll));
	float n2 = wnoise(vec2(u * 2.0 + 1.7, t * 9.0 - scroll * 1.6));
	// Turbulence breaks the flame into licking tongues: gaps open up toward
	// the tip, the root stays solid.
	float turb = smoothstep(0.18, 0.8, n1 * 0.6 + n2 * 0.4 + (1.0 - t) * 0.45);
	// Soft edges: bright in the middle of the silhouette, clear at the rim.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float middle = pow(clamp(facing, 0.0, 1.0), 2.0);
	float body = pow(1.0 - t, 1.2);
	// Colour: white-hot near the nozzle and in the core, flame colour beyond,
	// deepening to red at the tip.
	float hot = clamp(core_bias + (1.0 - smoothstep(0.0, 0.45, t)) * middle * 0.9, 0.0, 1.0);
	vec3 col = mix(flame_color * vec3(1.15, 0.9, 0.7), core_color, hot);
	col = mix(col, flame_color * vec3(1.0, 0.4, 0.3), smoothstep(0.5, 1.0, t));
	// Shock diamonds: bright beads on the axis, fading with distance.
	float dm = pow(max(sin(t * 26.0 - TIME * 2.0), 0.0), 5.0) * (1.0 - t) * (1.0 - t) * middle;
	float glow = body * turb * (0.3 + 1.4 * middle) + dm * diamonds * 1.6;
	// Values above 1 on purpose: the flame is HDR so it blooms.
	ALBEDO = col * glow * 1.7 * brightness * intensity;
	ALPHA = clamp(body * turb * (0.2 + 1.2 * middle) + dm * 0.6, 0.0, 1.0) * intensity;
}
