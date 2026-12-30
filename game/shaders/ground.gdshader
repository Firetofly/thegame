shader_type spatial;
// Displacement: ровная сетка поднимается по карте высот прямо на видеокарте.
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D relief : filter_linear, repeat_disable; // r: высота, g: оттенок
uniform vec4 area; // x, z, ширина, глубина в метрах
uniform float cell = 0.4;
uniform vec3 dark : source_color;
uniform vec3 light : source_color;
uniform vec3 dirt : source_color;
uniform vec3 rock : source_color;

varying float slope; // 0 ровно, 1 отвесно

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
	// Крутизна по соседним точкам карты высот
	vec2 uv = ((p - area.xy) / cell + 0.5) / size;
	float dx = textureLod(relief, uv + vec2(1.0 / size.x, 0.0), 0.0).r - textureLod(relief, uv - vec2(1.0 / size.x, 0.0), 0.0).r;
	float dz = textureLod(relief, uv + vec2(0.0, 1.0 / size.y), 0.0).r - textureLod(relief, uv - vec2(0.0, 1.0 / size.y), 0.0).r;
	slope = 1.0 - normalize(vec3(-dx, 2.0 * cell, -dz)).y;
	shade = clamp(data.g + (hash(p * 3.1) - 0.5) * 0.3, 0.0, 1.0);
}

void fragment() {
	vec4 p = pattern_at(2.0);
	vec4 cracks = pattern_at(0.0);
	// Slope masking: трава держится на ровном, на склоне проступает земля, на круче голый камень.
	// Узор сдвигает границу, поэтому она рваная, а не ровной линией.
	float steep = slope + (p.w - 0.5) * 0.07;
	float to_dirt = smoothstep(0.035, 0.07, steep);
	float to_rock = smoothstep(0.09, 0.13, steep);
	vec3 slope_dir = mix(p.xyz * 0.35, cracks.xyz * 0.7, to_rock);
	NORMAL = bump(face_normal(VERTEX, VIEW), slope_dir, 1.0);
	vec3 grass = mix(dark, light, clamp(shade + (p.w - 0.5) * 0.6, 0.0, 1.0));
	ALBEDO = mix(mix(grass, dirt * mix(0.8, 1.15, p.w), to_dirt), rock * mix(0.72, 1.1, cracks.w), to_rock);
	ROUGHNESS = mix(0.92, 0.78, to_rock);
	SPECULAR = 0.15;
}
