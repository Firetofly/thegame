// PBR: материал приходит с вершинами, поэтому одна модель может быть и каменной, и железной.
// UV: металличность, шероховатость. UV2: узор, сила узора. 1 - COLOR.a: свечение.
// Узоры: rg: наклон, b: высота
uniform sampler2D detail_stone : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_grain : filter_linear_mipmap, repeat_enable;

varying vec3 model_pos;
varying vec3 model_normal;
varying mat3 to_view;

const vec2 PATTERN_SCALE[4] = {
	vec2(0.3, 0.3),   // 0 камень
	vec2(0.12, 0.8),  // 1 дерево: вытянутые волокна
	vec2(0.3, 0.3),   // 2 зерно
	vec2(0.08, 1.2)   // 3 царапины на металле
};

// Проекция узора с трёх сторон, поэтому моделям не нужна развёртка.
// Возвращает наклон поверхности в осях модели и высоту узора.
vec4 pattern_at(float pattern_value) {
	int pattern = int(pattern_value + 0.5);
	vec2 scale = PATTERN_SCALE[pattern];
	vec3 w = pow(abs(model_normal), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec2 at_x = model_pos.zy * scale;
	vec2 at_y = model_pos.xz * scale;
	vec2 at_z = model_pos.xy * scale;
	vec3 x;
	vec3 y;
	vec3 z;
	if (pattern == 0) {
		x = texture(detail_stone, at_x).rgb;
		y = texture(detail_stone, at_y).rgb;
		z = texture(detail_stone, at_z).rgb;
	} else {
		x = texture(detail_grain, at_x).rgb;
		y = texture(detail_grain, at_y).rgb;
		z = texture(detail_grain, at_z).rgb;
	}
	vec2 squash = scale / max(scale.x, scale.y);
	vec2 gx = (x.rg * 2.0 - 1.0) * squash * w.x;
	vec2 gy = (y.rg * 2.0 - 1.0) * squash * w.y;
	vec2 gz = (z.rg * 2.0 - 1.0) * squash * w.z;
	return vec4(vec3(gy.x + gz.x, gx.y + gz.y, gx.x + gy.y), x.b * w.x + y.b * w.y + z.b * w.z);
}

// Наклоняет нормаль по узору
vec3 bump(vec3 n, vec3 slope, float strength) {
	vec3 g = to_view * slope;
	return normalize(n - strength * (g - dot(g, n) * n));
}

vec3 face_normal(vec3 pos, vec3 view) {
	vec3 n = normalize(cross(dFdx(pos), dFdy(pos)));
	return dot(n, view) < 0.0 ? -n : n;
}
