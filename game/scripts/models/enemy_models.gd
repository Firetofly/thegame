extends RefCounted
## Враги. Число variant меняет оружие, доспехи, пропорции и оттенок, поэтому в толпе они разные.
## Ноги должны быть ниже HIP: ими шагает шейдер enemy.

const Shape = preload("res://scripts/models/shape.gd")
const Look = preload("res://scripts/look.gd")
const VARIANTS := 6
const HIP := { "goblin": 0.34, "wolf": 0.4, "troll": 0.5 }
const BONE := Color("e6d9bd")
const IRON := Color("8d8f92")
const LEATHER := Color("6b4a32")
const WOOD := Color("7a5638")


static func build(kind: String, variant: int) -> Mesh:
	var s := Shape.new(100 + variant * 7)
	s.surface = Shape.SKIN
	var color: Color = Look.ENEMY[kind]
	color = Color.from_hsv(fposmod(color.h + s.rng.randf_range(-0.03, 0.03), 1.0), color.s, clampf(color.v * s.rng.randf_range(0.85, 1.2), 0, 1))
	match kind:
		"wolf": _wolf(s, color)
		"troll": _troll(s, color, variant)
		_: _goblin(s, color, variant)
	return s.mesh()


static func _goblin(s: Shape, color: Color, variant: int) -> void:
	var cloth := [LEATHER, Color("7d3b30"), Color("4f4a5c")][variant % 3] as Color
	for side: float in [-1.0, 1.0]:
		s.move(0, 0.18, side * 0.13)
		s.box(Vector3(0.13, 0.36, 0.12), cloth.darkened(0.3))
		s.move(0.06, 0.04, side * 0.13)
		s.box(Vector3(0.24, 0.08, 0.14), LEATHER.darkened(0.4))
	s.surface = Shape.CLOTH
	s.place(Vector3(0, 0.28, 0), Vector3(0, 0, -0.18))
	s.lathe([Vector2(0.27, 0), Vector2(0.23, 0.2), Vector2(0.26, 0.38), Vector2(0.1, 0.48)], 8, [cloth, cloth.lightened(0.08), cloth])
	s.surface = Shape.IRON
	s.place(Vector3(0.03, 0.42, 0), Vector3(0, 0, -0.18))
	s.lathe([Vector2(0.245, 0), Vector2(0.245, 0.06)], 8, [IRON])
	# Голова с длинными ушами и носом
	s.surface = Shape.SKIN
	s.move(0.14, 0.86, 0)
	s.ball(Vector3(0.21, 0.19, 0.2), color, 1, 0.03)
	var ear := s.rng.randf_range(0.28, 0.42)
	for side: float in [-1.0, 1.0]:
		s.place(Vector3(0.1, 0.88, side * 0.16), Vector3(side * 1.25, 0, 0.35))
		s.lathe([Vector2(0.08, 0), Vector2(0.06, ear * 0.4), Vector2(0, ear)], 4, [color.lightened(0.1)])
	s.place(Vector3(0.3, 0.85, 0), Vector3(0, 0, -1.9))
	s.lathe([Vector2(0.055, 0), Vector2(0, s.rng.randf_range(0.14, 0.24))], 5, [color.darkened(0.1)])
	_eyes(s, Vector3(0.3, 0.91, 0.085), 0.05, Color("ffd84a"))
	if variant % 2 == 0:
		s.surface = Shape.IRON
		s.place(Vector3(0.1, 0.93, 0), Vector3(0, 0, 0.12))
		s.lathe([Vector2(0.23, 0), Vector2(0.2, 0.1), Vector2(0.05, 0.2), Vector2(0, 0.32)], 8, [IRON])
	# Руки, оружие, щит
	s.surface = Shape.SKIN
	for side: float in [-1.0, 1.0]:
		s.place(Vector3(0.14, 0.54, side * 0.29), Vector3(0, 0, 0.9))
		s.box(Vector3(0.09, 0.32, 0.09), color)
	s.surface = Shape.WOOD
	s.place(Vector3(0.28, 0.5, 0.31), Vector3(0, 0, -0.35))
	match variant % 3:
		0:
			s.lathe([Vector2(0.025, -0.45), Vector2(0.025, 0.55), Vector2(0.06, 0.55), Vector2(0, 0.78)], 5, [WOOD, IRON], [Shape.WOOD, Shape.IRON])
		1:
			s.lathe([Vector2(0.03, -0.1), Vector2(0.04, 0.2), Vector2(0.1, 0.34), Vector2(0.09, 0.5), Vector2(0, 0.54)], 6, [WOOD])
		_:
			s.surface = Shape.IRON
			s.at *= Transform3D(Basis.IDENTITY, Vector3(0, 0.26, 0))
			s.box(Vector3(0.1, 0.5, 0.03), IRON.lightened(0.15), 0.4)
	if variant % 3 != 1:
		s.place(Vector3(0.3, 0.5, -0.3), Vector3(0, 0, -PI / 2.0))
		s.lathe([Vector2(0.24, 0), Vector2(0.24, 0.04), Vector2(0.08, 0.06), Vector2(0, 0.12)], 9, [IRON, cloth.lightened(0.1), IRON], [Shape.IRON, Shape.WOOD, Shape.IRON])


