extends RefCounted
## Окружение: рельеф, дорога, деревья, камни и замок.

const Shape = preload("res://scripts/models/shape.gd")
const Look = preload("res://scripts/look.gd")
const WALL := Color("a9a69e")
const ROOF := Color("46566b")
const TRUNK := Color("6e4d35")


const SUN_TURN := Vector3(-43, -46, 0)


## Солнце. Тени строит карта теней: сцена снимается со стороны солнца, и что оттуда не видно, то в тени.
static func sun(shadows: bool) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = SUN_TURN
	light.light_color = Color("ffe2bd")
	light.light_energy = 0.8
	light.shadow_enabled = shadows
	light.shadow_opacity = 0.9
	light.shadow_bias = 0.04
	light.shadow_normal_bias = 1.2
	light.shadow_blur = 1.3
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 54.0
	return light


## Image based lighting: поле освещает снимок неба со всех сторон, а не один ровный цвет.
## Со стороны заката свет тёплый, из теней холодный, и этот же снимок отражается в металле и льду.
static func air() -> Environment:
	var look := PanoramaSkyMaterial.new()
	look.panorama = _sky_snapshot()
	var sky := Sky.new()
	sky.sky_material = look
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var result := Environment.new()
	result.background_mode = Environment.BG_COLOR
	result.background_color = Look.GRASS_DARK
	result.sky = sky
	result.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	result.ambient_light_sky_contribution = 1.0
	result.ambient_light_energy = 0.62
	result.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	return result


static var _sky: ImageTexture


## HDR-панорама, построенная кодом: закат, облака, хребет на горизонте. Яркость бывает больше 1.
static func _sky_snapshot() -> ImageTexture:
	if _sky != null:
		return _sky
	var noise := FastNoiseLite.new()
	noise.seed = 21
	noise.frequency = 1.6
	var to_sun := Basis.from_euler(SUN_TURN * PI / 180.0).z
	var image := Image.create_empty(256, 128, false, Image.FORMAT_RGBF)
	for y in 128:
		var tilt := PI * (y + 0.5) / 128.0
		for x in 256:
			var turn := TAU * ((x + 0.5) / 256.0 - 0.5)
			var way := Vector3(sin(turn) * sin(tilt), cos(tilt), -cos(turn) * sin(tilt))
			var near_sun := maxf(0.0, way.dot(to_sun))
			var light := Vector3(1.25, 0.95, 0.72).lerp(Vector3(0.34, 0.52, 0.86), smoothstep(0.0, 0.7, way.y))
			light += Vector3(1.6, 0.85, 0.35) * pow(near_sun, 6.0) + Vector3(5.0, 3.6, 2.2) * pow(near_sun, 90.0)
			if way.y > 0.05:
				var cloud := smoothstep(0.05, 0.4, noise.get_noise_3d(way.x / (way.y + 0.3), 0.0, way.z / (way.y + 0.3)))
				light = light.lerp(Vector3(1.35, 1.12, 1.0) * (0.8 + near_sun * 0.8), cloud * 0.7)
			var ridge := 0.1 + 0.22 * absf(noise.get_noise_2d(cos(turn) * 2.0, sin(turn) * 2.0))
			if way.y < ridge:
				light = Vector3(0.36, 0.4, 0.5)
			if way.y < 0.0:
				light = Vector3(0.3, 0.31, 0.2)
			image.set_pixel(x, y, Color(light.x, light.y, light.z))
	_sky = ImageTexture.create_from_image(image)
	return _sky


## Куда не достаёт солнце. Идём от солнца и тянем тень за каждым препятствием, опуская её с высотой лучей.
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


## Карта высот для шейдера земли. r: высота в метрах, g: оттенок травы.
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
	var away := smoothstep(1.0, 5.0, flat.call(p))
	return away * (0.12 + 4.2 * maxf(0.0, noise.get_noise_2d(p.x, p.y) + 0.12))


