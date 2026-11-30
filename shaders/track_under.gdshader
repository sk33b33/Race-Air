shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always;
// Underside of the glass deck: what's behind shows through (refracted),
// with structural ribs, a centre light strip and lit skirt edges.
// UV.x = 0..1 across (skirts at 0 and 1), UV.y = metres along the track.

uniform vec3 glass_tint : source_color = vec3(0.5, 0.65, 1.0);
uniform float transmission : hint_range(0.0, 1.0) = 0.6;
uniform vec3 light_color : source_color = vec3(0.1, 0.85, 1.0);
// Build variant: with NO_REFRACTION defined (Graphics: glass refraction off)
// there is no screen-texture read at all, so no full-screen copy is made;
// the glass is ordinary alpha-blended instead (much cheaper on phones).
#ifndef NO_REFRACTION
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
#endif

void fragment() {
	float rib = step(0.9, fract(UV.y / 5.0));
	float strip = 1.0 - smoothstep(0.004, 0.01, abs(UV.x - 0.5));
	float skirt = step(UV.x, 0.081) + step(0.919, UV.x);
	float skirt_line = skirt * step(0.5, fract(UV.y / 3.0));
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - facing, 3.0);
#ifdef NO_REFRACTION
	vec3 behind = vec3(0.0);
#else
	vec3 behind = textureLod(screen_tex, SCREEN_UV + NORMAL.xy * 0.015, 1.2).rgb;
#endif
	ALBEDO = vec3(0.03, 0.035, 0.06) * (1.0 + rib);
	METALLIC = 0.0;
	ROUGHNESS = 0.1;
	SPECULAR = 0.8;
	EMISSION = behind * glass_tint * transmission * (1.0 - rib * 0.6) * (1.0 - fres * 0.6)
			+ vec3(0.4, 0.55, 0.9) * fres * 0.3
			+ light_color * (strip * 3.0 + skirt_line * 0.6);
#ifdef NO_REFRACTION
	ALPHA = clamp(0.4 + strip + rib * 0.3, 0.0, 1.0);
#else
	ALPHA = 1.0;   // the shader draws what's behind itself (refraction)
#endif
}
