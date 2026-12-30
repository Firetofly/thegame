shader_type spatial;
// Displacement: ровная сетка поднимается по карте высот прямо на видеокарте.
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D relief : filter_linear, repeat_disable; // r: высота, g: оттенок
uniform vec4 area; // x, z, ширина, глубина в метрах
uniform float cell = 0.4;
uniform vec3 dark : source_color;
uniform vec3 light : source_color;

varying flat float shade;

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
	to_view = MODELVIEW_NORMAL_MATRIX;
	vec2 p = VERTEX.xz;
	// Сдвигаем вершины вбок, чтобы грани не выглядели клетками
	p += (vec2(hash(p * 7.3), hash(p * 7.3 + 41.0)) - 0.5) * cell * 0.6;
	vec2 size = vec2(textureSize(relief, 0));
	vec4 data = textureLod(relief, ((p - area.xy) / cell + 0.5) / size, 0.0);
	VERTEX = vec3(p.x, data.r + ripple(p), p.y);
	model_pos = VERTEX;
	model_normal = vec3(0.0, 1.0, 0.0);
	shade = clamp(data.g + (hash(p * 3.1) - 0.5) * 0.3, 0.0, 1.0);
}

void fragment() {
	vec4 p = pattern_at(2.0);
	NORMAL = bump(face_normal(VERTEX, VIEW), p.xyz, 0.35);
	ALBEDO = mix(dark, light, clamp(shade + (p.w - 0.5) * 0.6, 0.0, 1.0));
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
}
