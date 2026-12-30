extends RefCounted
## Враги. Число variant меняет рога, шипы, пропорции и оттенок, поэтому в толпе они разные.

const Shape = preload("res://scripts/models/shape.gd")
const Look = preload("res://scripts/look.gd")
const VARIANTS := 6
const HORN := Color("f1e3c4")


static func build(kind: String, variant: int) -> Mesh:
	var s := Shape.new(100 + variant * 7)
	s.surface = Shape.SKIN
	var color: Color = Look.ENEMY[kind]
	color = Color.from_hsv(fposmod(color.h + s.rng.randf_range(-0.025, 0.025), 1.0), color.s, clampf(color.v * s.rng.randf_range(0.95, 1.25), 0, 1))
	match kind:
		"fast": _fast(s, color)
		"tank": _tank(s, color)
		_: _normal(s, color)
	return s.mesh()


static func _normal(s: Shape, color: Color) -> void:
	var tall := s.rng.randf_range(0.4, 0.5)
	s.move(0, tall + 0.08, 0)
	s.ball(Vector3(0.42, tall, 0.42), color, 1, 0.03)
	s.move(0.14, tall - 0.06, 0)
	s.ball(Vector3(0.31, tall * 0.68, 0.31), color.lightened(0.28), 1)
	_feet(s, 0.2, 0.13, color.darkened(0.3))
	_eyes(s, Vector3(0.34, tall + 0.24, 0.16), 0.115)
	var horns := s.rng.randi_range(1, 3)
	var length := s.rng.randf_range(0.2, 0.34)
	for i in horns:
		var z := (i - (horns - 1) / 2.0) * 0.32
		s.place(Vector3(-0.02, tall * 1.86 - absf(z) * 0.4, z), Vector3(z * 1.6, 0, 0.15))
		s.surface = Shape.HORN
		s.lathe([Vector2(0.09, 0), Vector2(0.05, length * 0.6), Vector2(0, length)], 5, [HORN])
		s.surface = Shape.SKIN


static func _fast(s: Shape, color: Color) -> void:
	var long := s.rng.randf_range(0.5, 0.6)
	s.move(0, 0.36, 0)
	s.ball(Vector3(long, 0.25, 0.25), color, 1, 0.02)
	s.move(long * 0.75, 0.46, 0)
	s.ball(Vector3(0.25, 0.22, 0.24), color.lightened(0.12), 1)
	s.place(Vector3(long * 0.75 + 0.2, 0.42, 0), Vector3(0, 0, -PI / 2.0))
	s.lathe([Vector2(0.11, 0), Vector2(0.04, 0.16), Vector2(0, 0.18)], 6, [HORN, Look.INK])
	_eyes(s, Vector3(long * 0.75 + 0.13, 0.55, 0.13), 0.075)
	var ear := s.rng.randf_range(0.26, 0.42)
	for side: float in [-1.0, 1.0]:
		s.place(Vector3(long * 0.62, 0.6, side * 0.13), Vector3(side * 0.35, 0, 0.6))
		s.lathe([Vector2(0.09, 0), Vector2(0.07, ear * 0.4), Vector2(0, ear)], 4, [color.darkened(0.15)])
		for x: float in [-0.25, 0.25]:
			s.place(Vector3(x, 0.12, side * 0.17), Vector3(0, 0, x * 1.4))
			s.box(Vector3(0.1, 0.26, 0.09), color.darkened(0.35))
	s.place(Vector3(-long * 0.85, 0.4, 0), Vector3(0, 0, 1.15))
	s.lathe([Vector2(0.06, 0), Vector2(0.15, 0.24), Vector2(0, 0.52)], 6, [color.darkened(0.1), HORN])


static func _tank(s: Shape, color: Color) -> void:
	s.move(0, 0.42, 0)
	s.ball(Vector3(0.62, 0.34, 0.54), color, 1, 0.03)
	# Железный панцирь из колец
	s.surface = Shape.IRON
	s.move(-0.06, 0.42, 0)
	s.lathe([Vector2(0.72, 0), Vector2(0.7, 0.16), Vector2(0.6, 0.2), Vector2(0.55, 0.36), Vector2(0.44, 0.4), Vector2(0.36, 0.52), Vector2(0, 0.6)], 9,
		[Color("8d99a3"), Color("6b7781"), Color("a4afb8"), Color("6b7781"), Color("8d99a3"), Color("b9c2c9")])
	s.surface = Shape.SKIN
	var spikes := s.rng.randi_range(5, 8)
	for i in spikes:
		var a := TAU * i / spikes
		s.place(Vector3(-0.06 + cos(a) * 0.6, 0.6, sin(a) * 0.6), Vector3(sin(a) * 0.9, 0, -cos(a) * 0.9))
		s.surface = Shape.HORN
		s.lathe([Vector2(0.08, 0), Vector2(0, s.rng.randf_range(0.18, 0.3))], 5, [HORN])
		s.surface = Shape.SKIN
	s.move(0.66, 0.4, 0)
	s.ball(Vector3(0.24, 0.22, 0.27), color.lightened(0.15), 1)
	_eyes(s, Vector3(0.82, 0.5, 0.14), 0.08)
	s.place(Vector3(0.84, 0.42, 0), Vector3(0, 0, -0.8))
	s.surface = Shape.HORN
	s.lathe([Vector2(0.09, 0), Vector2(0, 0.34)], 6, [HORN])
	s.surface = Shape.SKIN
	for x: float in [-0.35, 0.35]:
		for side: float in [-1.0, 1.0]:
			s.move(x, 0.12, side * 0.42)
			s.box(Vector3(0.22, 0.26, 0.2), color.darkened(0.25), 0.8)


static func _feet(s: Shape, apart: float, r: float, color: Color) -> void:
	for side: float in [-1.0, 1.0]:
		s.move(0.06, 0.08, side * apart)
		s.ball(Vector3(r * 1.3, 0.09, r), color, 0)


static func _eyes(s: Shape, pos: Vector3, r: float) -> void:
	s.surface = Shape.GLOSS
	for side: float in [-1.0, 1.0]:
		s.move(pos.x, pos.y, pos.z * side)
		s.ball(Vector3.ONE * r, Color.WHITE, 1)
		s.move(pos.x + r * 0.7, pos.y + r * 0.1, pos.z * side)
		s.ball(Vector3.ONE * r * 0.55, Look.INK, 1)
	s.surface = Shape.SKIN
