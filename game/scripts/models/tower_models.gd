extends RefCounted
## Башни. Вид зависит от уровня: чем выше уровень, тем выше и богаче постройка.
## Перёд у всех моделей смотрит вдоль оси X.

const Shape = preload("res://scripts/models/shape.gd")
const Look = preload("res://scripts/look.gd")
const WOOD := Color("9a6a42")
const WOOD_DARK := Color("74492d")
const STONE_DARK := Color("a59c89")
const IRON := Color("8f9baa")


## base: неподвижная часть, top: поворотная, top_y: высота её оси, spin: крутится ли сама.
static func build(kind: String, level: int) -> Dictionary:
	match kind:
		"archer": return _archer(level)
		"cannon": return _cannon(level)
		_: return _frost(level)


static func empty_slot(active: bool) -> Mesh:
	var s := Shape.new(3)
	var top := Look.PAPER if active else Look.STONE
	s.lathe([Vector2(0.84, 0), Vector2(0.8, 0.16), Vector2(0.7, 0.2), Vector2(0.62, 0.14), Vector2(0, 0.14)], 12,
		[STONE_DARK, top, STONE_DARK, top.darkened(0.08)])
	for size: Vector3 in [Vector3(0.52, 0.06, 0.15), Vector3(0.15, 0.06, 0.52)]:
		s.move(0, 0.16, 0)
		s.box(size, Look.GOOD if active else Look.INK.lightened(0.3))
	return s.mesh()


static func _archer(level: int) -> Dictionary:
	var color: Color = Look.TOWER.archer
	var h := 0.75 + level * 0.3
	var s := Shape.new(10 + level)
	s.lathe([Vector2(0.8, 0), Vector2(0.72, 0.18), Vector2(0.52, 0.24), Vector2(0.42, h), Vector2(0.62, h + 0.16), Vector2(0.62, h + 0.28), Vector2(0, h + 0.28)], 8,
		[STONE_DARK, Look.STONE, Look.STONE, WOOD_DARK, WOOD, WOOD],
		[Shape.STONE, Shape.STONE, Shape.STONE, Shape.WOOD])
	s.surface = Shape.TILE
	# Цветной пояс на каждый уровень
	for i in level:
		var y := 0.42 + i * 0.3
		var r := lerpf(0.52, 0.42, (y - 0.24) / (h - 0.24)) + 0.035
		s.at = Transform3D.IDENTITY
		s.lathe([Vector2(r - 0.05, y - 0.02), Vector2(r, y), Vector2(r, y + 0.1), Vector2(r - 0.05, y + 0.12)], 8, [color])
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		s.place(Vector3(cos(a) * 0.55, h + 0.37, sin(a) * 0.55), Vector3(0, -a, 0))
		s.box(Vector3(0.12, 0.2, 0.24), color if i % 2 == 0 else Look.PAPER)
	var t := Shape.new(5)
	t.surface = Shape.WOOD
	t.move(0, 0.1, 0)
	t.lathe([Vector2(0.13, -0.12), Vector2(0.1, 0.1), Vector2(0, 0.1)], 6, [WOOD_DARK])
	t.move(0.05, 0.24, 0)
	t.box(Vector3(0.95, 0.12, 0.16), WOOD)
	# Лук самострела из загнутых назад отрезков
	for side: float in [-1.0, 1.0]:
		t.place(Vector3(0.38, 0.27, side * 0.2), Vector3(0, side * 0.3, 0))
		t.box(Vector3(0.1, 0.1, 0.42), color)
		t.place(Vector3(0.24, 0.27, side * 0.5), Vector3(0, side * 0.75, 0))
		t.box(Vector3(0.08, 0.08, 0.3), color)
	t.surface = Shape.IRON
	for i in (3 if level == 3 else 1):
		var z := (i - (1 if level == 3 else 0)) * 0.12
		t.place(Vector3(0.3, 0.34, z), Vector3(0, 0, -PI / 2.0))
		t.lathe([Vector2(0.025, -0.4), Vector2(0.025, 0.3), Vector2(0.07, 0.3), Vector2(0, 0.48)], 5, [Look.PAPER, Look.INK])
	return { "base": s.mesh(), "top": t.mesh(), "top_y": h + 0.28, "spin": false }