## Дорога: лента вдоль кривой с неровным краем и камешками по бокам.
static func road(curve: Curve2D, scale: float) -> Mesh:
	var s := Shape.new(12)
	var length := curve.get_baked_length()
	var steps := int(length * scale / 0.3)
	s.surface = Shape.DIRT
	var previous: Array[Vector3] = []
	for i in steps + 1:
		var d := length * i / steps
		var p := curve.sample_baked(d) * scale
		var dir := (curve.sample_baked(minf(d + 2.0, length)) - curve.sample_baked(maxf(d - 2.0, 0.0))).normalized()
		var side := dir.orthogonal()
		var line: Array[Vector3] = []
		for edge: Vector2 in [Vector2(-0.86, -0.02), Vector2(-0.7, 0.09), Vector2(-0.24, 0.07), Vector2(0.24, 0.07), Vector2(0.7, 0.09), Vector2(0.86, -0.02)]:
			var wobble := s.rng.randf_range(-0.05, 0.05) if absf(edge.x) > 0.5 else 0.0
			var q := p + side * (edge.x + wobble)
			line.append(Vector3(q.x, edge.y, q.y))
		if not previous.is_empty():
			for k in 5:
				var color := Look.ROAD_EDGE if k == 0 or k == 4 else (Look.ROAD.darkened(0.05) if k == 2 else Look.ROAD)
				var center := (previous[k] + line[k + 1]) / 2.0 + Vector3.DOWN * 3.0
				s.tri_out(previous[k], line[k], line[k + 1], center, s._vary(color, 0.03))
				s.tri_out(previous[k], line[k + 1], previous[k + 1], center, s._vary(color, 0.03))
		previous = line
		if s.rng.randf() < 0.4:
			var q := p + side * (0.92 if s.rng.randf() < 0.5 else -0.92)
			s.place(Vector3(q.x, 0.04, q.y), Vector3(0, s.rng.randf() * TAU, 0))
			s.surface = Shape.STONE
			s.ball(Vector3(0.15, 0.11, 0.12) * s.rng.randf_range(0.6, 1.3), Look.STONE, 0, 0.15)
			s.surface = Shape.DIRT
			s.at = Transform3D.IDENTITY
	return s.mesh()


static func pine(variant: int) -> Mesh:
	var s := Shape.new(200 + variant)
	var tiers := s.rng.randi_range(3, 4)
	var color := Color("35594a").lerp(Color("50714a"), s.rng.randf())
	s.lathe([Vector2(0.13, -0.3), Vector2(0.1, 0.5)], 6, [TRUNK], [Shape.WOOD])
	s.surface = Shape.LEAF
	for i in tiers:
		var k := 1.0 - float(i) / (tiers + 0.6)
		s.place(Vector3(0, 0.38 + i * 0.4, 0), Vector3(s.rng.randf_range(-0.06, 0.06), s.rng.randf() * TAU, s.rng.randf_range(-0.06, 0.06)))
		s.lathe([Vector2(0, 0.08), Vector2(0.64 * k, 0), Vector2(0.3 * k, 0.36), Vector2(0, 0.74)], 7, [color.darkened(0.3), color, color.lightened(0.1)])
	return s.mesh()


static func leafy(variant: int) -> Mesh:
	var s := Shape.new(300 + variant)
	var color := Color("c0762e").lerp(Color("d6a63a"), s.rng.randf())
	s.lathe([Vector2(0.14, -0.3), Vector2(0.09, 0.8)], 6, [TRUNK], [Shape.WOOD])
	s.surface = Shape.LEAF
	for i in s.rng.randi_range(2, 4):
		s.move(s.rng.randf_range(-0.28, 0.28), s.rng.randf_range(0.85, 1.35), s.rng.randf_range(-0.28, 0.28))
		s.ball(Vector3.ONE * s.rng.randf_range(0.36, 0.52), color.lightened(s.rng.randf_range(0.0, 0.12)), 1, 0.08)
	return s.mesh()


