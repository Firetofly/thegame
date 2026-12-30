extends RefCounted
## Окружение: рельеф, улица, дома, вывески, машины и башня корпорации, которую защищает игрок.

const Shape = preload("res://scripts/models/shape.gd")
const Look = preload("res://scripts/look.gd")
const SUN_TURN := Vector3(-43, -46, 0)


## Луна и зарево города. Тени строит карта теней: сцена снимается со стороны света, и что оттуда не видно, то в тени.
static func sun(shadows: bool) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = SUN_TURN
	light.light_color = Color("b4c4ff")
	light.light_energy = 0.95
	light.shadow_enabled = shadows
	light.shadow_opacity = 0.85
	light.shadow_bias = 0.04
	light.shadow_normal_bias = 1.2
	light.shadow_blur = 1.3
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 54.0
	return light


## Image based lighting: поле освещает снимок неба со всех сторон, а не один ровный цвет.
## Этот же снимок с огнями города отражается в металле и лужах.
static func air() -> Environment:
	var look := PanoramaSkyMaterial.new()
	look.panorama = _sky_snapshot()
	var sky := Sky.new()
	sky.sky_material = look
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var result := Environment.new()
	result.background_mode = Environment.BG_COLOR
	result.background_color = Color("070912")
	result.sky = sky
	result.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	result.ambient_light_sky_contribution = 1.0
	result.ambient_light_energy = 0.9
	result.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Сияние вокруг ярких огней
	result.glow_enabled = true
	result.glow_intensity = 0.55
	result.glow_strength = 1.0
	result.glow_bloom = 0.0
	result.glow_hdr_threshold = 0.85
	result.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	return result


static var _sky: ImageTexture


## HDR-панорама, построенная кодом: тучи над городом, зарево и стена небоскрёбов с огнями. Яркость бывает больше 1.
static func _sky_snapshot() -> ImageTexture:
	if _sky != null:
		return _sky
	var noise := FastNoiseLite.new()
	noise.seed = 21
	noise.frequency = 1.6
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var towers: Array[Vector2] = [] # высота и цвет верхних огней каждого небоскрёба на горизонте
	for i in 64:
		towers.append(Vector2(rng.randf_range(0.06, 0.5), rng.randi_range(0, 5)))
	var to_moon := Basis.from_euler(SUN_TURN * PI / 180.0).z
	var image := Image.create_empty(256, 128, false, Image.FORMAT_RGBF)
	for y in 128:
		var tilt := PI * (y + 0.5) / 128.0
		for x in 256:
			var turn := TAU * ((x + 0.5) / 256.0 - 0.5)
			var way := Vector3(sin(turn) * sin(tilt), cos(tilt), -cos(turn) * sin(tilt))
			var light := Vector3(0.62, 0.24, 0.6).lerp(Vector3(0.2, 0.27, 0.52), smoothstep(0.0, 0.6, way.y))
			if way.y > 0.05:
				var cloud := smoothstep(0.0, 0.4, noise.get_noise_3d(way.x / (way.y + 0.3), 0.0, way.z / (way.y + 0.3)))
				light = light.lerp(Vector3(0.5, 0.4, 0.68), cloud * 0.6)
			light += Vector3(2.2, 2.6, 3.6) * pow(maxf(0.0, way.dot(to_moon)), 80.0)
			var tower: Vector2 = towers[x / 4]
			if way.y < tower.x:
				light = Vector3(0.07, 0.08, 0.15)
				if (x * 7 + y * 13) % 5 == 0:
					light = Vector3(1.0, 0.75, 0.45)
				if tower.y < 4.0 and way.y > tower.x - 0.07:
					var neon := Look.NEON[int(tower.y)]
					light = Vector3(neon.r, neon.g, neon.b) * 3.0
			if way.y < 0.0:
				light = Vector3(0.1, 0.12, 0.2)
			image.set_pixel(x, y, Color(light.x, light.y, light.z))
	_sky = ImageTexture.create_from_image(image)
	return _sky


