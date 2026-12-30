shader_type spatial;
// Displacement тела: шаги ног и ледяная корка, если враг замедлен.
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform vec3 ice_color : source_color = vec3(0.7, 0.9, 1.0);
uniform float hip = 0.35; // всё, что ниже, шагает
uniform float stride = 0.2;
uniform bool four_legs = false;

varying float ice;

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
	to_view = MODELVIEW_NORMAL_MATRIX;
	ice = INSTANCE_CUSTOM.x; // насколько заморожен
	float phase = INSTANCE_CUSTOM.y; // растёт с пройденным путём
	vec3 from = VERTEX - vec3(0.0, 0.4, 0.0);
	float leg = clamp((hip - VERTEX.y) / hip, 0.0, 1.0);
	float pair = VERTEX.z > 0.0 ? 0.0 : PI;
	if (four_legs && VERTEX.x < 0.0) {
		pair += PI;
	}
	VERTEX.x += sin(phase + pair) * leg * stride;
	VERTEX.y += max(0.0, cos(phase + pair)) * leg * stride * 0.5;
	// Сдвиг зависит только от места вершины, поэтому между гранями нет щелей
	VERTEX += normalize(from + vec3(0.001)) * step(0.45, hash(floor(VERTEX.xz * 40.0 + VERTEX.y * 90.0))) * 0.06 * ice;
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = to_linear(COLOR.rgb);
	}
}

void fragment() {
	vec4 p = pattern_at(UV2.x);
	NORMAL = bump(face_normal(VERTEX, VIEW), p.xyz, UV2.y);
	ALBEDO = mix(COLOR.rgb * mix(0.8, 1.1, p.w), ice_color, ice * 0.6);
	METALLIC = UV.x * (1.0 - ice);
	ROUGHNESS = mix(clamp(UV.y + (0.5 - p.w) * 0.3, 0.05, 1.0), 0.12, ice);
	SPECULAR = 0.5;
}
