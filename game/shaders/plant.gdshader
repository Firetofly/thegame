shader_type spatial;
// Displacement ветром: чем выше вершина над землёй, тем сильнее её отклоняет.
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform float sway = 0.05;

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
	to_view = MODELVIEW_NORMAL_MATRIX;
	vec2 root = MODEL_MATRIX[3].xz;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float up = max(0.0, VERTEX.y);
	float gust = 0.6 + 0.4 * sin(time * 0.7 + root.x * 0.25);
	float push = sin(time * 1.9 + root.x * 0.6 + root.y * 0.4) * gust + 0.35 * sin(time * 4.3 + root.y * 1.7);
	float hit = ripple(root);
	world.x += (push * sway + hit * 1.2) * up * up;
	world.z += push * sway * 0.4 * up * up;
	world.y += hit;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	if (sway > 0.5) {
		NORMAL = vec3(0.0, 1.0, 0.0); // травинки освещены как земля, без тёмных изнанок
	}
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
