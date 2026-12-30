extends RefCounted
## Башни. Вид зависит от уровня: чем выше уровень, тем выше и богаче постройка.
## Перёд у всех моделей смотрит вдоль оси X.

const Shape = preload("res://scripts/models/shape.gd")
const Look = preload("res://scripts/look.gd")
const STEEL := Color("7f89a3")
const DARK := Color("2a3047")
const CONCRETE := Color("666e86")


## base: неподвижная часть, top_y: высота помоста, crew: где стоит живая часть (сама она в crew_models.gd),
## muzzle: с какой высоты вылетает снаряд, spin: крутится ли живая часть сама.
static func build(kind: String, level: int) -> Dictionary:
	match kind:
		"gunner": return _nest(level)
		"mortar": return _battery(level)
		_: return _coil(level)


static func empty_slot(active: bool) -> Mesh:
	var s := Shape.new(3)
	s.surface = Shape.IRON
	s.lathe([Vector2(0.84, 0), Vector2(0.8, 0.13), Vector2(0.7, 0.16), Vector2(0.62, 0.12), Vector2(0, 0.12)], 8, [DARK, STEEL, DARK, DARK.lightened(0.1)])
	var color := Look.GOOD.lightened(0.5) if active else Look.CYAN
	s.surface = Shape.GLOSS
	s.glow = 0.95 if active else 0.6
	s.lathe([Vector2(0.735, 0.158), Vector2(0.7, 0.166)], 8, [color])
	for size: Vector3 in [Vector3(0.46, 0.04, 0.11), Vector3(0.11, 0.04, 0.46)]:
		s.move(0, 0.14, 0)
		s.box(size, color)
	return s.mesh()


## Вышка стрелков: бетонный низ, стальная ферма, площадка с перилами. По одному стрелку на уровень.
static func _nest(level: int) -> Dictionary:
	var color: Color = Look.TOWER.gunner
	var h := 0.75 + level * 0.28
	var s := Shape.new(10 + level)
	s.surface = Shape.STONE
	s.lathe([Vector2(0.8, 0), Vector2(0.74, 0.18), Vector2(0.52, 0.26), Vector2(0, 0.26)], 8, [CONCRETE.darkened(0.2), CONCRETE, CONCRETE.darkened(0.1)])
	s.surface = Shape.IRON
	s.lathe([Vector2(0.26, 0.2), Vector2(0.24, h)], 8, [DARK])
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4.0
		s.place(Vector3(cos(a) * 0.45, h / 2.0 + 0.1, sin(a) * 0.45), Vector3(0, -a, 0.06))
		s.box(Vector3(0.08, h, 0.08), STEEL)
		for tilt: float in [-0.62, 0.62]:
			s.place(Vector3(cos(a + PI / 4.0) * 0.33, h / 2.0 + 0.12, sin(a + PI / 4.0) * 0.33), Vector3(0, -a - PI / 4.0, 0) + Vector3(tilt, 0, 0))
			s.box(Vector3(0.03, h * 0.8, 0.03), STEEL.darkened(0.25))
	# Светящиеся кольца: сколько уровней, столько колец
	s.surface = Shape.GLOSS
	s.glow = 0.9
	for i in level:
		s.move(0, 0.34 + i * 0.2, 0)
		s.lathe([Vector2(0.262, 0), Vector2(0.262, 0.05)], 8, [color])
	s.glow = 0.0
	s.surface = Shape.TILE
	s.move(0, 0, 0)
	s.lathe([Vector2(0.44, h), Vector2(0.68, h + 0.12), Vector2(0.7, h + 0.24), Vector2(0, h + 0.24)], 8, [DARK, STEEL, STEEL.darkened(0.3)])
	s.surface = Shape.GLOSS
	s.glow = 0.9
	s.lathe([Vector2(0.695, h + 0.15), Vector2(0.705, h + 0.19)], 8, [color])
	s.glow = 0.0
	# Перила и бронелисты
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		s.surface = Shape.IRON
		s.place(Vector3(cos(a + PI / 8.0) * 0.65, h + 0.36, sin(a + PI / 8.0) * 0.65))
		s.box(Vector3(0.035, 0.28, 0.035), STEEL)
		s.place(Vector3(cos(a) * 0.62, h + 0.49, sin(a) * 0.62), Vector3(0, -a, 0))
		s.box(Vector3(0.03, 0.03, 0.5), STEEL.lightened(0.1))
		if i % 2 == 0 or level == 3:
			s.surface = Shape.TILE
			s.place(Vector3(cos(a) * 0.63, h + 0.36, sin(a) * 0.63), Vector3(0, -a, 0))
			s.box(Vector3(0.03, 0.19, 0.38), Color("3d4a72"))
	# Мачта: антенна, огонёк и голографический вымпел
	var pole := Vector3(-0.42, h + 0.24, -0.46)
	s.surface = Shape.IRON
	s.place(pole)
	s.lathe([Vector2(0.03, 0), Vector2(0.018, 0.72 + level * 0.1), Vector2(0, 0.72 + level * 0.1)], 5, [DARK])
	for i in 3:
		s.place(pole + Vector3(0, 0.35 + i * 0.09, 0))
		s.box(Vector3(0.2 - i * 0.05, 0.015, 0.015), STEEL)
	s.surface = Shape.GLOSS
	s.glow = 0.95
	s.place(pole + Vector3(0, 0.74 + level * 0.1, 0))
	s.ball(Vector3.ONE * 0.035, Look.PINK, 0)
	s.glow = 0.7
	s.place(pole + Vector3(0, 0.58 + level * 0.1, 0), Vector3(0, 0.5, 0))
	s.banner(Vector2(0.46, 0.18), color, 0.3)
	s.glow = 0.0
	var crew: Array = [[Vector3.ZERO], [Vector3(0.06, 0, -0.24), Vector3(0.06, 0, 0.24)], [Vector3(0.2, 0, 0), Vector3(-0.14, 0, -0.29), Vector3(-0.14, 0, 0.29)]][level - 1]
	return { "base": s.mesh(), "top_y": h + 0.24, "crew": crew, "muzzle": h + 0.7, "spin": false }