static func _wolf(s: Shape, color: Color) -> void:
	var long := s.rng.randf_range(0.42, 0.5)
	s.surface = Shape.LEAF
	s.move(-0.08, 0.52, 0)
	s.ball(Vector3(long, 0.21, 0.19), color, 1, 0.04)
	s.move(0.24, 0.58, 0)
	s.ball(Vector3(0.27, 0.27, 0.24), color.darkened(0.15), 1, 0.1)
	s.move(0.5, 0.72, 0)
	s.ball(Vector3(0.19, 0.16, 0.16), color.lightened(0.08), 1)
	s.place(Vector3(0.6, 0.69, 0), Vector3(0, 0, -PI / 2.0 - 0.12))
	s.lathe([Vector2(0.1, 0), Vector2(0.06, 0.2), Vector2(0.045, 0.22), Vector2(0, 0.26)], 6, [color.lightened(0.25), Look.INK])
	_eyes(s, Vector3(0.63, 0.77, 0.085), 0.04, Color("ffb52e"))
	s.surface = Shape.LEAF
	for side: float in [-1.0, 1.0]:
		s.place(Vector3(0.42, 0.83, side * 0.1), Vector3(side * 0.2, 0, 0.35))
		s.lathe([Vector2(0.07, 0), Vector2(0, s.rng.randf_range(0.18, 0.26))], 4, [color.darkened(0.25)])
		for x: float in [-0.36, 0.24]:
			s.move(x, 0.21, side * 0.12)
			s.box(Vector3(0.09, 0.42, 0.08), color.darkened(0.2), 1.3)
	s.place(Vector3(-long - 0.02, 0.56, 0), Vector3(0, 0, 1.9))
	s.lathe([Vector2(0.05, 0), Vector2(0.11, 0.2), Vector2(0, 0.5)], 6, [color.darkened(0.1), color.lightened(0.15)])


static func _troll(s: Shape, color: Color, variant: int) -> void:
	s.surface = Shape.STONE
	for side: float in [-1.0, 1.0]:
		s.move(0, 0.27, side * 0.27)
		s.box(Vector3(0.34, 0.54, 0.3), color.darkened(0.2), 0.85)
		s.move(0.1, 0.07, side * 0.27)
		s.box(Vector3(0.46, 0.14, 0.34), color.darkened(0.3))
	s.place(Vector3(0, 0.95, 0), Vector3(0, 0, -0.2))
	s.ball(Vector3(0.48, 0.55, 0.56), color, 1, 0.07)
	s.surface = Shape.CLOTH
	s.move(0, 0.5, 0)
	s.lathe([Vector2(0.5, -0.14), Vector2(0.46, 0.14)], 9, [LEATHER])
	# Мох на спине
	s.surface = Shape.LEAF
	for i in 5:
		s.move(s.rng.randf_range(-0.4, -0.1), s.rng.randf_range(1.15, 1.4), s.rng.randf_range(-0.35, 0.35))
		s.ball(Vector3(0.18, 0.08, 0.16) * s.rng.randf_range(0.7, 1.2), Look.GRASS_DARK, 0, 0.1)
	# Железо: нагрудник и наплечники
	s.surface = Shape.IRON
	s.place(Vector3(0.34, 1.0, 0), Vector3(0, 0, -PI / 2.0 - 0.2))
	s.lathe([Vector2(0.4, 0), Vector2(0.33, 0.14), Vector2(0, 0.2)], 8, [IRON])
	for side: float in [-1.0, 1.0]:
		s.surface = Shape.IRON
		s.place(Vector3(0, 1.28, side * 0.52), Vector3(side * 0.5, 0, 0))
		s.lathe([Vector2(0.27, -0.08), Vector2(0.22, 0.08), Vector2(0, 0.17)], 8, [IRON])
		if variant % 2 == 0:
			s.surface = Shape.HORN
			s.place(Vector3(0, 1.4, side * 0.6), Vector3(side * 0.6, 0, 0))
			s.lathe([Vector2(0.06, 0), Vector2(0, 0.26)], 5, [BONE])
		s.surface = Shape.STONE
		s.place(Vector3(0.12, 0.95, side * 0.62), Vector3(0, 0, 0.25))
		s.box(Vector3(0.22, 0.6, 0.22), color.lightened(0.06))
		s.place(Vector3(0.24, 0.6, side * 0.62))
		s.ball(Vector3.ONE * 0.18, color.lightened(0.06), 1, 0.06)
	# Маленькая голова с клыками
	s.move(0.4, 1.42, 0)
	s.ball(Vector3(0.23, 0.22, 0.22), color.lightened(0.1), 1, 0.05)
	s.move(0.56, 1.36, 0)
	s.ball(Vector3(0.12, 0.09, 0.15), color.lightened(0.16), 1)
	_eyes(s, Vector3(0.58, 1.48, 0.1), 0.045, Color("ff8a3c"))
	s.surface = Shape.HORN
	for side: float in [-1.0, 1.0]:
		s.move(0.64, 1.36, side * 0.09)
		s.lathe([Vector2(0.035, 0), Vector2(0, 0.14)], 5, [BONE])
	# Дубина из целого ствола
	s.surface = Shape.WOOD
	s.place(Vector3(0.3, 0.62, 0.64), Vector3(0.15, 0, -0.9))
	s.lathe([Vector2(0.06, -0.25), Vector2(0.09, 0.4), Vector2(0.18, 0.75), Vector2(0.16, 1.05), Vector2(0, 1.1)], 7, [WOOD, WOOD, WOOD.darkened(0.1), WOOD.lightened(0.25)])


static func _eyes(s: Shape, pos: Vector3, r: float, color: Color) -> void:
	s.surface = Shape.GLOSS
	for side: float in [-1.0, 1.0]:
		s.glow = 0.5
		s.move(pos.x, pos.y, pos.z * side)
		s.ball(Vector3.ONE * r, color, 1)
		s.glow = 0.0
		s.move(pos.x + r * 0.8, pos.y, pos.z * side)
		s.ball(Vector3.ONE * r * 0.45, Look.INK, 0)
	s.surface = Shape.SKIN
