shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Thin drifting haze between the elevated track and the city floor: two
// scrolling noise layers, faded with distance from the camera.

uniform vec3 color : source_color = vec3(0.35, 0.12, 0.55);
uniform float density = 0.09;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = wp.xz / 90.0;
	float n = vnoise(p + vec2(TIME * 0.02, 0.0)) * 0.6 + vnoise(p * 2.3 - vec2(0.0, TIME * 0.03)) * 0.4;
	float cloud = smoothstep(0.45, 0.85, n);
	float fade = 1.0 - smoothstep(250.0, 1200.0, length(wp.xz - CAMERA_POSITION_WORLD.xz));
	ALBEDO = color * cloud * density * fade;
}
