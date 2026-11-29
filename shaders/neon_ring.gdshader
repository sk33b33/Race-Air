shader_type spatial;
render_mode unshaded;
// Corkscrew tunnel ring: bright band with a light wave rolling along the
// tunnel. INSTANCE_CUSTOM.r = position along the tunnel (0..1), .g = colour mix.

uniform vec3 color_a : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 color_b : source_color = vec3(1.0, 0.3, 0.8);
uniform float energy = 2.0;

varying vec4 custom;

void vertex() {
	custom = INSTANCE_CUSTOM;
}

void fragment() {
	float wave = smoothstep(0.75, 1.0, fract(custom.r * 3.0 - TIME * 0.8));
	vec3 col = mix(color_a, color_b, custom.g);
	ALBEDO = col * energy * (0.6 + wave * 2.5);
}
