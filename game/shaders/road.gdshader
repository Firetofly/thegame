shader_type spatial;
#include "res://shaders/common.gdshaderinc"

void vertex() {
	VERTEX.y += ripple(VERTEX.xz);
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = to_linear(COLOR.rgb);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