## Куда не достаёт луна. Идём от неё и тянем тень за каждым препятствием, опуская её с высотой лучей.
## r: до какой высоты в этой точке тень, g: густота тумана (над дорогой он редкий, чтобы не мешал играть).
static func sunlight(area: Rect2, cell: float, heights: PackedFloat32Array, columns: int, flat: Callable) -> ImageTexture:
	var rows := heights.size() / columns
	var to_sun := Basis.from_euler(SUN_TURN * PI / 180.0).z
	var flat_way := Vector2(to_sun.x, to_sun.z)
	var drop := to_sun.y / flat_way.length() * cell
	var way := flat_way / maxf(absf(flat_way.x), absf(flat_way.y))
	drop *= way.length()
	var shadow := heights.duplicate()
	var image := Image.create_empty(columns, rows, false, Image.FORMAT_RGH)
	for i in rows:
		var y := i if way.y < 0.0 else rows - 1 - i
		for j in columns:
			var x := j if way.x < 0.0 else columns - 1 - j
			var from := Vector2(x, y) + way
			if from.x >= 0.0 and from.y >= 0.0 and from.x < columns - 1 and from.y < rows - 1:
				# Луч проходит между двумя соседями, берём их смесь
				var a := Vector2i(from.floor())
				var k := from - Vector2(a)
				var b := a + (Vector2i(1, 0) if k.x > 0.0 else Vector2i(0, 1))
				var above := lerpf(shadow[a.y * columns + a.x], shadow[b.y * columns + b.x], maxf(k.x, k.y))
				shadow[y * columns + x] = maxf(heights[y * columns + x], above - drop)
			var p := area.position + Vector2(x, y) * cell
			image.set_pixel(x, y, Color(shadow[y * columns + x], lerpf(0.26, 1.0, smoothstep(0.2, 3.5, flat.call(p))), 0))
	return ImageTexture.create_from_image(image)


## Карта высот для шейдера земли. r: высота в метрах, g: оттенок плитки.
## flat(точка) отвечает, сколько метров до ближайшей дороги или площадки: рядом с ними ровно.
static func relief(area: Rect2, cell: float, flat: Callable, noise: FastNoiseLite) -> ImageTexture:
	var image := Image.create_empty(int(area.size.x / cell) + 1, int(area.size.y / cell) + 1, false, Image.FORMAT_RGH)
	for y in image.get_height():
		for x in image.get_width():
			var p := area.position + Vector2(x, y) * cell
			var tone := 0.5 + noise.get_noise_2d(p.x * 2.5 + 50.0, p.y * 2.5) * 1.1
			image.set_pixel(x, y, Color(height(p, flat, noise), tone, 0))
	return ImageTexture.create_from_image(image)


static func height(p: Vector2, flat: Callable, noise: FastNoiseLite) -> float:
	var away := smoothstep(1.6, 5.0, flat.call(p))
	return away * (0.05 + 2.2 * maxf(0.0, noise.get_noise_2d(p.x, p.y) + 0.02))


## Карта цветного света от вывесок, фонарей и бордюров: её читают все шейдеры поля (neon.gdshaderinc).
## lights: { at: Vector2, color, reach: метров, power }.
static func neon_map(area: Rect2, cell: float, lights: Array[Dictionary]) -> ImageTexture:
	var columns := int(area.size.x / cell) + 1
	var rows := int(area.size.y / cell) + 1
	var sum := PackedVector3Array()
	sum.resize(columns * rows)
	for light in lights:
		var center: Vector2 = (light.at - area.position) / cell
		var reach: float = light.reach / cell
		var color: Vector3 = Vector3(light.color.r, light.color.g, light.color.b) * light.power
		for y in range(maxi(0, ceili(center.y - reach)), mini(rows, int(center.y + reach) + 1)):
			for x in range(maxi(0, ceili(center.x - reach)), mini(columns, int(center.x + reach) + 1)):
				var away := center.distance_to(Vector2(x, y)) / reach
				if away < 1.0:
					sum[y * columns + x] += color * (1.0 - away) * (1.0 - away)
	var image := Image.create_empty(columns, rows, false, Image.FORMAT_RGBH)
	for y in rows:
		for x in columns:
			var c := sum[y * columns + x]
			image.set_pixel(x, y, Color(c.x, c.y, c.z))
	return ImageTexture.create_from_image(image)


