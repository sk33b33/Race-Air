shader_type spatial;
// Trapdoor panel: dark glass with amber hazard stripes along its edges and a
// glowing seam. `warn` (0..1) pulses the stripes red before it opens.
// UV: x across the door (0 = hinge, 1 = inner edge), y along the road.

group_uniforms look;
uniform vec3 stripe_color : source_color = vec3(1.0, 0.65, 0.1);
uniform vec3 warn_color : source_color = vec3(1.0, 0.12, 0.1);
uniform vec3 body_color : source_color = vec3(0.08, 0.09, 0.14);
uniform float warn : hint_range(0.0, 1.0) = 0.0;
uniform float stripe_count = 14.0;      // diagonal stripes along the door
group_uniforms;

void fragment() {
	vec2 uv = UV;
	// Diagonal stripes in a border band (hinge side and both ends) plus the
	// inner edge where the two doors meet.
	float border = max(step(uv.x, 0.12), max(step(0.9, uv.x), max(step(uv.y, 0.08), step(0.92, uv.y))));
	float stripes = step(0.5, fract((uv.x * 0.6 + uv.y) * stripe_count));
	float seam = 1.0 - smoothstep(0.0, 0.03, 1.0 - uv.x);
	float pulse = 0.5 + 0.5 * sin(TIME * 14.0);
	vec3 col = mix(stripe_color, warn_color, warn);
	ALBEDO = body_color;
	METALLIC = 0.6;
	ROUGHNESS = 0.25;
	EMISSION = col * (border * stripes * (1.2 + warn * 2.5 * pulse) + seam * (1.5 + warn * 3.0 * pulse));
}
