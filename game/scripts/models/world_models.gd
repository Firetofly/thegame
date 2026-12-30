extends RefCounted
## Окружение: рельеф, дорога, деревья, камни и замок.

const Shape = preload("res://scripts/models/shape.gd")
const Look = preload("res://scripts/look.gd")
const WALL := Color("dccfb4")
const TRUNK := Color("80573a")


## Земля. flat(точка) отвечает, сколько метров до ближайшей дороги или площадки: рядом с ними ровно.
static func ground(area: Rect2, cell: float, flat: Callable, p_seed: int) -> Mesh:
	var noise := FastNoiseLite.new()
	noise.seed = p_seed
	noise.frequency = 0.09
	var s := Shape.new(p_seed)
	var columns := int(area.size.x / cell)
	var rows := int(area.size.y / cell)
	var points: Array[Vector3] = []
	for z in rows + 1:
		for x in columns + 1:
			var p := area.position + Vector2(x, z) * cell
			if x > 0 and z > 0 and x < columns and z < rows:
				p += Vector2(s.rng.randf_range(-0.25, 0.25), s.rng.randf_range(-0.25, 0.25)) * cell
			points.append(Vector3(p.x, height(p, flat, noise), p.y))
	for z in rows:
		for x in columns:
			var i := z * (columns + 1) + x
			var a := points[i]
			var b := points[i + 1]
			var c := points[i + columns + 2]
			var d := points[i + columns + 1]
			for face: Array in [[a, b, c], [a, c, d]]:
				var m: Vector3 = (face[0] + face[1] + face[2]) / 3.0
				var tone := clampf(0.5 + noise.get_noise_2d(m.x * 2.5 + 50.0, m.z * 2.5) * 1.1 + s.rng.randf_range(-0.12, 0.12), 0.0, 1.0)
				s.tri(face[0], face[1], face[2], Look.GRASS_DARK.lerp(Look.GRASS_LIGHT, tone))
	return s.mesh()


static func height(p: Vector2, flat: Callable, noise: FastNoiseLite) -> float:
	var away := smoothstep(1.0, 5.0, flat.call(p))
	return away * (0.12 + 1.6 * maxf(0.0, noise.get_noise_2d(p.x, p.y) + 0.12))


## Дорога: лента вдоль кривой с неровным краем и камешками по бокам.
static func road(curve: Curve2D, scale: float) -> Mesh:
	var s := Shape.new(12)
	var length := curve.get_baked_length()
	var steps := int(length * scale / 0.3)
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
			s.ball(Vector3(0.15, 0.11, 0.12) * s.rng.randf_range(0.6, 1.3), Look.STONE, 0, 0.15)
			s.at = Transform3D.IDENTITY
	return s.mesh()


static func pine(variant: int) -> Mesh:
	var s := Shape.new(200 + variant)
	var tiers := s.rng.randi_range(3, 4)
	var color := Color("3f7d58").lerp(Color("5a9a55"), s.rng.randf())
	s.lathe([Vector2(0.13, -0.3), Vector2(0.1, 0.5)], 6, [TRUNK])
	for i in tiers:
		var k := 1.0 - float(i) / (tiers + 0.6)
		s.place(Vector3(0, 0.38 + i * 0.4, 0), Vector3(s.rng.randf_range(-0.06, 0.06), s.rng.randf() * TAU, s.rng.randf_range(-0.06, 0.06)))
		s.lathe([Vector2(0, 0.08), Vector2(0.64 * k, 0), Vector2(0.3 * k, 0.36), Vector2(0, 0.74)], 7, [color.darkened(0.3), color, color.lightened(0.1)])
	return s.mesh()


static func leafy(variant: int) -> Mesh:
	var s := Shape.new(300 + variant)
	var color := Color("6fa544").lerp(Color("a3b545"), s.rng.randf())
	s.lathe([Vector2(0.14, -0.3), Vector2(0.09, 0.8)], 6, [TRUNK])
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


static func tuft(variant: int) -> Mesh:
	var s := Shape.new(500 + variant)
	for i in 5:
		var a := s.rng.randf() * TAU
		s.place(Vector3(cos(a), 0, sin(a)) * 0.1, Vector3(sin(a) * 0.4, 0, -cos(a) * 0.4))
		s.lathe([Vector2(0.035, -0.05), Vector2(0, s.rng.randf_range(0.2, 0.34))], 3, [Look.GRASS_DARK.darkened(0.08)])
	if variant % 2 == 0:
		s.move(0.05, 0.3, 0)
		s.ball(Vector3(0.09, 0.05, 0.09), [Look.PAPER, Look.COIN, Color("e88fa0")][variant / 2 % 3], 0)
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
	s.lathe([Vector2(0, -0.02), Vector2(0.86, 0), Vector2(0, 0.95)], 4, [Look.HEART.darkened(0.3), Look.HEART])
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		s.move(0.1 + corner.x * 0.88, 0, corner.y * 0.88)
		s.lathe([Vector2(0.4, 0.1), Vector2(0.32, 0.3), Vector2(0.3, 1.6), Vector2(0.4, 1.72), Vector2(0.4, 1.86), Vector2(0, 1.86)], 8, [Look.STONE, WALL, WALL, Look.STONE])
		s.lathe([Vector2(0, 1.84), Vector2(0.46, 1.86), Vector2(0, 2.65)], 8, [Look.HEART.darkened(0.3), Look.HEART])
	for i in 4:
		for face in 4:
			s.at = Transform3D(Basis(Vector3.UP, face * PI / 2.0), Vector3(0.1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0.78, 1.5, (i - 1.5) * 0.34))
			s.box(Vector3(0.14, 0.2, 0.18), WALL)
	s.move(-0.76, 0.48, 0)
	s.box(Vector3(0.06, 0.72, 0.56), Look.INK)
	s.place(Vector3(-0.76, 0.84, 0), Vector3(0, 0, PI / 2.0))
	s.lathe([Vector2(0.28, 0.0), Vector2(0.28, 0.03), Vector2(0, 0.03)], 10, [Look.INK])
	for z: float in [-0.5, 0.5]:
		s.move(-0.76, 1.05, z)
		s.box(Vector3(0.05, 0.24, 0.14), Look.INK)
	s.move(0.25, 3.5, 0)
	s.box(Vector3(0.05, 0.7, 0.05), Look.INK)
	return s.mesh()


static func flag() -> Mesh:
	var s := Shape.new(8)
	s.move(0.3, 0, 0)
	s.box(Vector3(0.6, 0.32, 0.04), Look.COIN)
	return s.mesh()
