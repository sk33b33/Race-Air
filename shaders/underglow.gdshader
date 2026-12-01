shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Underglow: a flat glow lying on the floor around the whole car. The
// footprint is a rounded rectangle (the car's outline seen from above);
// the light is brightest just outside it and fades smoothly outward, with
// a thin brighter edge line so the shape reads. Drawn on a flat quad.

group_uniforms look;
uniform vec3 glow_color : source_color = vec3(0.1, 0.6, 1.0);
uniform float energy = 1.0;                     // overall strength (boost raises it)
uniform vec2 half_size = vec2(0.95, 2.0);       // metres: half width / half length of the car footprint
uniform float corner = 0.75;                    // footprint corner radius, metres
uniform float reach = 1.3;                      // metres the glow spreads beyond the footprint
group_uniforms;

varying vec2 local_xz;

void vertex() {
	local_xz = VERTEX.xz;
}

// Signed distance to a rounded rectangle (negative inside).
float rbox(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	float d = rbox(local_xz, half_size, corner);
	float outer = exp(-max(d, 0.0) / (reach * 0.42)) * (1.0 - smoothstep(reach * 0.9, reach * 1.9, max(d, 0.0)));
	float inner = 0.35 + 0.65 * smoothstep(-0.9, 0.0, d);            // dimmer right under the body
	float edge = exp(-pow((d - 0.08) / 0.09, 2.0));                  // thin bright outline
	float shimmer = 0.94 + 0.06 * sin(TIME * 2.2 + local_xz.y * 1.7);
	float a = (outer * inner * 0.9 + edge * 0.55) * shimmer;
	ALBEDO = glow_color * a * energy;
	ALPHA = clamp(a, 0.0, 1.0);
}
