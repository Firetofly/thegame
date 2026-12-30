shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
// Raymarching внутри шара: огонь и дым от снаряда или облако разрядов от катушки.
uniform sampler2D detail_grain : filter_linear_mipmap, repeat_enable;
uniform vec3 hot : source_color;
uniform vec3 cold : source_color;
uniform float age = 0.0; // от 0 до 1

varying vec3 inside; // точка на шаре радиусом 1
varying vec3 eye;

void vertex() {
	inside = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
}

void fragment() {
	vec3 ray = normalize(inside - eye);
	float through = -2.0 * dot(inside, ray);
	float size = through / 12.0;
	vec3 p = inside;
	float clear = 1.0;
	vec3 light = vec3(0.0);
	for (int i = 0; i < 12; i++) {
		p += ray * size;
		float r = length(p);
		// Облако полое: оболочка разлетается и рвётся
		float puff = texture(detail_grain, p.xz * 0.35 + p.y * 0.2 + age * 0.15).b + 0.5 * texture(detail_grain, p.zy * 0.8 - age * 0.2).b;
		float shell = smoothstep(1.0, 0.7, r) * smoothstep(age * 0.7 - 0.25, age * 0.7 + 0.2, r);
		float dense = shell * smoothstep(0.62 + age * 0.35, 0.92 + age * 0.35, puff);
		float taken = 1.0 - exp(-dense * size * 7.0);
		light += clear * taken * mix(hot, cold, clamp(r * 0.7 + age, 0.0, 1.0)) * (0.75 + 0.35 * p.y);
		clear *= 1.0 - taken;
	}
	ALPHA = (1.0 - clear) * (1.0 - age * age);
	ALBEDO = light / max(1.0 - clear, 0.001);
}
