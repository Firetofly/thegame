// Мокрые поверхности: лужи, круги от капель и отражения вывесок. Нужны common, pbr и neon.

// 1 в луже, 0 на сухом
float puddle(vec2 p, float more) {
	float deep = texture(detail_grain, p * 0.045 + 0.37).b + 0.35 * texture(detail_grain, p * 0.17).b;
	return smoothstep(0.78 - more, 0.88 - more, deep);
}

// Круги от капель: в каждой клетке своя капля в свой момент
vec3 drops(vec2 p, float t) {
	vec2 slope = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p * 2.6 + float(i) * 17.3;
		vec2 id = floor(q);
		float beat = t * 1.3 + hash(id) * 7.0;
		vec2 center = 0.3 + 0.4 * vec2(hash(id + floor(beat) * 3.1), hash(id + floor(beat) * 5.7 + 9.0));
		vec2 away = fract(q) - center;
		float r = length(away);
		float age = fract(beat);
		slope += away / max(r, 0.01) * sin((r - age * 0.45) * 24.0) * exp(-abs(r - age * 0.45) * 14.0) * (1.0 - age);
	}
	return vec3(slope.x, 0.0, slope.y) * 0.3;
}

// Огни тянутся по мокрому асфальту полосами к камере
vec3 mirror(vec2 p, vec2 tilt) {
	vec3 sum = vec3(0.0);
	for (int i = 1; i <= 5; i++) {
		float far = float(i) * 0.42;
		vec3 light = neon_at(p + tilt * 0.8 - vec2(0.0, far));
		sum += light * light * (1.0 - far * 0.35);
	}
	return sum * 0.32;
}
