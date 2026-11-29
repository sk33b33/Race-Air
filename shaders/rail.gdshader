shader_type spatial;
render_mode unshaded;
// Barrier top rail: bright neon tube with light pulses racing along it.

uniform vec3 color : source_color = vec3(0.1, 0.9, 1.0);
uniform float energy = 2.6;
uniform float pulse_speed = 60.0;   // metres per second
uniform float pulse_spacing = 70.0; // metres between pulses

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Pulses travel in world space; a cheap along-track proxy is x + z.
	float s = (world_pos.x - world_pos.z);
	float pulse = smoothstep(0.85, 1.0, fract((s + TIME * pulse_speed) / pulse_spacing));
	ALBEDO = color * (energy + pulse * 4.0);
}
