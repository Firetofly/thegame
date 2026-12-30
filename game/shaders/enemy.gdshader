shader_type spatial;
// Displacement тела: дрожь на ходу и ледяная корка, если враг замедлен.
#include "res://shaders/common.gdshaderinc"

uniform vec3 ice_color : source_color = vec3(0.7, 0.9, 1.0);
uniform float jelly = 0.03;

varying float ice;

void vertex() {
	ice = INSTANCE_CUSTOM.x; // насколько заморожен
	float phase = INSTANCE_CUSTOM.y; // свой у каждого врага
	vec3 from = VERTEX - vec3(0.0, 0.4, 0.0);
	float wobble = sin(VERTEX.y * 7.0 + time * 9.0 + phase) * jelly * (1.0 - ice);
	VERTEX.xz *= 1.0 + wobble;
	// Сдвиг зависит только от места вершины, поэтому между гранями нет щелей
	VERTEX += normalize(from + vec3(0.001)) * step(0.45, hash(floor(VERTEX.xz * 40.0 + VERTEX.y * 90.0))) * 0.13 * ice;
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = to_linear(COLOR.rgb);
	}
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	ALBEDO = mix(COLOR.rgb, ice_color, ice * 0.6);
	ROUGHNESS = mix(0.9, 0.3, ice);
	SPECULAR = 0.3;
}
