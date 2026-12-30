shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled;
// Raymarching: от камеры через каждый пиксель идёт луч и маленькими шагами собирает туман.
// Volumetric light: на каждом шаге проверяем, достаёт ли туда луна и какие рядом вывески, поэтому туман светится неоном.
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/neon.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D detail_grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D sunlight : filter_linear, repeat_disable; // r: до какой высоты здесь тень, g: густота тумана
uniform vec4 area;
uniform float cell = 0.4;
uniform vec3 to_sun;
uniform float ceiling = 3.4; // верх слоя тумана, метров
uniform vec3 sun_color = vec3(0.3, 0.38, 0.66);
uniform vec3 shade_color = vec3(0.09, 0.08, 0.19);

const int STEPS = 18;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 seen = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 end = (INV_VIEW_MATRIX * vec4(seen.xyz / seen.w, 1.0)).xyz;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 ray = normalize(world - eye);
	// Камера всегда выше тумана и смотрит вниз
	float from = max(0.0, (ceiling - eye.y) / min(ray.y, -0.01));
	float to = min(distance(end, eye), (-0.1 - eye.y) / min(ray.y, -0.01));
	float size = max(0.0, to - from) / float(STEPS);
	float t = from + size * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));

	vec2 texels = vec2(textureSize(sunlight, 0));
	float toward = max(0.0, dot(ray, to_sun));
	float glow = 0.75 + 0.9 * toward * toward;
	vec3 light = vec3(0.0);
	float clear = 1.0; // сколько света доходит до камеры
	for (int i = 0; i < STEPS; i++) {
		vec3 p = eye + ray * t;
		vec2 place = texture(sunlight, ((p.xz - area.xy) / cell + 0.5) / texels).rg;
		float puff = texture(detail_grain, p.xz * 0.035 + vec2(time * 0.006, p.y * 0.05)).b
				+ 0.5 * texture(detail_grain, p.xz * 0.11 - vec2(time * 0.011, p.y * 0.12)).b;
		float dense = place.g * exp(-max(0.0, p.y) * 0.6) * smoothstep(0.5, 1.05, puff);
		// Просветы в облаках: пятна света, сдвинутые вдоль солнечных лучей
		vec2 beam = p.xz - to_sun.xz / to_sun.y * p.y;
		float gap = smoothstep(0.42, 0.6, texture(detail_grain, beam * 0.028 + vec2(time * 0.003, 0.3)).b);
		float lit = smoothstep(-0.12, 0.25, p.y - place.r) * mix(0.12, 1.0, gap);
		float taken = 1.0 - exp(-dense * size * 1.9);
		light += clear * taken * (mix(shade_color, sun_color * glow, lit) + neon_on(p) * 0.75);
		clear *= 1.0 - taken;
		t += size;
	}
	ALPHA = clamp(1.0 - clear, 0.0, 0.85);
	ALBEDO = light / max(1.0 - clear, 0.001);
}
