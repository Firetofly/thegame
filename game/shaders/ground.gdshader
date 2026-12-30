shader_type spatial;
// Displacement: ровная сетка поднимается по карте высот прямо на видеокарте.
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"
#include "res://shaders/neon.gdshaderinc"
#include "res://shaders/rain.gdshaderinc"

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
	model_normal = vec3(0.0, 1.0, 0.0);
	to_view = MODELVIEW_NORMAL_MATRIX;
	vec2 p = VERTEX.xz;
	// Сдвигаем вершины вбок, чтобы грани не выглядели клетками
	p += (vec2(hash(p * 7.3), hash(p * 7.3 + 41.0)) - 0.5) * cell * 0.6;
	vec2 size = vec2(textureSize(relief, 0));
	vec2 uv = ((p - area.xy) / cell + 0.5) / size;
	vec4 data = textureLod(relief, uv, 0.0);
	VERTEX = vec3(p.x, data.r + ripple(p), p.y);
	model_pos = VERTEX;
	// Крутизна по соседним точкам карты высот
	float dx = textureLod(relief, uv + vec2(1.0 / size.x, 0.0), 0.0).r - textureLod(relief, uv - vec2(1.0 / size.x, 0.0), 0.0).r;
	float dz = textureLod(relief, uv + vec2(0.0, 1.0 / size.y), 0.0).r - textureLod(relief, uv - vec2(0.0, 1.0 / size.y), 0.0).r;
	slope = 1.0 - normalize(vec3(-dx, 2.0 * cell, -dz)).y;
	shade = clamp(data.g + (hash(p * 3.1) - 0.5) * 0.3, 0.0, 1.0);
}

void fragment() {
	vec4 p = pattern_at(2.0);
	vec4 cracks = pattern_at(0.0);
	// Slope masking: на ровном плитка, на склоне щебень, на круче голый бетон.
	float steep = slope + (p.w - 0.5) * 0.05;
	float to_dirt = smoothstep(0.015, 0.035, steep);
	float to_rock = smoothstep(0.05, 0.08, steep);
	// Швы плитки
	vec2 tile = abs(fract(model_pos.xz / 1.1) - 0.5);
	float seam = smoothstep(0.47, 0.49, max(tile.x, tile.y)) * (1.0 - to_dirt);
	float slab = hash(floor(model_pos.xz / 1.1));
	vec3 pave = mix(dark, light, clamp(shade * 0.6 + slab * 0.5 + (p.w - 0.5) * 0.4, 0.0, 1.0)) * (1.0 - seam * 0.55);
	ALBEDO = mix(mix(pave, dirt * mix(0.7, 1.2, p.w), to_dirt), rock * mix(0.72, 1.1, cracks.w), to_rock);
	// Лужи собираются там, где ровно
	float wet = puddle(model_pos.xz, 0.0) * (1.0 - to_dirt);
	vec3 slope_dir = mix(p.xyz * 0.3, cracks.xyz * 0.6, to_rock) * (1.0 - wet) + drops(model_pos.xz, time) * wet;
	NORMAL = bump(face_normal(VERTEX, VIEW), slope_dir, 1.0);
	ROUGHNESS = mix(0.55, 0.06, wet);
	SPECULAR = 0.5;
	ALBEDO *= 1.0 - wet * 0.55;
	EMISSION = ALBEDO * neon_at(model_pos.xz) * 1.5 + mirror(model_pos.xz, slope_dir.xz) * (0.1 + 0.55 * wet);
}