## Огневая позиция мортиры. С уровнем площадка выше, а по краю больше бронеплит.
static func _battery(level: int) -> Dictionary:
	var color: Color = Look.TOWER.mortar
	var h := 0.2 + level * 0.1
	var s := Shape.new(20 + level)
	s.lathe([Vector2(0.88, 0), Vector2(0.84, 0.14), Vector2(0.78, 0.18), Vector2(0.78, h), Vector2(0.84, h + 0.05), Vector2(0.8, h + 0.1), Vector2(0, h + 0.1)], 10,
		[CONCRETE.darkened(0.25), CONCRETE, CONCRETE.darkened(0.1), STEEL, STEEL, DARK.lightened(0.1)], [Shape.STONE, Shape.STONE, Shape.STONE, Shape.IRON, Shape.IRON, Shape.TILE])
	s.surface = Shape.GLOSS
	s.glow = 0.9
	s.lathe([Vector2(0.845, h + 0.04), Vector2(0.835, h + 0.07)], 10, [color])
	s.glow = 0.0
	for i in 3 + level * 2:
		var a := TAU * i / (3 + level * 2)
		s.surface = Shape.TILE
		s.place(Vector3(cos(a) * 0.79, h + 0.17, sin(a) * 0.79), Vector3(0, -a, 0.15))
		s.box(Vector3(0.05, 0.22, 0.26), Color("5a5266"), 0.85)
		s.surface = Shape.GLOSS
		s.glow = 0.8
		s.place(Vector3(cos(a) * 0.82, h + 0.17, sin(a) * 0.82), Vector3(0, -a, 0.15))
		s.box(Vector3(0.012, 0.03, 0.16), color)
		s.glow = 0.0
	return { "base": s.mesh(), "top_y": h + 0.1, "crew": [Vector3.ZERO], "muzzle": h + 1.1, "spin": false }