## Улица: асфальт, светящиеся бордюры (слева бирюзовый, справа розовый) и пунктир посередине.
static func road(curve: Curve2D, scale: float) -> Mesh:
	var s := Shape.new(12)
	var length := curve.get_baked_length()
	var steps := int(length * scale / 0.25)
	# сдвиг от середины, высота, цвет полосы до следующей точки, свечение
	var lines: Array = [[-0.98, -0.03, Look.ROAD_EDGE, 0.0], [-0.95, 0.13, Look.ROAD_EDGE, 0.0], [-0.87, 0.13, Look.CYAN, 0.9], [-0.82, 0.13, Look.ROAD_EDGE, 0.0],
		[-0.78, 0.07, Look.ROAD, 0.0], [-0.03, 0.07, Look.AMBER, 0.55], [0.03, 0.07, Look.ROAD, 0.0], [0.78, 0.07, Look.ROAD_EDGE, 0.0],
		[0.82, 0.13, Look.PINK, 0.9], [0.87, 0.13, Look.ROAD_EDGE, 0.0], [0.95, 0.13, Look.ROAD_EDGE, 0.0], [0.98, -0.03, Look.ROAD, 0.0]]
	var previous: Array[Vector3] = []
	for i in steps + 1:
		var d := length * i / steps
		var p := curve.sample_baked(d) * scale
		var dir := (curve.sample_baked(minf(d + 2.0, length)) - curve.sample_baked(maxf(d - 2.0, 0.0))).normalized()
		var side := dir.orthogonal()
		var line: Array[Vector3] = []
		for part: Array in lines:
			var q: Vector2 = p + side * part[0]
			line.append(Vector3(q.x, part[1], q.y))
		if not previous.is_empty():
			for k in lines.size() - 1:
				var center := (previous[k] + line[k + 1]) / 2.0 + Vector3.DOWN * 3.0
				var color: Color = lines[k][2]
				s.glow = lines[k][3]
				if k == 5 and i % 6 > 2:
					color = Look.ROAD
					s.glow = 0.0
				s.surface = Shape.DIRT if color == Look.ROAD else Shape.TILE
				s.tri_out(previous[k], line[k], line[k + 1], center, s._vary(color, 0.02))
				s.tri_out(previous[k], line[k + 1], previous[k + 1], center, s._vary(color, 0.02))
		previous = line
	return s.mesh()


# --- Город ---

## Жилая башня из нескольких ярусов с окнами и вывеской.
static func tower_block(variant: int) -> Mesh:
	var s := Shape.new(200 + variant)
	var tall := 3.6 + (variant % 3) * 1.1
	var wide := s.rng.randf_range(1.5, 1.9)
	var tone := Look.STEEL_DARK.lerp(Color("3a3550"), s.rng.randf()).darkened(0.1)
	var y := -1.0
	var parts := [tall * 0.62 + 1.0, tall * 0.38]
	for i in 2:
		var side := wide * (1.0 - i * 0.24)
		_block(s, Vector3(0, y, 0), Vector3(side, parts[i], side * 0.9), tone.lightened(i * 0.05), 1.0 if i == 0 else 0.0)
		y += parts[i]
	_roof(s, y, wide * 0.6)
	var color := neon(variant)
	_sign(s, Vector3(wide * 0.26, tall * 0.5, wide * 0.45 + 0.07), Vector2(0.34, 1.5), color, variant)
	# Световая кромка верхнего яруса
	s.surface = Shape.GLOSS
	s.glow = 0.85
	s.move(0, y + 0.02, wide * 0.345)
	s.box(Vector3(wide * 0.78, 0.05, 0.03), color)
	s.glow = 0.0
	return s.mesh()


## Низкий дом: лавки внизу, на крыше баки и вентиляция.
static func low_block(variant: int) -> Mesh:
	var s := Shape.new(300 + variant)
	var tall := s.rng.randf_range(1.2, 2.1)
	var wide := s.rng.randf_range(1.6, 2.1)
	var tone := Look.STEEL_DARK.lerp(Look.CONCRETE, s.rng.randf_range(0.1, 0.6)).darkened(0.15)
	_block(s, Vector3(0, -1.0, 0), Vector3(wide, tall + 1.0, 1.5), tone, 1.0)
	_roof(s, tall, wide * 0.7)
	var color := neon(variant + 1)
	# Навес лавки и витрина
	s.surface = Shape.IRON
	s.place(Vector3(0, 0.62, 0.87), Vector3(0.35, 0, 0))
	s.box(Vector3(wide * 0.8, 0.04, 0.34), Look.STEEL_DARK)
	s.surface = Shape.GLOSS
	s.glow = 0.55
	s.move(0, 0.34, 0.755)
	s.box(Vector3(wide * 0.66, 0.36, 0.03), Color("ffcf8a") if variant % 2 == 0 else color.lightened(0.3))
	s.glow = 0.0
	if variant % 3 != 1:
		_sign(s, Vector3(0, tall + 0.3, 0.6), Vector2(wide * 0.7, 0.42), color, variant)
	return s.mesh()


