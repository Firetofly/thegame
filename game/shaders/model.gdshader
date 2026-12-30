shader_type spatial;
// Башни, замок, снаряды и осколки: обычный PBR без displacement.
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
	to_view = MODELVIEW_NORMAL_MATRIX;
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = to_linear(COLOR.rgb);
	}
}

void fragment() {
	vec4 p = pattern_at(UV2.x);
	NORMAL = bump(NORMAL, p.xyz, UV2.y);
	ALBEDO = COLOR.rgb * mix(0.8, 1.1, p.w);
	METALLIC = UV.x;
	ROUGHNESS = clamp(UV.y + (0.5 - p.w) * 0.3, 0.05, 1.0);
	SPECULAR = 0.5;
	EMISSION = COLOR.rgb * (1.0 - COLOR.a);
}
