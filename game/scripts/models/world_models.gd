extends RefCounted
## Окружение: рельеф, дорога, деревья, камни и замок.

const Shape = preload("res://scripts/models/shape.gd")
const Look = preload("res://scripts/look.gd")
const WALL := Color("cbbd9f")
const TRUNK := Color("80573a")


## Солнце. Тени строит карта теней: сцена снимается со стороны солнца, и что оттуда не видно, то в тени.
static func sun(shadows: bool) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, -40, 0)
	light.light_color = Color("fff0d2")
	light.light_energy = 0.8
	light.shadow_enabled = shadows
	light.shadow_opacity = 0.9
	light.shadow_bias = 0.04
	light.shadow_normal_bias = 1.2
	light.shadow_blur = 1.3
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 54.0
	return light


## Небо видно только в отражениях: металлу и льду нужно что-то отражать.
static func air() -> Environment:
	var look := ProceduralSkyMaterial.new()
	look.sky_top_color = Color("a9c8e6")
	look.sky_horizon_color = Color("ffffff")
	look.ground_horizon_color = Color("e6e8d2")
	look.ground_bottom_color = Color("8f9f78")
	look.energy_multiplier = 1.25
	var sky := Sky.new()
	sky.sky_material = look
	var result := Environment.new()
	result.background_mode = Environment.BG_COLOR
	result.background_color = Look.GRASS_DARK
	result.sky = sky
	result.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	result.ambient_light_color = Color("b4cfea")
	result.ambient_light_energy = 0.36
	result.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	return result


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
	return away * (0.12 + 2.4 * maxf(0.0, noise.get_noise_2d(p.x, p.y) + 0.12))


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
	var color := Color("3f7d58").lerp(Color("5a9a55"), s.rng.randf())
	s.lathe([Vector2(0.13, -0.3), Vector2(0.1, 0.5)], 6, [TRUNK], [Shape.WOOD])
	s.surface = Shape.LEAF
	for i in tiers:
		var k := 1.0 - float(i) / (tiers + 0.6)
		s.place(Vector3(0, 0.38 + i * 0.4, 0), Vector3(s.rng.randf_range(-0.06, 0.06), s.rng.randf() * TAU, s.rng.randf_range(-0.06, 0.06)))
		s.lathe([Vector2(0, 0.08), Vector2(0.64 * k, 0), Vector2(0.3 * k, 0.36), Vector2(0, 0.74)], 7, [color.darkened(0.3), color, color.lightened(0.1)])
	return s.mesh()


static func leafy(variant: int) -> Mesh:
	var s := Shape.new(300 + variant)
	var color := Color("6fa544").lerp(Color("a3b545"), s.rng.randf())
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
		s.ball(Vector3(0.09, 0.05, 0.09), [Look.PAPER, Look.COIN, Color("e88fa0")][variant % 3], 0)
	return s.mesh()


## Замок. Ворота смотрят навстречу дороге, то есть против оси X.
static func castle() -> Mesh:
	var s := Shape.new(9)
	s.lathe([Vector2(1.9, -0.1), Vector2(1.75, 0.14), Vector2(0, 0.14)], 14, [Look.STONE, Color("a59c89")])
	s.move(0.1, 0.75, 0)
	s.box(Vector3(1.7, 1.3, 1.7), WALL)
	s.move(0.25, 1.75, 0)
	s.box(Vector3(0.95, 1.2, 0.95), WALL.darkened(0.04))
	s.move(0.25, 2.35, 0)
	s.lathe([Vector2(0, -0.02), Vector2(0.86, 0), Vector2(0, 0.95)], 4, [Look.HEART.darkened(0.3), Look.HEART], [Shape.TILE])
	s.surface = Shape.STONE
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		s.move(0.1 + corner.x * 0.88, 0, corner.y * 0.88)
		s.lathe([Vector2(0.4, 0.1), Vector2(0.32, 0.3), Vector2(0.3, 1.6), Vector2(0.4, 1.72), Vector2(0.4, 1.86), Vector2(0, 1.86)], 8, [Look.STONE, WALL, WALL, Look.STONE])
		s.lathe([Vector2(0, 1.84), Vector2(0.46, 1.86), Vector2(0, 2.65)], 8, [Look.HEART.darkened(0.3), Look.HEART], [Shape.TILE])
	s.surface = Shape.STONE
	for i in 4:
		for face in 4:
			s.at = Transform3D(Basis(Vector3.UP, face * PI / 2.0), Vector3(0.1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0.78, 1.5, (i - 1.5) * 0.34))
			s.box(Vector3(0.14, 0.2, 0.18), WALL)
	s.move(-0.76, 0.48, 0)
	s.surface = Shape.WOOD
	s.box(Vector3(0.06, 0.72, 0.56), TRUNK.darkened(0.4))
	s.place(Vector3(-0.76, 0.84, 0), Vector3(0, 0, PI / 2.0))
	s.lathe([Vector2(0.28, 0.0), Vector2(0.28, 0.03), Vector2(0, 0.03)], 10, [TRUNK.darkened(0.4)])
	for z: float in [-0.5, 0.5]:
		s.move(-0.76, 1.05, z)
		s.box(Vector3(0.05, 0.24, 0.14), Look.INK)
	s.move(0.25, 3.5, 0)
	s.box(Vector3(0.05, 0.7, 0.05), Look.INK)
	return s.mesh()


static func flag() -> Mesh:
	var s := Shape.new(8)
	s.surface = Shape.LEAF
	s.move(0.3, 0, 0)
	s.box(Vector3(0.6, 0.32, 0.04), Look.COIN)
	return s.mesh()