## Цвет вывески у модели с этим номером. По нему же ставится свет в карту neon_map.
static func neon(variant: int) -> Color:
	return Look.NEON[variant % Look.NEON.size()]


## Коробка этажей от at вверх. Окна горят не все.
static func _block(s: Shape, at: Vector3, size: Vector3, tone: Color, skip: float) -> void:
	s.surface = Shape.TILE
	s.place(at + Vector3(0, size.y / 2.0, 0))
	s.box(size, tone)
	s.surface = Shape.IRON
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			s.place(at + Vector3(x * size.x, size.y / 2.0, z * size.z))
			s.box(Vector3(0.08, size.y, 0.08), tone.darkened(0.25))
	s.surface = Shape.GLOSS
	var floors := int((size.y - skip) / 0.34)
	for floor in range(1 if skip > 0.0 else 0, floors):
		for side in 4:
			var along := size.x if side % 2 == 0 else size.z
			var out := (size.z if side % 2 == 0 else size.x) / 2.0 + 0.004
			var turn := Basis(Vector3.UP, side * PI / 2.0)
			var count := int(along / 0.26)
			if side == 2:
				continue # эта сторона всегда отвёрнута от камеры
			for i in count:
				var lit := s.rng.randf()
				s.glow = 0.0 if lit > 0.4 else s.rng.randf_range(0.3, 0.75)
				var color := Color("141a2c") if lit > 0.4 else [Color("ffc98a"), Color("ffdcae"), Color("8fd8ff"), Color("ff9ad0")][s.rng.randi_range(0, 3)] as Color
				s.at = Transform3D(turn, at + Vector3(0, skip + 0.22 + floor * 0.34, 0) + turn * Vector3((i - (count - 1) / 2.0) * 0.26, 0, out))
				s.tri(Vector3(-0.08, 0.1, 0), Vector3(0.08, 0.1, 0), Vector3(0.08, -0.1, 0), color)
				s.tri(Vector3(-0.08, 0.1, 0), Vector3(0.08, -0.1, 0), Vector3(-0.08, -0.1, 0), color)
	s.glow = 0.0


static func _roof(s: Shape, y: float, wide: float) -> void:
	s.surface = Shape.IRON
	for i in 3:
		s.move(s.rng.randf_range(-0.35, 0.35) * wide, y + 0.1, s.rng.randf_range(-0.35, 0.2) * wide)
		if i % 2 == 0:
			s.box(Vector3(0.36, 0.24, 0.3), Look.STEEL)
		else:
			s.lathe([Vector2(0.17, -0.12), Vector2(0.17, 0.2), Vector2(0, 0.27)], 8, [Look.STEEL.darkened(0.2), Look.STEEL])
	s.move(-0.3 * wide, y, -0.2 * wide)
	s.lathe([Vector2(0.025, 0), Vector2(0.012, 0.95), Vector2(0, 0.95)], 5, [Look.STEEL_DARK])
	s.surface = Shape.GLOSS
	s.glow = 0.95
	s.move(-0.3 * wide, y + 0.97, -0.2 * wide)
	s.ball(Vector3.ONE * 0.045, Look.RED, 0)
	s.glow = 0.0