## Основание катушки: излучатели по кругу и кабели к ним.
static func _coil(level: int) -> Dictionary:
	var color: Color = Look.TOWER.emp
	var s := Shape.new(30 + level)
	s.surface = Shape.TILE
	s.lathe([Vector2(0.86, 0), Vector2(0.8, 0.14), Vector2(0.55, 0.2), Vector2(0.4, 0.2), Vector2(0.3, 0.34), Vector2(0, 0.34)], 9, [CONCRETE.darkened(0.2), STEEL, DARK.lightened(0.08), DARK, STEEL])
	s.surface = Shape.GLOSS
	s.glow = 0.95
	s.lathe([Vector2(0.24, 0.345), Vector2(0, 0.36)], 9, [color.lightened(0.2)])
	s.lathe([Vector2(0.56, 0.198), Vector2(0.52, 0.206)], 9, [color])
	s.glow = 0.0
	var count := 3 + level
	for i in count:
		var a := TAU * i / count + 0.4
		var tall := 0.5 + level * 0.09
		s.surface = Shape.IRON
		s.place(Vector3(cos(a) * 0.66, 0.1 + tall / 2.0, sin(a) * 0.66), Vector3(0, -a, 0.14))
		s.box(Vector3(0.12, tall, 0.16), DARK.lightened(0.08), 0.6)
		s.place(Vector3(cos(a) * 0.6, 0.14 + tall, sin(a) * 0.6), Vector3(0, -a, 0.6))
		s.lathe([Vector2(0.07, -0.05), Vector2(0.045, 0.05), Vector2(0, 0.06)], 7, [STEEL])
		s.surface = Shape.GLOSS
		s.glow = 0.95
		s.ball(Vector3.ONE * 0.05, color.lightened(0.3), 0)
		for k in 3:
			s.place(Vector3(cos(a) * 0.595, 0.2 + k * tall * 0.24, sin(a) * 0.595), Vector3(0, -a, 0.14))
			s.box(Vector3(0.03, 0.03, 0.1), color)
		s.glow = 0.0
		s.surface = Shape.TILE
		s.place(Vector3(cos(a) * 0.46, 0.2, sin(a) * 0.46), Vector3(0, -a, 0))
		s.box(Vector3(0.3, 0.05, 0.05), Color("1b2033"))
	var big := 0.8 + level * 0.16
	return { "base": s.mesh(), "top_y": 0.6 + big * 0.5, "crew": [Vector3.ZERO], "muzzle": 0.6 + big * 0.6, "spin": true }


static func shot(kind: String) -> Mesh:
	var s := Shape.new(4)
	match kind:
		"gunner": # трассер
			s.surface = Shape.GLOSS
			s.glow = 0.95
			s.place(Vector3.ZERO, Vector3(0, 0, -PI / 2.0))
			s.lathe([Vector2(0, -0.5), Vector2(0.035, 0.05), Vector2(0, 0.22)], 5, [Look.TOWER.gunner, Look.TOWER.gunner.lightened(0.6)])
		"mortar":
			s.surface = Shape.TILE
			s.place(Vector3.ZERO, Vector3(0, 0, -PI / 2.0))
			s.lathe([Vector2(0.05, -0.2), Vector2(0.12, -0.1), Vector2(0.12, 0.08), Vector2(0, 0.24)], 8, [DARK, Color("a84a2c"), STEEL])
			s.surface = Shape.GLOSS
			s.glow = 0.95
			s.lathe([Vector2(0, -0.55), Vector2(0.09, -0.2), Vector2(0, -0.18)], 6, [Look.TOWER.mortar.lightened(0.2)])
		_:
			s.surface = Shape.GLOSS
			s.glow = 0.95
			s.ball(Vector3.ONE * 0.15, Look.TOWER.emp.lightened(0.45), 1, 0.25)
	return s.mesh()
