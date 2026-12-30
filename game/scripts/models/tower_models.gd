extends RefCounted
## Башни. Вид зависит от уровня: чем выше уровень, тем выше и богаче постройка.
## Перёд у всех моделей смотрит вдоль оси X.

const Shape = preload("res://scripts/models/shape.gd")
const Look = preload("res://scripts/look.gd")
const WOOD := Color("8a6242")
const WOOD_DARK := Color("60432c")
const STONE_DARK := Color("8d877b")
const IRON := Color("8f9399")
const SKIN := Color("e0b48c")


## base: неподвижная часть, top: поворотная, top_y: высота её оси, spin: крутится ли сама.
## У катапульты есть ещё arm: рычаг, который бросает, и arm_at: где его ось.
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
	var t := Shape.new(5)
	var places: Array = [[Vector2.ZERO], [Vector2(0.06, -0.22), Vector2(0.06, 0.22)], [Vector2(0.2, 0), Vector2(-0.14, -0.27), Vector2(-0.14, 0.27)]][level - 1]
	for p: Vector2 in places:
		_ranger(t, Vector3(p.x, 0, p.y), color)
	return { "base": s.mesh(), "top": t.mesh(), "top_y": h + 0.24, "spin": false }


static func _ranger(s: Shape, at: Vector3, color: Color) -> void:
	s.surface = Shape.CLOTH
	s.place(at)
	s.lathe([Vector2(0.2, 0), Vector2(0.13, 0.36), Vector2(0.06, 0.46)], 7, [color, color.lightened(0.1)])
	s.surface = Shape.SKIN
	s.place(at + Vector3(0.03, 0.53, 0))
	s.ball(Vector3.ONE * 0.1, SKIN, 1)
	s.surface = Shape.CLOTH
	s.place(at + Vector3(-0.03, 0.46, 0), Vector3(0, 0, 0.35))
	s.lathe([Vector2(0.14, 0), Vector2(0.13, 0.12), Vector2(0, 0.3)], 7, [color.darkened(0.1), color])
	s.place(at + Vector3(0.14, 0.34, 0.04), Vector3(0, 0, 0.1))
	s.box(Vector3(0.26, 0.06, 0.06), color.lightened(0.15))
	# Лук и стрела
	s.surface = Shape.WOOD
	for side: float in [-1.0, 1.0]:
		s.place(at + Vector3(0.26, 0.36 + side * 0.13, 0.04), Vector3(0, 0, side * 0.35))
		s.box(Vector3(0.04, 0.28, 0.04), WOOD.lightened(0.2))
	s.place(at + Vector3(0.12, 0.37, 0.04), Vector3(0, 0, -PI / 2.0))
	s.lathe([Vector2(0.014, 0), Vector2(0.014, 0.26), Vector2(0.035, 0.26), Vector2(0, 0.36)], 4, [Look.PAPER, IRON])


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
	var size := 0.9 + level * 0.1
	var t := Shape.new(6)
	t.surface = Shape.WOOD
	for side: float in [-1.0, 1.0]:
		t.move(0, 0.16, side * 0.26 * size)
		t.box(Vector3(1.05, 0.12, 0.1) * size, WOOD)
		for lean: float in [-0.45, 0.45]:
			t.place(Vector3(lean * 0.34, 0.42, side * 0.26 * size), Vector3(0, 0, lean))
			t.box(Vector3(0.09, 0.6 * size, 0.09), WOOD_DARK)
		for x: float in [-0.36, 0.36]:
			t.surface = Shape.WOOD
			t.place(Vector3(x * size, 0.14, side * 0.36 * size), Vector3(PI / 2.0, 0, 0))
			t.lathe([Vector2(0, -0.05), Vector2(0.17, -0.05), Vector2(0.17, 0.05), Vector2(0, 0.05)], 10, [WOOD_DARK, IRON if level > 1 else WOOD_DARK, WOOD],
				[Shape.WOOD, Shape.IRON if level > 1 else Shape.WOOD, Shape.WOOD])
		if level == 3:
			t.surface = Shape.GOLD
			t.move(0.55 * size, 0.18, side * 0.26 * size)
			t.ball(Vector3.ONE * 0.09, Look.COIN, 1)
			t.surface = Shape.WOOD
	for x: float in [-0.4, 0.4]:
		t.move(x * size, 0.18, 0)
		t.box(Vector3(0.1, 0.1, 0.56 * size), WOOD)
	t.surface = Shape.IRON if level > 1 else Shape.WOOD
	t.move(0, 0.62 * size, 0)
	t.box(Vector3(0.12, 0.12, 0.66 * size), IRON if level > 1 else WOOD)
	t.surface = Shape.CLOTH
	t.move(0.2, 0.5 * size, 0.33 * size)
	t.box(Vector3(0.3, 0.3, 0.03), color)
	var arm := Shape.new(8)
	arm.surface = Shape.WOOD
	arm.move(-0.32 * size, 0, 0)
	arm.box(Vector3(1.05 * size, 0.09, 0.1), WOOD.lightened(0.15))
	arm.surface = Shape.STONE
	arm.move(0.24 * size, -0.12, 0)
	arm.box(Vector3(0.22, 0.24, 0.26) * size, STONE_DARK)
	arm.surface = Shape.IRON
	arm.move(-0.84 * size, 0.0, 0)
	arm.lathe([Vector2(0, -0.06), Vector2(0.17, 0.0), Vector2(0.2, 0.1), Vector2(0.15, 0.1), Vector2(0, 0.02)], 8, [IRON])
	arm.surface = Shape.STONE
	arm.move(-0.84 * size, 0.14, 0)
	arm.ball(Vector3.ONE * (0.13 + level * 0.015), STONE_DARK, 1, 0.1)
	return { "base": s.mesh(), "top": t.mesh(), "top_y": h + 0.1, "spin": false,
		"arm": arm.mesh(), "arm_at": Vector3(0, 0.62 * size, 0) }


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
		_glyph(s, s.at * Transform3D(Basis.IDENTITY, Vector3(0.08, 0.02, 0)), color, i)
	s.surface = Shape.ICE
	s.glow = 0.12
	for i in 2 + level * 2:
		var a := TAU * i / (2 + level * 2)
		s.place(Vector3(cos(a) * 0.32, 0.2, sin(a) * 0.32), Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5))
		s.lathe([Vector2(0.06, 0), Vector2(0.07, 0.16), Vector2(0, 0.3)], 6, [color.lightened(0.2), color.lightened(0.5)])
	var t := Shape.new(7)
	var big := 0.8 + level * 0.16
	var r := 0.17 + level * 0.03
	t.lathe([Vector2(0, -big * 0.5), Vector2(r, -big * 0.2), Vector2(r * 0.85, big * 0.35), Vector2(0, big * 0.55)], 4, [STONE_DARK, Look.STONE, Color("dfe9ee")])
	t.glow = 0.85
	for side in 4:
		for row in 2:
			var turn := Basis(Vector3.UP, side * PI / 2.0 + PI / 4.0)
			_glyph(t, Transform3D(turn, turn * Vector3(r * 0.7, big * (row * 0.24 - 0.08), 0)), color, side + row)
	return { "base": s.mesh(), "top": t.mesh(), "top_y": 0.55 + big * 0.5, "spin": true }


## Свой знак из трёх чёрточек, на настоящие алфавиты не похож.
static func _glyph(s: Shape, where: Transform3D, color: Color, variant: int) -> void:
	s.surface = Shape.ICE
	for part: Array in [[Vector3(0, 0, 0), 0.0, 0.2], [Vector3(0, 0.05, 0.035), 0.8 if variant % 2 == 0 else -0.8, 0.1], [Vector3(0, -0.04, -0.035), -0.7 if variant % 3 == 0 else 0.7, 0.1]]:
		s.at = where * Transform3D(Basis(Vector3.RIGHT, part[1]), part[0])
		s.box(Vector3(0.03, part[2], 0.03), color.lightened(0.35))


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