## Неоновая вывеска: рамка и выдуманные знаки, на настоящие алфавиты не похожи.
static func _sign(s: Shape, at: Vector3, size: Vector2, color: Color, variant: int) -> void:
	s.surface = Shape.IRON
	s.place(at)
	s.box(Vector3(size.x, size.y, 0.07), Color("10142a"))
	s.surface = Shape.GLOSS
	s.glow = 0.95
	for edge: Array in [[Vector3(0, size.y / 2.0, 0), Vector3(size.x, 0.03, 0.09)], [Vector3(0, -size.y / 2.0, 0), Vector3(size.x, 0.03, 0.09)],
			[Vector3(size.x / 2.0, 0, 0), Vector3(0.03, size.y, 0.09)], [Vector3(-size.x / 2.0, 0, 0), Vector3(0.03, size.y, 0.09)]]:
		s.place(at + edge[0])
		s.box(edge[1], color)
	var stand := size.y > size.x
	var count := int(maxf(size.x, size.y) / 0.32)
	for i in count:
		var shift := (i - (count - 1) / 2.0) * 0.32
		var middle := at + (Vector3(0, shift, 0.045) if stand else Vector3(shift, 0, 0.045))
		for stroke in 3:
			var kind := (variant * 5 + i * 3 + stroke * 2) % 5
			s.place(middle + Vector3([-0.06, 0.06, 0.0, 0.0, 0.03][kind], [0.0, 0.0, 0.08, -0.08, 0.0][kind], 0), Vector3(0, 0, 0.5 if kind == 4 else 0.0))
			s.box(Vector3(0.025, 0.2, 0.02) if kind in [0, 1, 4] else Vector3(0.15, 0.025, 0.02), color.lightened(0.45))
	s.glow = 0.0


## Рекламный щит на стойках.
static func billboard(variant: int) -> Mesh:
	var s := Shape.new(500 + variant)
	s.surface = Shape.IRON
	for x: float in [-0.45, 0.45]:
		s.move(x, 0.35, 0)
		s.box(Vector3(0.06, 1.5, 0.06), Look.STEEL_DARK)
	_sign(s, Vector3(0, 1.2, 0.04), Vector2(1.35, 0.66), neon(variant), variant + 2)
	return s.mesh()


## Уличный фонарь: лампа висит над краем дороги, в сторону оси X.
static func lamp(variant: int) -> Mesh:
	var s := Shape.new(600)
	s.surface = Shape.IRON
	s.lathe([Vector2(0.1, -0.2), Vector2(0.08, 0.12), Vector2(0.035, 0.16), Vector2(0.025, 1.5), Vector2(0, 1.5)], 6, [Look.STEEL_DARK])
	s.place(Vector3(0.16, 1.5, 0), Vector3(0, 0, 0.15))
	s.box(Vector3(0.42, 0.045, 0.06), Look.STEEL_DARK)
	s.surface = Shape.GLOSS
	s.glow = 0.95
	s.place(Vector3(0.22, 1.475, 0), Vector3(0, 0, 0.15))
	s.box(Vector3(0.28, 0.03, 0.09), lamp_color(variant).lightened(0.3))
	s.move(0, 0.75, 0)
	s.lathe([Vector2(0.036, -0.12), Vector2(0.036, 0.12)], 6, [lamp_color(variant)])
	return s.mesh()


static func lamp_color(variant: int) -> Color:
	return Look.CYAN if variant % 2 == 0 else Look.PINK


## Парящая машина у обочины, снизу подсвечена.
static func car(variant: int) -> Mesh:
	var s := Shape.new(700 + variant)
	var paint := [Color("b0324f"), Color("2f5f9e"), Color("c7a13a"), Color("5a5f78")][variant % 4] as Color
	s.surface = Vector4(0.55, 0.22, 3, 0.05)
	s.move(0, 0.24, 0)
	s.box(Vector3(1.15, 0.2, 0.52), paint, 0.94)
	s.move(-0.05, 0.42, 0)
	s.box(Vector3(0.66, 0.2, 0.44), paint.darkened(0.15), 0.72)
	s.surface = Shape.GLOSS
	s.move(-0.05, 0.42, 0)
	s.box(Vector3(0.6, 0.15, 0.462), Color("10182c"), 0.76)
	for x: float in [-0.36, 0.36]:
		s.surface = Shape.IRON
		s.place(Vector3(x, 0.15, 0), Vector3(PI / 2.0, 0, 0))
		s.lathe([Vector2(0, -0.3), Vector2(0.11, -0.3), Vector2(0.11, 0.3), Vector2(0, 0.3)], 8, [Look.STEEL_DARK])
	s.surface = Shape.GLOSS
	s.glow = 0.9
	s.move(0, 0.13, 0)
	s.box(Vector3(0.9, 0.03, 0.56), neon(variant))
	for z: float in [-0.17, 0.17]:
		s.move(0.575, 0.26, z)
		s.box(Vector3(0.03, 0.05, 0.12), Color("e8f6ff"))
		s.move(-0.575, 0.26, z)
		s.box(Vector3(0.03, 0.05, 0.12), Look.RED)
	return s.mesh()


