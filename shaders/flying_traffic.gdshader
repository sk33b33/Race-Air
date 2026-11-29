shader_type spatial;
render_mode unshaded;
// Flying traffic animated entirely on the GPU. Each MultiMesh instance is a
// small craft orbiting the city: INSTANCE_CUSTOM = (r: radius, g: height,
// b: angular speed in rad/s (sign = direction), a: phase). Front of the mesh is local -Z: white headlights;
// back is red tail lights; the body glows in the instance colour.

uniform vec3 center = vec3(85.0, 0.0, -50.0);

varying float local_z;
varying vec3 tint;

void vertex() {
	local_z = VERTEX.z;
	tint = COLOR.rgb;
	float r = INSTANCE_CUSTOM.r;
	float a = INSTANCE_CUSTOM.a + TIME * INSTANCE_CUSTOM.b;
	vec3 pos = center + vec3(cos(a) * r, INSTANCE_CUSTOM.g, sin(a) * r);
	// Heading: tangent of the circle (direction depends on the speed sign).
	float s = sign(INSTANCE_CUSTOM.b);
	vec3 fwd = normalize(vec3(-sin(a), 0.0, cos(a)) * s);
	vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
	vec3 v = VERTEX;
	// Gentle bank into the turn and a little bob.
	pos.y += sin(TIME * 0.7 + INSTANCE_CUSTOM.a * 5.0) * 1.5;
	vec3 world = pos + right * v.x + vec3(0.0, 1.0, 0.0) * v.y - fwd * v.z;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	float head = smoothstep(-1.9, -2.4, local_z);
	float tail = smoothstep(1.9, 2.4, local_z);
	ALBEDO = tint * 0.6 + vec3(1.0, 0.95, 0.85) * head * 3.0 + vec3(1.0, 0.1, 0.15) * tail * 3.0;
}
