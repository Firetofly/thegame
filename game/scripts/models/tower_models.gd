extends RefCounted
## Башни. Вид зависит от уровня: чем выше уровень, тем выше и богаче постройка.
## Перёд у всех моделей смотрит вдоль оси X.

const Shape = preload("res://scripts/models/shape.gd")
const Look = preload("res://scripts/look.gd")
const Crew = preload("res://scripts/models/crew_models.gd")
const WOOD := Color("8a6242")
const WOOD_DARK := Color("60432c")
const STONE_DARK := Color("8d877b")
const IRON := Color("8f9399")


## base: неподвижная часть, top_y: высота помоста, crew: где стоит живая часть (сама она в crew_models.gd),
## muzzle: с какой высоты вылетает снаряд, spin: крутится ли живая часть сама.
static func build(kind: String, level: int) -> Dictionary:
	match kind:
		"archer": return _archer(level)
		"catapult": return _catapult(level)
		_: return _rune(level)


static func empty_slot(active: bool) -> Mesh:
	var s := Shape.new(3)
	var top := Look.PAPER if active else Look.STONE
	s.lathe([Vector2(0.84, 0), Vector2(0.8, 0.16), Vector2(0.7, 0.2), Vector2(0.62, 0.14), Vector2(0, 0.14)], 12,
		[STONE_DARK, top, STONE_DARK, top.darkened(0.08)])
	for size: Vector3 in [Vector3(0.52, 0.06, 0.15), Vector3(0.15, 0.06, 0.52)]:
		s.move(0, 0.16, 0)
		s.box(size, Look.GOOD if active else Look.INK.lightened(0.25))
	return s.mesh()


## Сторожевая башня: каменный низ, деревянный помост, на нём стрелки в плащах, по одному на уровень.
static func _archer(level: int) -> Dictionary:
	var color: Color = Look.TOWER.archer
	var h := 0.75 + level * 0.28
	var s := Shape.new(10 + level)
	s.lathe([Vector2(0.8, 0), Vector2(0.72, 0.18), Vector2(0.54, 0.24), Vector2(0.44, h)], 8, [STONE_DARK, Look.STONE, Look.STONE])
	s.surface = Shape.WOOD
	s.lathe([Vector2(0.44, h), Vector2(0.68, h + 0.16), Vector2(0.68, h + 0.24), Vector2(0, h + 0.24)], 8, [WOOD_DARK, WOOD, WOOD])
	# Частокол по краю помоста
	for i in 16:
		var a := TAU * (i + 0.5) / 16.0
		s.place(Vector3(cos(a) * 0.62, h + 0.22, sin(a) * 0.62), Vector3(0, -a, 0))
		s.lathe([Vector2(0.06, 0), Vector2(0.055, 0.2 + (i % 2) * 0.05), Vector2(0, 0.32 + (i % 2) * 0.05)], 5, [WOOD, WOOD.lightened(0.25)])
	# Подпорки и знамёна
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4.0
		s.surface = Shape.WOOD
		s.place(Vector3(cos(a) * 0.54, h - 0.08, sin(a) * 0.54), Vector3(0, -a, -0.6))
		s.box(Vector3(0.08, 0.5, 0.08), WOOD_DARK)
	for i in level:
		var a := PI / 2.0 + (i - (level - 1) / 2.0) * 1.1
		s.surface = Shape.CLOTH
		s.place(Vector3(cos(a) * 0.71, h - 0.1, sin(a) * 0.71), Vector3(0, -a, 0))
		s.box(Vector3(0.03, 0.5, 0.26), color)
		s.place(Vector3(cos(a) * 0.73, h - 0.06, sin(a) * 0.73), Vector3(0, -a, 0))
		s.surface = Shape.GOLD
		s.box(Vector3(0.03, 0.14, 0.1), Look.COIN)
	# Вымпел на углу помоста
	var pole := Vector3(-0.42, h + 0.24, -0.46)
	s.surface = Shape.WOOD
	s.place(pole)
	s.lathe([Vector2(0.025, 0), Vector2(0.02, 0.62 + level * 0.1), Vector2(0, 0.62 + level * 0.1)], 5, [WOOD_DARK])
	s.surface = Shape.GOLD
	s.place(pole + Vector3(0, 0.63 + level * 0.1, 0))
	s.ball(Vector3.ONE * 0.04, Look.COIN, 0)
	s.surface = Shape.CLOTH
	s.place(pole + Vector3(0, 0.5 + level * 0.1, 0), Vector3(0, 0.5, 0))
	s.banner(Vector2(0.5, 0.2), Look.HEART if level == 3 else color.lightened(0.1), 0.15)
	var crew: Array = [[Vector3.ZERO], [Vector3(0.06, 0, -0.24), Vector3(0.06, 0, 0.24)], [Vector3(0.2, 0, 0), Vector3(-0.14, 0, -0.29), Vector3(-0.14, 0, 0.29)]][level - 1]
	return { "base": s.mesh(), "top_y": h + 0.24, "crew": crew, "muzzle": h + 0.72, "spin": false }