## Ящики, бочки и мешки.
static func junk(variant: int) -> Mesh:
	var s := Shape.new(400 + variant)
	for i in s.rng.randi_range(2, 4):
		s.surface = Shape.IRON
		s.place(Vector3(s.rng.randf_range(-0.28, 0.28), 0.12, s.rng.randf_range(-0.2, 0.2)), Vector3(0, s.rng.randf() * TAU, 0))
		match (variant + i) % 3:
			0: s.box(Vector3(0.28, 0.26, 0.24), [Color("4d6a7a"), Color("8a6a3c"), Look.STEEL][i % 3])
			1: s.lathe([Vector2(0.11, -0.14), Vector2(0.12, 0.0), Vector2(0.11, 0.18), Vector2(0, 0.18)], 8, [Color("9a4a35"), Color("9a4a35").darkened(0.2)])
			_:
				s.surface = Shape.CLOTH
				s.ball(Vector3(0.16, 0.13, 0.15), Color("23283a"), 1, 0.1)
	return s.mesh()


## Голограмма дерева: живых в квартале не осталось.
static func holo_tree(variant: int) -> Mesh:
	var s := Shape.new(800 + variant)
	s.surface = Shape.IRON
	s.lathe([Vector2(0.24, -0.2), Vector2(0.22, 0.1), Vector2(0.12, 0.14), Vector2(0, 0.14)], 8, [Look.STEEL_DARK, Look.STEEL])
	s.surface = Shape.GLOSS
	s.glow = 0.75
	var color := Look.CYAN.lerp(Look.VIOLET, 0.8 * (variant % 2))
	s.move(0, 0.16, 0)
	s.lathe([Vector2(0.03, 0), Vector2(0.03, 0.6)], 4, [color])
	for i in 9:
		var k := 1.0 - i / 9.0
		s.place(Vector3(0, 0.5 + i * 0.12, 0), Vector3(0, i * 0.5, 0))
		s.lathe([Vector2(0.4 * k + 0.02, 0), Vector2(0.44 * k + 0.04, 0.015), Vector2(0.4 * k + 0.02, 0.03), Vector2(0.36 * k, 0.015), Vector2(0.4 * k + 0.02, 0)], 6, [color])
	return s.mesh()


## Трава, пробившаяся через плитку.
static func weed(variant: int) -> Mesh:
	var s := Shape.new(500 + variant)
	s.surface = Shape.LEAF
	for i in 4:
		var a := s.rng.randf() * TAU
		s.place(Vector3(cos(a), 0, sin(a)) * 0.07, Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5))
		s.lathe([Vector2(0.03, -0.05), Vector2(0, s.rng.randf_range(0.14, 0.28))], 3, [Look.WEED.lightened(s.rng.randf_range(-0.2, 0.25))])
	return s.mesh()