static func rock(variant: int) -> Mesh:
	var s := Shape.new(400 + variant)
	for i in s.rng.randi_range(1, 3):
		s.move(s.rng.randf_range(-0.25, 0.25), 0.05, s.rng.randf_range(-0.2, 0.2))
		s.ball(Vector3(0.3, 0.24, 0.26) * s.rng.randf_range(0.6, 1.2), Look.STONE.darkened(s.rng.randf_range(0.0, 0.15)), 1, 0.12)
	return s.mesh()


static func grass(variant: int) -> Mesh:
	var s := Shape.new(500 + variant)
	s.surface = Shape.LEAF
	for i in 4:
		var a := s.rng.randf() * TAU
		s.place(Vector3(cos(a), 0, sin(a)) * 0.09, Vector3(sin(a) * 0.4, 0, -cos(a) * 0.4))
		s.lathe([Vector2(0.035, -0.05), Vector2(0, s.rng.randf_range(0.2, 0.36))], 3, [Look.GRASS_DARK.lerp(Look.GRASS_LIGHT, s.rng.randf_range(-0.5, 0.6))])
	return s.mesh()


static func flower(variant: int) -> Mesh:
	var s := Shape.new(600 + variant)
	s.surface = Shape.LEAF
	for i in 3:
		var p := Vector2.from_angle(s.rng.randf() * TAU) * 0.16
		var h := s.rng.randf_range(0.22, 0.36)
		s.move(p.x, 0, p.y)
		s.lathe([Vector2(0.02, -0.05), Vector2(0.015, h)], 3, [Look.GRASS_DARK])
		s.move(p.x, h, p.y)
		s.ball(Vector3(0.09, 0.05, 0.09), [Color("9a6fb0"), Look.PAPER, Color("b887b8")][variant % 3], 0)
	return s.mesh()


## Скала со снегом на вершине.
static func crag(variant: int) -> Mesh:
	var s := Shape.new(700 + variant)
	for i in s.rng.randi_range(2, 4):
		var tall := s.rng.randf_range(1.1, 2.5) if i > 0 else 2.6
		var wide := tall * s.rng.randf_range(0.36, 0.46)
		var p := Vector2.from_angle(s.rng.randf() * TAU) * (0.0 if i == 0 else 0.9)
		s.place(Vector3(p.x, -0.3, p.y), Vector3(s.rng.randf_range(-0.12, 0.12), s.rng.randf() * TAU, s.rng.randf_range(-0.12, 0.12)))
		s.lathe([Vector2(wide * 1.3, 0), Vector2(wide, tall * 0.35), Vector2(wide * 0.68, tall * 0.6), Vector2(wide * 0.32, tall * 0.85), Vector2(0, tall)],
			s.rng.randi_range(5, 7), [Color("77736c"), Color("858178"), Color("918d84"), Color("9d9a92")])
	return s.mesh()


## Развалины старого королевства: колонны и стоячие камни.
static func ruin(variant: int) -> Mesh:
	var s := Shape.new(800 + variant)
	var tone := Color("a8a294")
	if variant % 2 == 0:
		for i in 3:
			var tall := s.rng.randf_range(0.4, 1.3)
			s.place(Vector3((i - 1) * 0.7, -0.1, s.rng.randf_range(-0.1, 0.1)), Vector3(0, 0, s.rng.randf_range(-0.08, 0.08)))
			s.lathe([Vector2(0.24, 0), Vector2(0.24, 0.16), Vector2(0.16, 0.2), Vector2(0.14, tall), Vector2(0.2, tall + 0.08), Vector2(0, tall + 0.1)], 8, [tone])
		s.place(Vector3(0.2, 0.08, 0.5), Vector3(PI / 2.0, 0.6, 0))
		s.lathe([Vector2(0, -0.4), Vector2(0.15, -0.4), Vector2(0.14, 0.4), Vector2(0, 0.4)], 8, [tone])
	else:
		for i in 5:
			var a := PI * (0.1 + i * 0.32)
			var tall := s.rng.randf_range(0.6, 1.15)
			s.place(Vector3(cos(a) * 0.8, tall / 2.0 - 0.1, -sin(a) * 0.6), Vector3(s.rng.randf_range(-0.15, 0.15), -a, s.rng.randf_range(-0.15, 0.15)))
			s.box(Vector3(0.2, tall, 0.34), tone.darkened(s.rng.randf_range(0.0, 0.15)), 0.7)
	return s.mesh()


