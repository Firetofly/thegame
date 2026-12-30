// Общее для всех шейдеров поля. time приходит из игры, поэтому на паузе всё замирает.
uniform float time = 0.0;
uniform vec4 waves[6]; // волны от взрывов: x, z, возраст в секундах, сила

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Кольцо, которое бежит по земле от места взрыва
float ripple(vec2 p) {
	float sum = 0.0;
	for (int i = 0; i < 6; i++) {
		vec4 w = waves[i];
		if (w.w > 0.0) {
			float edge = (distance(p, w.xy) - w.z * 5.0) * 2.2;
			sum += w.w * max(0.0, 1.0 - w.z / 0.7) * exp(-edge * edge);
		}
	}
	return sum;
}
