shader_type spatial;
// Мокрый асфальт: разметка и бордюры светятся, лужи отражают вывески.
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"
#include "res://shaders/neon.gdshaderinc"
#include "res://shaders/rain.gdshaderinc"

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
	to_view = MODELVIEW_NORMAL_MATRIX;
	VERTEX.y += ripple(VERTEX.xz);
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = to_linear(COLOR.rgb);
	}
}

void fragment() {
	vec4 p = pattern_at(UV2.x);
	float wet = puddle(model_pos.xz, 0.1) * COLOR.a;
	NORMAL = bump(NORMAL, p.xyz * UV2.y * (1.0 - wet) + drops(model_pos.xz, time) * wet, 1.0);
	ALBEDO = COLOR.rgb * mix(0.8, 1.1, p.w) * (1.0 - wet * 0.45);
	METALLIC = UV.x;
	ROUGHNESS = mix(clamp(UV.y + (0.5 - p.w) * 0.3, 0.05, 1.0), 0.07, wet);
	SPECULAR = 0.5;
	EMISSION = COLOR.rgb * (1.0 - COLOR.a) * 1.6 + ALBEDO * neon_at(model_pos.xz) * 1.1 + mirror(model_pos.xz, p.xz * 0.2) * (0.05 + 0.35 * wet) * COLOR.a;
}