## Катапульта на каменном круге. С уровнем рама крупнее, появляется железо, потом золото.
static func _catapult(level: int) -> Dictionary:
	var color: Color = Look.TOWER.catapult
	var h := 0.26 + level * 0.1
	var s := Shape.new(20 + level)
	s.lathe([Vector2(0.86, 0), Vector2(0.82, 0.18), Vector2(0.76, 0.22), Vector2(0.72, h), Vector2(0.78, h + 0.06), Vector2(0.74, h + 0.12), Vector2(0, h + 0.12)], 10,
		[STONE_DARK, Look.STONE, Look.STONE, STONE_DARK, Look.STONE, STONE_DARK])
	for i in 3 + level * 2:
		var a := TAU * i / (3 + level * 2)
		s.surface = Shape.STONE
		s.place(Vector3(cos(a) * 0.74, h + 0.2, sin(a) * 0.74), Vector3(0, -a, 0))
		s.box(Vector3(0.12, 0.2, 0.2), Look.STONE)
	return { "base": s.mesh(), "top_y": h + 0.12, "crew": [Vector3.ZERO], "muzzle": h + 1.3, "spin": false }


## Круг древних камней, над которым парит глыба с горящими рунами.
static func _rune(level: int) -> Dictionary:
	var color: Color = Look.TOWER.rune
	var s := Shape.new(30 + level)
	s.lathe([Vector2(0.86, 0), Vector2(0.78, 0.16), Vector2(0.5, 0.22), Vector2(0, 0.24)], 9, [STONE_DARK, Look.STONE, Color("cddbe2")])
	var count := 3 + level
	for i in count:
		var a := TAU * i / count + 0.4
		var tall := s.rng.randf_range(0.42, 0.55) + level * 0.07
		var turn := Vector3(sin(a) * 0.12, -a, -cos(a) * 0.12)
		s.surface = Shape.STONE
		s.glow = 0.0
		s.place(Vector3(cos(a) * 0.62, 0.12 + tall / 2.0, sin(a) * 0.62), turn)
		s.box(Vector3(0.16, tall, 0.24), STONE_DARK.lightened(s.rng.randf_range(0.0, 0.12)), 0.75)
		s.glow = 0.8
		Crew.glyph(s, s.at * Transform3D(Basis.IDENTITY, Vector3(0.08, 0.02, 0)), color, i)
	s.surface = Shape.ICE
	s.glow = 0.12
	for i in 2 + level * 2:
		var a := TAU * i / (2 + level * 2)
		s.place(Vector3(cos(a) * 0.32, 0.2, sin(a) * 0.32), Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5))
		s.lathe([Vector2(0.06, 0), Vector2(0.07, 0.16), Vector2(0, 0.3)], 6, [color.lightened(0.2), color.lightened(0.5)])
	var big := 0.8 + level * 0.16
	return { "base": s.mesh(), "top_y": 0.6 + big * 0.5, "crew": [Vector3.ZERO], "muzzle": 0.6 + big * 0.6, "spin": true }


static func shot(kind: String) -> Mesh:
	var s := Shape.new(4)
	match kind:
		"archer":
			s.place(Vector3.ZERO, Vector3(0, 0, -PI / 2.0))
			s.lathe([Vector2(0.03, -0.4), Vector2(0.03, 0.1), Vector2(0.09, 0.1), Vector2(0, 0.34)], 5, [WOOD, WOOD, IRON], [Shape.WOOD, Shape.IRON])
		"catapult":
			s.ball(Vector3.ONE * 0.22, STONE_DARK, 1, 0.1)
		_:
			s.surface = Shape.ICE
			s.glow = 0.6
			var color: Color = Look.TOWER.rune
			s.lathe([Vector2(0, -0.22), Vector2(0.13, 0), Vector2(0, 0.28)], 6, [color.lightened(0.3), color.lightened(0.5)])
	return s.mesh()