## Горная застава. Ворота смотрят навстречу дороге, то есть против оси X.
static func castle() -> Mesh:
	var s := Shape.new(9)
	s.lathe([Vector2(1.95, -0.1), Vector2(1.7, 0.2), Vector2(0, 0.2)], 11, [WALL.darkened(0.25), Color("8a867c")])
	# Стена с зубцами и надвратная башня
	s.lathe([Vector2(1.42, 0.1), Vector2(1.32, 1.0), Vector2(1.4, 1.08), Vector2(1.4, 1.2), Vector2(1.2, 1.2), Vector2(1.2, 1.0), Vector2(0, 1.0)], 8,
		[WALL, WALL.darkened(0.1), WALL, WALL, WALL.darkened(0.2), Color("8a867c")])
	for i in 24:
		var a := TAU * (i + 0.5) / 24.0
		s.place(Vector3(cos(a) * 1.27, 1.28, sin(a) * 1.27), Vector3(0, -a, 0))
		s.box(Vector3(0.14, 0.2, 0.18), WALL)
	s.move(-1.3, 0.8, 0)
	s.box(Vector3(0.5, 1.5, 0.86), WALL.lightened(0.05), 0.92)
	# Главная башня и три малых, крыши высокие и острые
	_spire(s, Vector2(0.3, 0), 0.52, 2.7, 1.5)
	_spire(s, Vector2(0.35, -0.85), 0.32, 1.9, 1.1)
	_spire(s, Vector2(0.35, 0.85), 0.32, 1.75, 1.1)
	_spire(s, Vector2(-0.55, 0.62), 0.26, 1.5, 0.9)
	s.surface = Shape.WOOD
	s.move(-1.55, 0.5, 0)
	s.box(Vector3(0.08, 0.76, 0.5), TRUNK)
	s.surface = Shape.CLOTH
	for z: float in [-0.34, 0.34]:
		s.move(-1.57, 0.95, z)
		s.box(Vector3(0.03, 0.62, 0.17), Look.HEART)
	s.surface = Shape.WOOD
	s.move(0.3, 4.4, 0)
	s.box(Vector3(0.05, 0.6, 0.05), TRUNK)
	return s.mesh()


static func _spire(s: Shape, p: Vector2, r: float, tall: float, roof: float) -> void:
	s.surface = Shape.STONE
	s.move(p.x, 0, p.y)
	s.lathe([Vector2(r * 1.15, 0.1), Vector2(r, 0.6), Vector2(r * 0.92, tall - 0.2), Vector2(r * 1.2, tall)], 8, [WALL, WALL.lightened(0.06), WALL.darkened(0.1)])
	s.lathe([Vector2(0, tall - 0.01), Vector2(r * 1.32, tall), Vector2(r * 0.6, tall + roof * 0.45), Vector2(0, tall + roof)], 8, [ROOF.darkened(0.3), ROOF, ROOF.lightened(0.08)], [Shape.TILE])
	# Тёплый свет в окнах
	s.surface = Shape.GLOSS
	s.glow = 0.9
	for i in 6:
		var a := PI * 0.35 + i * PI / 4.0 * 1.0
		s.place(Vector3(p.x + cos(a) * r * 0.93, tall - 0.42, p.y + sin(a) * r * 0.93), Vector3(0, -a, 0))
		s.box(Vector3(0.05, 0.2, 0.09), Color("ffc261"))
	s.glow = 0.0
	s.surface = Shape.STONE


static func flag() -> Mesh:
	var s := Shape.new(8)
	s.surface = Shape.CLOTH
	s.move(0.35, 0, 0)
	s.box(Vector3(0.7, 0.3, 0.04), Look.HEART)
	return s.mesh()