static func _cannon(level: int) -> Dictionary:
	var color: Color = Look.TOWER.cannon
	var h := 0.4 + level * 0.12
	var s := Shape.new(20 + level)
	s.lathe([Vector2(0.84, 0), Vector2(0.8, 0.2), Vector2(0.72, 0.24), Vector2(0.66, h), Vector2(0.74, h + 0.08), Vector2(0.7, h + 0.16), Vector2(0, h + 0.16)], 10,
		[STONE_DARK, Look.STONE, Look.STONE, STONE_DARK, STONE_DARK, Look.STONE])
	for i in 5 + level:
		var a := TAU * i / (5 + level)
		s.place(Vector3(cos(a) * 0.72, 0.32, sin(a) * 0.72), Vector3(0, -a, 0))
		s.surface = Shape.IRON
		s.box(Vector3(0.14, 0.4, 0.2), IRON, 0.7)
	var t := Shape.new(6)
	t.surface = Shape.IRON
	color = IRON
	t.lathe([Vector2(0.52, 0), Vector2(0.5, 0.2), Vector2(0.32, 0.42), Vector2(0, 0.46)], 10, [color, color.lightened(0.12), color.lightened(0.2)])
	var r := 0.15 + level * 0.02
	var length := 0.85 + level * 0.08
	var barrels: Array[float] = [0.0]
	if level == 3:
		barrels = [-0.2, 0.2]
		r = 0.16
	for z in barrels:
		t.place(Vector3(0.1, 0.26, z), Vector3(0, 0, -PI / 2.0 + 0.12))
		t.lathe([Vector2(r * 1.1, -0.1), Vector2(r, length * 0.75), Vector2(r * 1.35, length * 0.76), Vector2(r * 1.35, length), Vector2(r * 0.8, length), Vector2(r * 0.7, length * 0.8), Vector2(0, length * 0.8)], 9,
			[color.darkened(0.25), color.darkened(0.25), Look.COIN if level > 1 else color, Look.COIN if level > 1 else color, Look.INK.darkened(0.4)],
			[Shape.IRON, Shape.IRON, Shape.GOLD if level > 1 else Shape.IRON, Shape.GOLD if level > 1 else Shape.IRON, Shape.DIRT])
	t.surface = Shape.GOLD
	t.move(0, 0.46, 0)
	t.ball(Vector3.ONE * 0.09, Look.COIN, 1)
	return { "base": s.mesh(), "top": t.mesh(), "top_y": h + 0.16, "spin": false }


static func _frost(level: int) -> Dictionary:
	var color: Color = Look.TOWER.frost
	var s := Shape.new(30 + level)
	s.lathe([Vector2(0.84, 0), Vector2(0.76, 0.2), Vector2(0.5, 0.34), Vector2(0, 0.36)], 9, [STONE_DARK, Look.STONE, Color("dfeaf0")])
	s.surface = Shape.ICE
	s.glow = 0.12
	# Кристаллы растут кругом, с уровнем их больше и они выше
	var count := 3 + level * 2
	for i in count:
		var a := TAU * i / count + s.rng.randf_range(-0.2, 0.2)
		var size := s.rng.randf_range(0.42, 0.6) + level * 0.08
		s.place(Vector3(cos(a) * 0.5, 0.22, sin(a) * 0.5), Vector3(sin(a) * 0.45, 0, -cos(a) * 0.45))
		_crystal(s, 0.12, size, color.lightened(s.rng.randf_range(0.0, 0.35)))
	var t := Shape.new(7)
	t.surface = Shape.ICE
	t.glow = 0.22
	var big := 0.95 + level * 0.2
	_crystal_double(t, 0.27 + level * 0.045, big, color)
	return { "base": s.mesh(), "top": t.mesh(), "top_y": 0.5 + big * 0.5, "spin": true }


static func _crystal(s: Shape, r: float, h: float, color: Color) -> void:
	s.lathe([Vector2(r * 0.8, 0), Vector2(r, h * 0.65), Vector2(0, h)], 6, [color, color.lightened(0.45)])


static func _crystal_double(s: Shape, r: float, h: float, color: Color) -> void:
	s.lathe([Vector2(0, -h * 0.5), Vector2(r, -h * 0.05), Vector2(r * 0.9, h * 0.2), Vector2(0, h * 0.6)], 6,
		[color, color.lightened(0.2), color.lightened(0.55)])


static func shot(kind: String) -> Mesh:
	var s := Shape.new(4)
	match kind:
		"archer":
			s.place(Vector3.ZERO, Vector3(0, 0, -PI / 2.0))
			s.lathe([Vector2(0.04, -0.4), Vector2(0.04, 0.1), Vector2(0.1, 0.1), Vector2(0, 0.34)], 5, [WOOD, Look.INK], [Shape.WOOD, Shape.IRON])
		"cannon":
			s.surface = Shape.IRON
			s.ball(Vector3.ONE * 0.2, Look.INK, 1)
		_:
			s.surface = Shape.ICE
			s.glow = 0.4
			_crystal_double(s, 0.13, 0.45, Color(Look.TOWER.frost).lightened(0.4))
	return s.mesh()
