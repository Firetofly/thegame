shader_type spatial;
// Живые модели: кости двигают части тела. Движения лежат в текстуре bones (см. rig.gd).
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform highp sampler2D bones : filter_nearest, repeat_disable;
uniform vec3 ice_color : source_color = vec3(0.7, 0.9, 1.0);
uniform vec3 flash_color : source_color = vec3(1.0);
uniform vec3 rim_color : source_color = vec3(1.0, 0.86, 0.62);

varying float ice;
varying float flash;

vec4 bone_row(int column, float pose) {
	int row = int(pose);
	int next = min(row + 1, textureSize(bones, 0).y - 1);
	return mix(texelFetch(bones, ivec2(column, row), 0), texelFetch(bones, ivec2(column, next), 0), fract(pose));
}

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
	ice = floor(INSTANCE_CUSTOM.x) / 30.0; // насколько заморожен
	flash = fract(INSTANCE_CUSTOM.x); // вспышка от удара или заряд
	int column = int(CUSTOM0.x + 0.5) * 3;
	vec4 x = bone_row(column, INSTANCE_CUSTOM.y);
	vec4 y = bone_row(column + 1, INSTANCE_CUSTOM.y);
	vec4 z = bone_row(column + 2, INSTANCE_CUSTOM.y);
	if (INSTANCE_CUSTOM.w > 0.0) {
		x = mix(x, bone_row(column, INSTANCE_CUSTOM.z), INSTANCE_CUSTOM.w);
		y = mix(y, bone_row(column + 1, INSTANCE_CUSTOM.z), INSTANCE_CUSTOM.w);
		z = mix(z, bone_row(column + 2, INSTANCE_CUSTOM.z), INSTANCE_CUSTOM.w);
	}
	mat3 turn = transpose(mat3(x.xyz, y.xyz, z.xyz));
	to_view = MODELVIEW_NORMAL_MATRIX * turn;
	// Ледяная корка. Сдвиг зависит только от места вершины, поэтому между гранями нет щелей
	vec3 spike = normalize(VERTEX + vec3(0.001)) * step(0.45, hash(floor(VERTEX.xz * 40.0 + VERTEX.y * 90.0))) * 0.04 * ice;
	VERTEX = turn * (VERTEX + spike) + vec3(x.w, y.w, z.w);
	NORMAL = normalize(turn * NORMAL);
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = to_linear(COLOR.rgb);
	}
}

void fragment() {
	vec4 p = pattern_at(UV2.x);
	NORMAL = bump(NORMAL, p.xyz, UV2.y);
	ALBEDO = mix(COLOR.rgb * mix(0.8, 1.1, p.w), ice_color, ice * 0.42);
	METALLIC = UV.x * (1.0 - ice);
	ROUGHNESS = mix(clamp(UV.y + (0.5 - p.w) * 0.3, 0.05, 1.0), 0.12, ice);
	SPECULAR = 0.5;
	// Тёплая кромка отделяет фигуры от травы
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * clamp(NORMAL.y + 0.4, 0.0, 1.0);
	EMISSION = COLOR.rgb * (1.0 - COLOR.a) * (1.0 + flash * 2.0) + rim_color * rim * 0.22 + flash_color * flash * 0.35;
}