## Башня корпорации, внутри заперт сам игрок. Ворота смотрят навстречу дороге, то есть против оси X.
static func core() -> Mesh:
	var s := Shape.new(9)
	var hull := Look.STEEL
	s.surface = Shape.TILE
	s.lathe([Vector2(2.0, -0.2), Vector2(1.85, 0.16), Vector2(1.7, 0.22), Vector2(0, 0.22)], 8, [Look.CONCRETE.darkened(0.2), Look.CONCRETE, Look.STEEL_DARK])
	# Стена с генераторами поля
	s.surface = Shape.IRON
	s.lathe([Vector2(1.42, 0.1), Vector2(1.36, 0.7), Vector2(1.44, 0.78), Vector2(1.4, 0.9), Vector2(1.2, 0.9), Vector2(1.2, 0.6), Vector2(0, 0.6)], 8,
		[Look.STEEL_DARK, hull, hull, hull, Look.STEEL_DARK, Look.STEEL_DARK])
	s.surface = Shape.GLOSS
	s.glow = 0.9
	s.lathe([Vector2(1.44, 0.795), Vector2(1.435, 0.84)], 8, [Look.CYAN])
	s.lathe([Vector2(1.86, 0.17), Vector2(1.8, 0.2)], 8, [Look.CYAN])
	s.glow = 0.0
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		s.surface = Shape.IRON
		s.place(Vector3(cos(a) * 1.36, 1.0, sin(a) * 1.36), Vector3(0, -a, 0))
		s.box(Vector3(0.16, 0.4, 0.2), hull, 0.7)
		s.surface = Shape.GLOSS
		s.glow = 0.95
		s.place(Vector3(cos(a) * 1.36, 1.25, sin(a) * 1.36))
		s.ball(Vector3.ONE * 0.07, Look.CYAN.lightened(0.2), 1)
		s.glow = 0.0
	# Ворота
	s.surface = Shape.IRON
	for z: float in [-0.42, 0.42]:
		s.move(-1.42, 0.7, z)
		s.box(Vector3(0.4, 1.25, 0.2), hull.lightened(0.08), 0.9)
	s.move(-1.42, 1.36, 0)
	s.box(Vector3(0.36, 0.18, 1.04), hull)
	s.surface = Shape.GLOSS
	s.glow = 0.9
	s.move(-1.61, 1.36, 0)
	s.box(Vector3(0.03, 0.06, 0.9), Look.CYAN)
	s.glow = 0.55
	s.move(-1.42, 0.68, 0)
	s.box(Vector3(0.03, 1.1, 0.66), Look.CYAN.darkened(0.35))
	s.glow = 0.0
	# Ядро: диски, между ними свет
	for i in 9:
		var y := 0.75 + i * 0.36
		var r := 0.62 - absf(i - 3.0) * 0.035
		s.surface = Shape.IRON
		s.move(0.2, y, 0)
		s.lathe([Vector2(0, 0), Vector2(r, 0), Vector2(r + 0.05, 0.05), Vector2(r + 0.05, 0.16), Vector2(r, 0.21), Vector2(0, 0.21)], 10, [Look.STEEL_DARK, hull, hull.lightened(0.1), hull, Look.STEEL_DARK])
		s.surface = Shape.GLOSS
		s.glow = 0.9
		s.lathe([Vector2(r * 0.72, 0.2), Vector2(r * 0.72, 0.37)], 10, [Look.CYAN.lightened(0.15)])
		for led in 10:
			var a := TAU * (led + 0.5) / 10.0
			s.place(Vector3(0.2 + cos(a) * (r + 0.05), y + 0.105, sin(a) * (r + 0.05)), Vector3(0, -a, 0))
			s.box(Vector3(0.02, 0.04, 0.09), [Look.CYAN, Look.AMBER, Look.CYAN, Look.PINK][(led + i) % 4])
		s.glow = 0.0
	# Малые стойки вокруг и кабели к ним
	for at: Vector2 in [Vector2(0.45, -0.98), Vector2(0.45, 0.98), Vector2(-0.6, 0.72), Vector2(-0.6, -0.72)]:
		s.surface = Shape.IRON
		s.move(at.x, 1.1, at.y)
		s.box(Vector3(0.36, 1.2, 0.3), Look.STEEL_DARK)
		s.surface = Shape.GLOSS
		s.glow = 0.85
		for i in 5:
			s.move(at.x, 0.72 + i * 0.2, at.y)
			s.box(Vector3(0.375, 0.03, 0.22), [Look.CYAN, Look.VIOLET][i % 2])
		s.glow = 0.0
	s.surface = Shape.IRON
	s.move(0.2, 3.98, 0)
	s.lathe([Vector2(0.4, 0), Vector2(0.12, 0.25), Vector2(0.03, 0.3), Vector2(0.02, 1.0), Vector2(0, 1.0)], 8, [hull, Look.STEEL_DARK])
	return s.mesh()


## Голографическое знамя корпорации.
static func flag() -> Mesh:
	var s := Shape.new(8)
	s.surface = Shape.GLOSS
	s.glow = 0.8
	s.banner(Vector2(0.95, 0.4), Look.CYAN, 0.6, 8)
	return s.mesh()
