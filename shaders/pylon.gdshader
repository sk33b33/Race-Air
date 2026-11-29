shader_type spatial;
// Support pylon: dark metal column with glowing vertical seams and bands.

uniform vec3 metal_color : source_color = vec3(0.05, 0.05, 0.08);
uniform vec3 glow_color : source_color = vec3(0.6, 0.25, 1.0);

varying vec3 world_pos;
varying vec3 obj_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	obj_pos = VERTEX;
}

void fragment() {
	float ang = atan(obj_pos.z, obj_pos.x);
	float seam = smoothstep(0.06, 0.0, abs(fract(ang / 6.28318 * 4.0) - 0.5) - 0.44);
	float band = step(0.94, fract(world_pos.y / 9.0));
	float fade = smoothstep(-40.0, -10.0, world_pos.y);
	ALBEDO = metal_color;
	METALLIC = 0.85;
	ROUGHNESS = 0.3;
	EMISSION = glow_color * (seam * 1.5 * fade + band * 2.0);
}
