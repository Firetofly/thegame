shader_type spatial;
// Displacement ветром: чем выше вершина над землёй, тем сильнее её отклоняет.
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform float sway = 0.05;
uniform float snow_from = 1000.0; // высота, с которой ложится снег

varying float height;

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
	height = world.y;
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
	if (snow_from < 100.0) {
		// Slope masking: снег лежит на пологих гранях, с крутых осыпается, ниже растёт мох
		float flatness = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y + (p.w - 0.5) * 0.25;
		float snow = smoothstep(0.5, 0.62, flatness) * smoothstep(snow_from - 0.3, snow_from + 0.3, height + (p.w - 0.5));
		float moss = smoothstep(0.5, 0.7, flatness) * smoothstep(1.3, 0.5, height);
		ALBEDO = mix(mix(ALBEDO, vec3(0.36, 0.42, 0.2), moss * 0.7), vec3(0.93, 0.95, 0.98), snow);
	}
	METALLIC = UV.x;
	ROUGHNESS = clamp(UV.y + (0.5 - p.w) * 0.3, 0.05, 1.0);
	SPECULAR = 0.5;
	EMISSION = COLOR.rgb * (1.0 - COLOR.a);
}
