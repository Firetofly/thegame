shader_type spatial;
// Башни, ядро, снаряды и осколки: обычный PBR, движется только ткань.
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"
#include "res://shaders/neon.gdshaderinc"

varying vec3 world;

void vertex() {
	// Ткань полощется: CUSTOM0.y растёт от древка к свободному краю
	if (CUSTOM0.y > 0.0) {
		vec3 spot = NODE_POSITION_WORLD;
		float wave = sin(time * 7.0 + spot.x * 3.0 + spot.z - CUSTOM0.y * 5.0) + 0.4 * sin(time * 11.0 - CUSTOM0.y * 8.0);
		VERTEX += NORMAL * sign(NORMAL.z + NORMAL.x * 0.01) * wave * CUSTOM0.y * 0.07;
		VERTEX.y -= CUSTOM0.y * CUSTOM0.y * 0.05;
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	EMISSION = COLOR.rgb * (1.0 - COLOR.a) * 1.6 + ALBEDO * neon_on(world) * 1.2;
}
