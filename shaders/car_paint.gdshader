shader_type spatial;
// Car body paint: metallic clear-coat base with a colour-shifting fresnel
// rim, a glowing centre stripe and a glowing side livery line.
// Livery is placed from the mesh's local position, so no UVs are needed.

group_uniforms paint;
uniform vec3 paint_color : source_color = vec3(0.1, 0.85, 1.0);
uniform vec3 shift_color : source_color = vec3(0.35, 0.1, 0.9);
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.75;
uniform float roughness_amount : hint_range(0.0, 1.0) = 0.22;
group_uniforms livery;
uniform vec3 accent_color : source_color = vec3(1.0, 1.0, 1.0);
uniform float accent_energy : hint_range(0.0, 10.0) = 3.0;
uniform float stripe_half_width = 0.12;
group_uniforms;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	// Fresnel term: 0 facing the camera, 1 at grazing angles.
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 base = mix(paint_color, shift_color, fres * 0.6);
	// Centre stripe only on the upper surface.
	float stripe = (1.0 - smoothstep(stripe_half_width - 0.02, stripe_half_width, abs(local_pos.x)))
			* step(0.12, local_pos.y);
	// Thin side line at the waist of the body.
	float side = (1.0 - smoothstep(0.02, 0.035, abs(local_pos.y - 0.02))) * step(0.7, abs(local_pos.x));
	float livery = max(stripe, side);
	ALBEDO = mix(base * 0.85, accent_color, livery);
	METALLIC = metallic_amount;
	ROUGHNESS = roughness_amount;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.05;
	EMISSION = accent_color * livery * accent_energy + paint_color * fres * 0.25;
}
