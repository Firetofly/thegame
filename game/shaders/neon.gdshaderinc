// Свет вывесок и фонарей. Он собран в карту один раз при запуске (World.neon_map),
// поэтому сотня огней стоит как один взгляд в текстуру.
uniform sampler2D neon_map : filter_linear, repeat_disable, hint_default_black;
uniform vec4 neon_area = vec4(-14.0, -16.0, 60.0, 42.0);
uniform float neon_cell = 0.4;

vec3 neon_at(vec2 p) {
	return textureLod(neon_map, ((p - neon_area.xy) / neon_cell + 0.5) / vec2(textureSize(neon_map, 0)), 0.0).rgb;
}

// Сколько цветного света ловит поверхность: чем выше, тем меньше
vec3 neon_on(vec3 world) {
	return neon_at(world.xz) * exp(-max(world.y, 0.0) * 0.45);
}
