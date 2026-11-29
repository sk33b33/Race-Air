shader_type spatial;
render_mode unshaded;
// Blinking red roof beacon; each instance blinks with its own phase.

uniform vec3 color : source_color = vec3(1.0, 0.1, 0.12);
uniform float rate = 1.1;

varying float phase;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	phase = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float blink = smoothstep(0.0, 0.1, fract(TIME * rate + phase)) * (1.0 - smoothstep(0.3, 0.45, fract(TIME * rate + phase)));
	ALBEDO = color * (0.15 + blink * 6.0);
}
