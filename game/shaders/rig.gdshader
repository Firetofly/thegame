shader_type spatial;
// Живые модели: кости двигают части тела. Движения лежат в текстуре bones (см. rig.gd).
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"
#include "res://shaders/neon.gdshaderinc"

uniform highp sampler2D bones : filter_nearest, repeat_disable;
uniform vec3 shock_color : source_color = vec3(0.35, 0.75, 1.0);
uniform vec3 flash_color : source_color = vec3(1.0);
uniform float lift = 1.5; // фигуры чуть светлее улицы, иначе ночью их не видно
uniform vec3 rim_color : source_color = vec3(0.45, 0.7, 1.0);

varying float shock;
varying vec3 world;
varying float flash;

vec4 bone_row(int column, float pose) {
	int row = int(pose);
	int next = min(row + 1, textureSize(bones, 0).y - 1);
	return mix(texelFetch(bones, ivec2(column, row), 0), texelFetch(bones, ivec2(column, next), 0), fract(pose));
}

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
	shock = floor(INSTANCE_CUSTOM.x) / 30.0; // насколько сбит электромагнитным импульсом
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
	VERTEX = turn * VERTEX + vec3(x.w, y.w, z.w);
	// Помехи: сбитый импульсом враг дёргается слоями, как плохая картинка
	float beat = floor(time * 14.0);
	float jump = hash(vec2(floor(VERTEX.y * 7.0), beat)) - 0.5;
	VERTEX.x += jump * step(0.55, hash(vec2(beat, 3.0))) * 0.16 * shock;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(turn * NORMAL);
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = to_linear(COLOR.rgb);
	}
}

void fragment() {
	vec4 p = pattern_at(UV2.x);
	NORMAL = bump(NORMAL, p.xyz, UV2.y);
	ALBEDO = COLOR.rgb * mix(0.8, 1.1, p.w) * lift;
	METALLIC = UV.x;
	ROUGHNESS = clamp(UV.y + (0.5 - p.w) * 0.3, 0.05, 1.0);
	SPECULAR = 0.5;
	// Разряды ползут по корпусу тонкими молниями
	float path = texture(detail_grain, model_pos.xy * 0.9 + vec2(model_pos.z, floor(time * 11.0) * 0.37)).b;
	float arc = smoothstep(0.045, 0.0, abs(path - 0.5)) * shock;
	// Холодная кромка отделяет фигуры от тёмной улицы
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2) * clamp(NORMAL.y + 0.4, 0.0, 1.0);
	EMISSION = COLOR.rgb * (1.0 - COLOR.a) * (1.7 + flash * 2.0) * (1.0 - shock * 0.5) + rim_color * rim * 1.1 + flash_color * flash * 0.35
		+ shock_color * (arc * 1.8 + shock * 0.12) + ALBEDO * neon_on(world) * 1.2;
}
