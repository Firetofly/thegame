extends RefCounted
## Враги: части тела и их движения. Число variant меняет оружие, доспехи и оттенок, поэтому в толпе они разные.
## Каждая часть строится вокруг своего сустава, скелет собирает их в фигуру (см. rig.gd).

const Shape = preload("res://scripts/models/shape.gd")
const Rig = preload("res://scripts/models/rig.gd")
const Look = preload("res://scripts/look.gd")
const VARIANTS := 6
const SIZE := { "goblin": 1.25, "wolf": 1.2, "troll": 1.05 }
## Метров дороги за один цикл шагов. Менять вместе с длиной шага ниже, иначе ноги скользят.
const CYCLE := { "goblin": 1.3, "wolf": 2.1, "troll": 1.25 }
const FALLS := { "goblin": ["back", "front"], "wolf": ["side"], "troll": ["front"] }
const FALL_SECONDS := { "goblin": 0.75, "wolf": 0.7, "troll": 1.2 }
const BONE := Color("e6d9bd")
const IRON := Color("8d8f92")
const LEATHER := Color("6b4a32")
const WOOD := Color("7a5638")

static var _rigs := {}


static func rig(kind: String) -> Rig:
	if not _rigs.has(kind):
		var r := Rig.new()
		match kind:
			"wolf": _wolf_moves(r)
			"troll": _troll_moves(r)
			_: _goblin_moves(r)
		r.finish(Color("ffd9b0"))
		_rigs[kind] = r
	return _rigs[kind]


static func build(kind: String, variant: int) -> Mesh:
	var s := Shape.new(100 + variant * 7)
	var color: Color = Look.ENEMY[kind]
	color = Color.from_hsv(fposmod(color.h + s.rng.randf_range(-0.03, 0.03), 1.0), color.s, clampf(color.v * s.rng.randf_range(0.85, 1.2), 0, 1))
	match kind:
		"wolf": _wolf(s, rig(kind), color)
		"troll": _troll(s, rig(kind), color, variant)
		_: _goblin(s, rig(kind), color, variant)
	return s.mesh()


# --- Общее для движений ---

## Путь ступни за цикл: стоит на земле, пока phase меньше stance, потом переносится вперёд.
## x: вперёд, y: вверх, z: наклон носка.
static func _step(phase: float, stance: float, stride: float, lift: float) -> Vector3:
	var p := fposmod(phase, 1.0)
	if p < stance:
		var k := p / stance
		return Vector3(stride * (1.0 - 2.0 * k), 0, 0.3 * (1.0 - smoothstep(0.0, 0.25, k)) - 0.45 * smoothstep(0.7, 1.0, k))
	var q := (p - stance) / (1.0 - stance)
	return Vector3(lerpf(-stride, stride, smoothstep(0.0, 1.0, q)), lift * sin(PI * pow(q, 0.8)),
		lerpf(-0.45, 0.3, smoothstep(0.3, 1.0, q)) - 0.7 * sin(PI * minf(q * 1.5, 1.0)))


static func _leg(r: Rig, side: String, shin: float, foot: Vector3, pitch: float, knee := Vector3.RIGHT) -> void:
	r.reach("thigh" + side, "shin" + side, shin, foot, knee)
	r.face("foot" + side, Vector3(0, 0, pitch))


## Падение: разгон, удар о землю и маленький отскок.
static func _drop(t: float) -> float:
	if t < 0.6:
		return pow(t / 0.6, 2.2)
	return 1.0 - 0.07 * sin(PI * (t - 0.6) / 0.4) * (1.0 - t) * 2.5


# --- Гоблин ---

static func _goblin_moves(r: Rig) -> void:
	r.bone("hips", "", Vector3(0, 0.38, 0))
	r.bone("chest", "hips", Vector3(0, 0.08, 0))
	r.bone("head", "chest", Vector3(0.05, 0.34, 0))
	r.bone("jaw", "head", Vector3(0.08, 0.04, 0))
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		r.bone("arm" + side, "chest", Vector3(0.0, 0.27, z * 0.21))
		r.bone("fore" + side, "arm" + side, Vector3(0, -0.17, 0))
		r.bone("hand" + side, "fore" + side, Vector3(0, -0.17, 0))
		r.bone("thigh" + side, "hips", Vector3(0, -0.02, z * 0.11))
		r.bone("shin" + side, "thigh" + side, Vector3(0, -0.19, 0))
		r.bone("foot" + side, "shin" + side, Vector3(0, -0.18, 0))
		r.bone("ear" + side, "head", Vector3(0.0, 0.15, z * 0.17))
	r.bone("skirt", "hips", Vector3(-0.12, -0.02, 0))

	r.clip("walk", 32, func(t: float) -> void:
		var a := TAU * t
		var bob := cos(2.0 * TAU * (t - 0.2))
		r.turn("hips", Vector3(sin(a) * 0.06, cos(a) * 0.3, -0.12), Vector3(0, -0.02 - bob * 0.035, 0))
		r.turn("chest", Vector3(-sin(a) * 0.1, -cos(a) * 0.6, -0.3 + bob * 0.05))
		r.turn("head", Vector3(sin(a) * 0.12, cos(a) * 0.3, 0.32 - bob * 0.08))
		r.turn("jaw", Vector3(0, 0, -0.18 - 0.14 * sin(2.0 * a)))
		for side: String in ["R", "L"]:
			var z := 1.0 if side == "R" else -1.0
			var foot := _step(t if side == "R" else t + 0.5, 0.4, 0.21, 0.17)
			_leg(r, side, 0.18, Vector3(foot.x, 0.05 + foot.y, z * 0.1), foot.z)
			r.turn("ear" + side, Vector3(z * (0.1 + 0.25 * cos(2.0 * TAU * (t - 0.32))), 0, 0.1 * sin(2.0 * a)))
		# Правая рука держит оружие наготове, левая несёт щит и работает сильнее
		r.turn("armR", Vector3(-0.35, 0, 0.1 - 0.55 * cos(a)))
		r.turn("foreR", Vector3(0, 0, 1.5 - 0.25 * cos(a)))
		r.face("handR", Vector3(0.15 * sin(a), 0, -0.35 - 0.25 * cos(a)))
		r.turn("armL", Vector3(0.45, 0, 0.35 + 0.4 * cos(a)))
		r.turn("foreL", Vector3(0, 0, 1.15 + 0.2 * cos(a)))
		r.turn("skirt", Vector3(0, 0, -0.25 - 0.25 * cos(2.0 * TAU * (t - 0.3)))))

	r.clip("hurt", 0, func(_t: float) -> void:
		r.turn("hips", Vector3(0, 0.2, 0.15), Vector3(-0.05, -0.05, 0))
		r.turn("chest", Vector3(0.1, 0.5, 0.45))
		r.turn("head", Vector3(0, 0, 0.45))
		r.turn("jaw", Vector3(0, 0, -0.6))
		for side: String in ["R", "L"]:
			var z := 1.0 if side == "R" else -1.0
			r.turn("arm" + side, Vector3(-z * 1.2, 0, 0.7))
			r.turn("fore" + side, Vector3(0, 0, 0.8))
			_leg(r, side, 0.18, Vector3(0.12 * z, 0.05, z * 0.13), 0.0)
			r.turn("ear" + side, Vector3(z * 0.7, 0, 0)))

	for way: float in [1.0, -1.0]: # 1: навзничь, -1: ничком
		r.clip("back" if way > 0.0 else "front", 24, func(t: float) -> void:
			var k := _drop(t)
			var late := smoothstep(0.35, 0.85, t)
			r.turn("hips", Vector3(0.12 * k, 0.25 * k, way * 1.5 * k), Vector3(-way * 0.18 * k, -0.24 * k + 0.1 * sin(PI * minf(t * 2.0, 1.0)), 0))
			r.turn("chest", Vector3(0, 0, way * (0.3 * sin(PI * t) + 0.05)))
			r.turn("head", Vector3(0, 0.5 * late, way * (-0.5 * sin(PI * t) + 0.12)))
			r.turn("jaw", Vector3(0, 0, -0.5))
			for side: String in ["R", "L"]:
				var z := 1.0 if side == "R" else -1.0
				r.turn("arm" + side, Vector3(-z * lerpf(0.4, 1.35, k), 0, lerpf(0.3, 2.2 if way > 0.0 else 2.6, k)))
				r.turn("fore" + side, Vector3(0, 0, lerpf(1.2, 0.35, k)))
				var kick := sin(PI * clampf(t * 1.3 - (0.1 if z > 0.0 else 0.0), 0.0, 1.0))
				r.turn("thigh" + side, Vector3(-z * 0.15, 0, way * (0.75 * kick + 0.12 * z)))
				r.turn("shin" + side, Vector3(0, 0, -0.9 * kick - 0.15))
				r.turn("ear" + side, Vector3(z * 0.6 * k, 0, 0))
			r.face("handR", Vector3(0.5 * k, 0.6 * k, lerpf(-0.3, way * 1.45, k))))


static func _goblin(s: Shape, r: Rig, color: Color, variant: int) -> void:
	var cloth := [LEATHER, Color("7d3b30"), Color("4f4a5c")][variant % 3] as Color
	var pale := color.lightened(0.12)
	for side: String in ["R", "L"]:
		s.bone = r.id("thigh" + side)
		s.surface = Shape.CLOTH
		s.move(0, 0, 0)
		s.lathe([Vector2(0.05, -0.2), Vector2(0.085, -0.1), Vector2(0.09, 0.02), Vector2(0, 0.06)], 7, [cloth.darkened(0.3)])
		s.bone = r.id("shin" + side)
		s.surface = Shape.SKIN
		s.lathe([Vector2(0.04, -0.17), Vector2(0.065, -0.06), Vector2(0.055, 0.03), Vector2(0, 0.05)], 7, [LEATHER, color, color])
		s.move(0.04, 0.0, 0)
		s.ball(Vector3(0.04, 0.05, 0.05), IRON if variant % 2 == 0 else LEATHER, 0)
		s.bone = r.id("foot" + side)
		s.surface = Shape.CLOTH
		s.move(0.05, 0.0, 0)
		s.box(Vector3(0.22, 0.09, 0.12), LEATHER.darkened(0.35), 0.75)
		s.place(Vector3(0.16, 0.01, 0), Vector3(0, 0, -1.0))
		s.lathe([Vector2(0.05, 0), Vector2(0, 0.11)], 5, [LEATHER.darkened(0.3)])
	s.bone = r.id("hips")
	s.surface = Shape.CLOTH
	s.move(0, -0.06, 0)
	s.lathe([Vector2(0.17, -0.05), Vector2(0.2, 0.06), Vector2(0.19, 0.16)], 9, [cloth.darkened(0.2)])
	s.surface = Shape.IRON
	s.place(Vector3(0.19, 0.04, 0), Vector3(0, 0, -PI / 2.0))
	s.lathe([Vector2(0.06, 0), Vector2(0.05, 0.03), Vector2(0, 0.03)], 6, [Look.COIN.darkened(0.2)])
	s.surface = Shape.CLOTH
	s.move(0.05, 0.02, 0.18)
	s.ball(Vector3(0.07, 0.08, 0.05), LEATHER, 1)
	s.bone = r.id("skirt")
	for z: float in [-0.1, 0.0, 0.1]:
		s.move(-0.01, -0.09, z)
		s.box(Vector3(0.03, 0.2 - absf(z) * 0.5, 0.095), cloth.darkened(0.1 if z == 0.0 else 0.25), 1.1)

	s.bone = r.id("chest")
	s.surface = Shape.CLOTH
	s.move(0, 0, 0)
	s.lathe([Vector2(0.18, -0.02), Vector2(0.2, 0.12), Vector2(0.215, 0.24), Vector2(0.15, 0.34), Vector2(0.07, 0.38)], 9, [cloth, cloth.lightened(0.08), cloth.lightened(0.05), cloth])
	# Перевязь через плечо и заплечный мешок
	s.surface = Shape.WOOD
	s.place(Vector3(0.02, 0.16, 0), Vector3(0.65, 0, 0))
	s.lathe([Vector2(0.222, -0.03), Vector2(0.222, 0.03)], 9, [LEATHER.darkened(0.25)])
	if variant % 2 == 1:
		s.surface = Shape.CLOTH
		s.move(-0.22, 0.2, 0)
		s.ball(Vector3(0.12, 0.15, 0.15), LEATHER.lightened(0.1), 1, 0.06)
	else:
		s.surface = Shape.IRON
		s.place(Vector3(0.14, 0.2, 0), Vector3(0, 0, -PI / 2.0 - 0.1))
		s.lathe([Vector2(0.14, 0), Vector2(0.11, 0.07), Vector2(0, 0.1)], 7, [IRON])
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		s.bone = r.id("arm" + side)
		s.surface = Shape.SKIN
		s.move(0, 0, 0)
		s.lathe([Vector2(0.04, -0.18), Vector2(0.055, -0.08), Vector2(0.06, 0.02), Vector2(0, 0.06)], 7, [color])
		if side == "R" or variant % 2 == 0:
			s.surface = Shape.IRON if variant % 2 == 0 else Shape.WOOD
			s.place(Vector3(0, 0.0, z * 0.02), Vector3(z * 0.4, 0, 0))
			s.lathe([Vector2(0.11, -0.05), Vector2(0.09, 0.04), Vector2(0, 0.09)], 7, [IRON if variant % 2 == 0 else LEATHER])
			s.surface = Shape.HORN
			s.move(0, 0.07, z * 0.03)
			s.lathe([Vector2(0.025, 0), Vector2(0, 0.1)], 5, [BONE])
		s.bone = r.id("fore" + side)
		s.surface = Shape.SKIN
		s.move(0, 0, 0)
		s.lathe([Vector2(0.035, -0.16), Vector2(0.05, -0.08), Vector2(0.045, 0.02), Vector2(0, 0.04)], 7, [LEATHER, color, color])
		s.bone = r.id("hand" + side)
		s.ball(Vector3(0.055, 0.05, 0.05), pale, 1)
		for i in 3:
			s.place(Vector3(0.03, -0.02, (i - 1) * 0.03), Vector3(0, 0, -2.2))
			s.lathe([Vector2(0.016, 0), Vector2(0, 0.07)], 4, [pale])

	# Голова: длинный нос, клыки, брови, уши с кольцом
	s.bone = r.id("head")
	s.surface = Shape.SKIN
	s.move(0.03, 0.13, 0)
	s.ball(Vector3(0.2, 0.18, 0.19), color, 1, 0.02)
	s.move(0.12, 0.05, 0)
	s.ball(Vector3(0.12, 0.08, 0.12), pale, 1)
	s.place(Vector3(0.2, 0.12, 0), Vector3(0, 0, -1.95))
	s.lathe([Vector2(0.055, 0), Vector2(0.04, 0.1), Vector2(0, s.rng.randf_range(0.18, 0.27))], 6, [color.darkened(0.05), color.darkened(0.15)])
	for side: float in [-1.0, 1.0]:
		s.place(Vector3(0.19, 0.225, side * 0.08), Vector3(side * 0.35, 0, 0.15))
		s.box(Vector3(0.07, 0.035, 0.11), color.darkened(0.3))
	_eyes(s, Vector3(0.18, 0.17, 0.085), 0.048, Color("ffd84a"))
	s.bone = r.id("jaw")
	s.surface = Shape.SKIN
	s.move(0.06, -0.05, 0)
	s.box(Vector3(0.17, 0.05, 0.17), color.darkened(0.12), 0.85)
	s.surface = Shape.HORN
	for side: float in [-1.0, 1.0]:
		s.move(0.12, -0.03, side * 0.055)
		s.lathe([Vector2(0.018, 0), Vector2(0, 0.075)], 4, [BONE])
	var ear := s.rng.randf_range(0.26, 0.38)
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		s.bone = r.id("ear" + side)
		s.surface = Shape.SKIN
		s.place(Vector3.ZERO, Vector3(z * 1.2, 0, 0.35), Vector3(0.6, 1, 1))
		s.lathe([Vector2(0.07, 0), Vector2(0.075, ear * 0.35), Vector2(0, ear)], 5, [pale, color])
	if variant % 2 == 0:
		s.surface = Shape.GOLD
		s.place(Vector3(0, -0.04, -0.13))
		s.ball(Vector3.ONE * 0.03, Look.COIN, 0)
	s.bone = r.id("head")
	match variant % 3:
		0: # железный шлем с наносником
			s.surface = Shape.IRON
			s.place(Vector3(0.0, 0.2, 0), Vector3(0, 0, 0.1))
			s.lathe([Vector2(0.215, 0), Vector2(0.205, 0.04), Vector2(0.17, 0.11), Vector2(0.05, 0.18), Vector2(0, 0.3)], 9, [IRON.darkened(0.3), IRON, IRON, IRON.lightened(0.1)])
			s.move(0.205, 0.17, 0)
			s.box(Vector3(0.03, 0.12, 0.035), IRON.darkened(0.2))
		1: # хохол
			s.surface = Shape.LEAF
			for i in 5:
				s.place(Vector3(0.1 - i * 0.055, 0.29 - i * i * 0.008, 0), Vector3(0, 0, 0.2 + i * 0.25))
				s.lathe([Vector2(0.035, 0), Vector2(0, 0.17)], 4, [Color("3c2f2a")])
		_: # капюшон
			s.surface = Shape.CLOTH
			s.place(Vector3(-0.03, 0.15, 0), Vector3(0, 0, 0.35))
			s.lathe([Vector2(0.21, -0.06), Vector2(0.215, 0.05), Vector2(0.12, 0.18), Vector2(0, 0.34)], 8, [cloth.darkened(0.15), cloth, cloth.darkened(0.1)])

	s.bone = r.id("handR")
	s.move(0, 0, 0.0)
	match variant % 3:
		0: # копьё
			s.lathe([Vector2(0.022, -0.4), Vector2(0.022, 0.5), Vector2(0.03, 0.5), Vector2(0.03, 0.56)], 5, [WOOD, WOOD, Color("9c4334")], [Shape.WOOD, Shape.WOOD, Shape.CLOTH])
			s.surface = Shape.IRON
			s.place(Vector3(0, 0.56, 0), Vector3.ZERO, Vector3(1, 1, 0.4))
			s.lathe([Vector2(0.02, 0), Vector2(0.075, 0.07), Vector2(0, 0.26)], 6, [IRON, IRON.lightened(0.2)])
		1: # дубина с шипами
			s.surface = Shape.WOOD
			s.lathe([Vector2(0.028, -0.12), Vector2(0.035, 0.16), Vector2(0.09, 0.28), Vector2(0.085, 0.46), Vector2(0, 0.5)], 7, [WOOD.darkened(0.2), WOOD, WOOD, WOOD.lightened(0.2)])
			s.surface = Shape.IRON
			for i in 7:
				var a := i * 2.4
				s.place(Vector3(cos(a) * 0.08, 0.27 + i * 0.026, sin(a) * 0.08), Vector3(0, -a, -PI / 2.0))
				s.lathe([Vector2(0.018, 0), Vector2(0, 0.07)], 4, [IRON.lightened(0.15)])
		_: # кривой тесак
			s.surface = Shape.WOOD
			s.lathe([Vector2(0.025, -0.1), Vector2(0.025, 0.07)], 5, [LEATHER])
			s.surface = Shape.IRON
			s.move(0, 0.08, 0)
			s.box(Vector3(0.14, 0.03, 0.06), IRON.darkened(0.2))
			s.place(Vector3(0.015, 0.23, 0), Vector3(0, 0, -0.08))
			s.box(Vector3(0.08, 0.3, 0.025), IRON.lightened(0.15), 1.5)
			s.place(Vector3(0.06, 0.44, 0), Vector3(0, 0, -0.4))
			s.box(Vector3(0.12, 0.17, 0.025), IRON.lightened(0.2), 0.15)
	if variant % 3 != 1:
		s.bone = r.id("foreL")
		s.place(Vector3(0.05, -0.1, -0.05), Vector3(-0.5, 0, -PI / 2.0))
		s.lathe([Vector2(0.23, 0), Vector2(0.23, 0.035), Vector2(0.2, 0.05), Vector2(0.075, 0.06), Vector2(0.06, 0.1), Vector2(0, 0.13)], 10,
			[IRON.darkened(0.2), IRON, cloth.lightened(0.15), IRON, IRON.lightened(0.1)], [Shape.IRON, Shape.IRON, Shape.WOOD, Shape.IRON])


# --- Волк ---

static func _wolf_moves(r: Rig) -> void:
	r.bone("rump", "", Vector3(-0.28, 0.54, 0))
	r.bone("chest", "rump", Vector3(0.44, 0.02, 0))
	r.bone("neck", "chest", Vector3(0.14, 0.08, 0))
	r.bone("head", "neck", Vector3(0.19, 0.1, 0))
	r.bone("jaw", "head", Vector3(0.05, -0.05, 0))
	r.bone("tail", "rump", Vector3(-0.17, 0.07, 0))
	r.bone("tip", "tail", Vector3(-0.2, 0, 0))
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		r.bone("ear" + side, "head", Vector3(-0.05, 0.11, z * 0.08))
		r.bone("arm" + side, "chest", Vector3(0.02, -0.06, z * 0.12))
		r.bone("fore" + side, "arm" + side, Vector3(0, -0.23, 0))
		r.bone("paw" + side, "fore" + side, Vector3(0, -0.23, 0))
		r.bone("thigh" + side, "rump", Vector3(-0.04, -0.02, z * 0.12))
		r.bone("shin" + side, "thigh" + side, Vector3(0, -0.22, 0))
		r.bone("foot" + side, "shin" + side, Vector3(0, -0.22, 0))

	r.clip("walk", 32, func(t: float) -> void:
		# Галоп: спина то сжимается пружиной, то вытягивается в прыжке
		var a := TAU * t
		var arch := cos(a - 0.5)
		r.turn("rump", Vector3(0, 0, -0.26 * arch + 0.03), Vector3(0.03 * arch, 0.05 * sin(a - 1.9), 0))
		r.turn("chest", Vector3(0, 0, 0.42 * arch), Vector3(-0.05 * arch, 0, 0))
		r.turn("neck", Vector3(0, 0, -0.1 - 0.22 * arch))
		r.turn("head", Vector3(0, 0, -0.02 - 0.05 * arch))
		r.turn("jaw", Vector3(0, 0, -0.28 - 0.12 * sin(a)))
		r.turn("tail", Vector3(0, 0.12 * sin(a), -0.25 - 0.4 * sin(a - 0.4)))
		r.turn("tip", Vector3(0, 0.2 * sin(a - 0.8), 0.15 - 0.45 * sin(a - 1.3)))
		for side: String in ["R", "L"]:
			var z := 1.0 if side == "R" else -1.0
			var back := _step(t + (0.0 if z > 0.0 else -0.1), 0.27, 0.23, 0.16)
			var fore := _step(t + (-0.44 if z > 0.0 else -0.56), 0.27, 0.23, 0.2)
			# Задняя лапа стоит на пальцах, пятка высоко
			r.reach("thigh" + side, "shin" + side, 0.22, Vector3(-0.3 + back.x - 0.08 + 0.1 * minf(back.z, 0.0), 0.19 + back.y, z * 0.13), Vector3.RIGHT)
			r.face("foot" + side, Vector3(0, 0, 0.4 + back.z * 0.9))
			r.reach("arm" + side, "fore" + side, 0.23, Vector3(0.2 + fore.x, 0.06 + fore.y, z * 0.11), Vector3.LEFT)
			r.face("paw" + side, Vector3(0, 0, fore.z * 1.3))
			r.turn("ear" + side, Vector3(0, 0, 0.35 + 0.25 * sin(a - 0.6))))

	r.clip("hurt", 0, func(_t: float) -> void:
		r.turn("rump", Vector3(0.1, 0.2, 0.25), Vector3(-0.05, -0.12, 0))
		r.turn("chest", Vector3(0.15, 0.2, 0.1))
		r.turn("neck", Vector3(0, 0.3, 0.5))
		r.turn("head", Vector3(0, 0.3, 0.4))
		r.turn("jaw", Vector3(0, 0, -0.7))
		r.turn("tail", Vector3(0, 0, 0.8))
		for side: String in ["R", "L"]:
			r.turn("ear" + side, Vector3(0, 0, 0.9)))

	r.clip("side", 24, func(t: float) -> void:
		var k := _drop(t)
		var kick := sin(PI * minf(t * 1.2, 1.0))
		r.turn("rump", Vector3(1.5 * k, 0.3 * k, -0.35 * sin(PI * t)), Vector3(0.25 * smoothstep(0.0, 0.7, t), -0.38 * k + 0.1 * sin(PI * minf(t * 2.0, 1.0)), 0.1 * k))
		r.turn("chest", Vector3(0.12 * k, -0.25 * k, 0.1 * kick))
		r.turn("neck", Vector3(0, -0.2 * k, -0.2 + 0.6 * kick))
		r.turn("head", Vector3(0.1 * k, 0, 0.3 * kick))
		r.turn("jaw", Vector3(0, 0, -0.55))
		r.turn("tail", Vector3(0, 0.4 * k, 0.5 * kick))
		for side: String in ["R", "L"]:
			var z := 0.5 if side == "R" else -0.5
			r.turn("arm" + side, Vector3(0, 0, 0.5 + 0.8 * kick + z * 0.6))
			r.turn("fore" + side, Vector3(0, 0, -0.4 - 0.9 * kick))
			r.turn("thigh" + side, Vector3(0, 0, -0.3 - 0.7 * kick + z * 0.5))
			r.turn("shin" + side, Vector3(0, 0, 0.4 + 0.5 * kick)))


static func _wolf(s: Shape, r: Rig, color: Color) -> void:
	var dark := color.darkened(0.3)
	var pale := color.lightened(0.25)
	s.surface = Shape.LEAF
	s.bone = r.id("rump")
	s.move(0.02, 0, 0)
	s.ball(Vector3(0.24, 0.17, 0.16), color, 1, 0.04)
	s.move(0.2, 0.0, 0)
	s.ball(Vector3(0.24, 0.16, 0.145), color, 1, 0.04)
	s.move(0.16, -0.07, 0)
	s.ball(Vector3(0.24, 0.11, 0.11), pale, 1, 0.03)
	_fur(s, dark, 5, Vector3(-0.1, 0.13, 0), Vector3(0.09, 0.005, 0), 0.17)
	s.bone = r.id("chest")
	s.move(0, 0.0, 0)
	s.ball(Vector3(0.23, 0.215, 0.185), color, 1, 0.05)
	s.move(0.07, -0.08, 0)
	s.ball(Vector3(0.17, 0.15, 0.13), pale, 1, 0.06)
	_fur(s, dark, 4, Vector3(-0.14, 0.17, 0), Vector3(0.08, 0.01, 0), 0.24)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			s.place(Vector3(-0.02 - i * 0.05, 0.06 - i * 0.05, side * 0.14), Vector3(side * 0.9, 0, 1.3))
			s.lathe([Vector2(0.07, 0), Vector2(0, 0.2)], 4, [color.darkened(0.12)])
	s.bone = r.id("neck")
	s.place(Vector3(0.06, 0.03, 0), Vector3(0, 0, 0.45))
	s.ball(Vector3(0.19, 0.16, 0.14), color.darkened(0.08), 1, 0.06)
	_fur(s, dark, 4, Vector3(-0.06, 0.12, 0), Vector3(0.07, 0.03, 0), 0.22)
	# Морда: лоб, скулы, нос, зубы
	s.bone = r.id("head")
	s.move(0.02, 0.02, 0)
	s.ball(Vector3(0.15, 0.13, 0.135), color.lightened(0.06), 1, 0.02)
	for side: float in [-1.0, 1.0]:
		s.place(Vector3(-0.03, -0.03, side * 0.1), Vector3(side * 0.7, 0, 1.9))
		s.lathe([Vector2(0.06, 0), Vector2(0, 0.17)], 4, [pale])
	s.place(Vector3(0.12, 0.0, 0), Vector3(0, 0, -PI / 2.0 - 0.1), Vector3(0.8, 1, 1))
	s.lathe([Vector2(0.085, 0), Vector2(0.06, 0.13), Vector2(0.045, 0.2), Vector2(0, 0.21)], 7, [color.lightened(0.12), pale, pale])
	s.surface = Shape.GLOSS
	s.move(0.33, 0.01, 0)
	s.ball(Vector3(0.03, 0.028, 0.035), Look.INK, 1)
	s.surface = Shape.HORN
	for side: float in [-1.0, 1.0]:
		for x: float in [0.2, 0.28]:
			s.place(Vector3(x, -0.045, side * 0.038), Vector3(PI, 0, 0))
			s.lathe([Vector2(0.013, 0), Vector2(0, 0.055)], 4, [BONE])
		s.surface = Shape.LEAF
		s.place(Vector3(0.12, 0.095, side * 0.07), Vector3(side * 0.3, 0, -0.2))
		s.box(Vector3(0.1, 0.025, 0.05), dark)
		s.surface = Shape.HORN
	_eyes(s, Vector3(0.125, 0.06, 0.082), 0.032, Color("ffb52e"))
	s.bone = r.id("jaw")
	s.surface = Shape.LEAF
	s.place(Vector3(0.05, -0.02, 0), Vector3(0, 0, -PI / 2.0 - 0.05), Vector3(0.6, 1, 0.9))
	s.lathe([Vector2(0.06, 0), Vector2(0.045, 0.13), Vector2(0, 0.2)], 6, [color.darkened(0.1), pale])
	s.surface = Shape.GLOSS
	s.move(0.13, 0.008, 0)
	s.box(Vector3(0.14, 0.012, 0.045), Color("b34a4a"))
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		s.surface = Shape.LEAF
		s.bone = r.id("ear" + side)
		s.place(Vector3.ZERO, Vector3(z * 0.2, 0, 0), Vector3(0.55, 1, 1))
		s.lathe([Vector2(0.055, -0.02), Vector2(0.05, 0.07), Vector2(0, 0.19)], 5, [color, dark])
		for limb: Array in [["arm", "fore", 0.075, 0.05], ["thigh", "shin", 0.11, 0.055]]:
			s.bone = r.id(limb[0] + side)
			s.move(0, 0, 0)
			s.lathe([Vector2(0.045, -0.23), Vector2(limb[2], -0.08), Vector2(limb[2] * 0.95, 0.03), Vector2(0, 0.1)], 7, [color.darkened(0.12), color, color])
			s.bone = r.id(limb[1] + side)
			s.lathe([Vector2(0.032, -0.23), Vector2(limb[3], -0.07), Vector2(0.045, 0.02), Vector2(0, 0.04)], 6, [color.darkened(0.2), color.darkened(0.12)])
		s.bone = r.id("foot" + side)
		s.lathe([Vector2(0.036, -0.14), Vector2(0.032, 0.0), Vector2(0, 0.03)], 6, [dark])
		_paw(s, Vector3(0.045, -0.15, 0), dark)
		s.bone = r.id("paw" + side)
		_paw(s, Vector3(0.035, -0.02, 0), dark)
	s.surface = Shape.LEAF
	s.bone = r.id("tail")
	s.place(Vector3(0.03, 0, 0), Vector3(0, 0, PI / 2.0))
	s.lathe([Vector2(0.05, 0), Vector2(0.09, 0.14), Vector2(0.09, 0.24)], 6, [color.darkened(0.1)])
	s.bone = r.id("tip")
	s.place(Vector3(0.03, 0, 0), Vector3(0, 0, PI / 2.0))
	s.lathe([Vector2(0.092, 0), Vector2(0.07, 0.12), Vector2(0, 0.32)], 6, [color.darkened(0.1), pale])


## Клочья шерсти рядом вдоль хребта, наклонены назад.
static func _fur(s: Shape, color: Color, count: int, from: Vector3, by: Vector3, tall: float) -> void:
	for i in count:
		for side: float in [-0.5, 0.0, 0.5]:
			s.place(from + by * (i + absf(side) * 0.8) + Vector3(0, -absf(side) * 0.07, side * 0.12), Vector3(side * 1.1, 0, 1.05))
			s.lathe([Vector2(0.055, -0.03), Vector2(0, tall * s.rng.randf_range(0.75, 1.1))], 4, [color.lightened(s.rng.randf_range(0.0, 0.12))])


static func _paw(s: Shape, at: Vector3, color: Color) -> void:
	s.place(at)
	s.box(Vector3(0.12, 0.055, 0.1), color, 0.75)
	s.surface = Shape.HORN
	for z: float in [-0.03, 0.0, 0.03]:
		s.place(at + Vector3(0.055, -0.005, z), Vector3(0, 0, -1.9))
		s.lathe([Vector2(0.012, 0), Vector2(0, 0.04)], 4, [BONE])
	s.surface = Shape.LEAF


# --- Тролль ---

static func _troll_moves(r: Rig) -> void:
	r.bone("hips", "", Vector3(0, 0.6, 0))
	r.bone("belly", "hips", Vector3(0.04, 0.16, 0))
	r.bone("chest", "hips", Vector3(-0.02, 0.32, 0))
	r.bone("head", "chest", Vector3(0.3, 0.36, 0))
	r.bone("jaw", "head", Vector3(0.05, -0.05, 0))
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		r.bone("pad" + side, "chest", Vector3(0, 0.36, z * 0.42))
		r.bone("arm" + side, "chest", Vector3(0.02, 0.27, z * 0.52))
		r.bone("fore" + side, "arm" + side, Vector3(0, -0.36, 0))
		r.bone("hand" + side, "fore" + side, Vector3(0, -0.36, 0))
		r.bone("thigh" + side, "hips", Vector3(0, -0.05, z * 0.23))
		r.bone("shin" + side, "thigh" + side, Vector3(0, -0.24, 0))
		r.bone("foot" + side, "shin" + side, Vector3(0, -0.24, 0))
	r.bone("cloth", "hips", Vector3(0.3, -0.02, 0))

	r.clip("walk", 48, func(t: float) -> void:
		# Весь вес переваливается на опорную ногу, после удара ступни тело проседает
		var a := TAU * t
		var over := sin(a - 0.35)
		var thud := pow(0.5 + 0.5 * cos(2.0 * TAU * (t - 0.09)), 2.0)
		r.turn("hips", Vector3(over * 0.1, cos(a) * 0.22, -0.05), Vector3(0, -0.03 - 0.05 * thud, over * 0.07))
		r.turn("belly", Vector3.ZERO, Vector3(0, -0.035 * pow(0.5 + 0.5 * cos(2.0 * TAU * (t - 0.17)), 2.0), 0))
		r.turn("chest", Vector3(-over * 0.2, -cos(a) * 0.45, -0.22 - 0.09 * thud))
		r.turn("head", Vector3(over * 0.14, cos(a) * 0.3, 0.22 + 0.1 * thud))
		r.turn("jaw", Vector3(0, 0, -0.12 - 0.12 * thud))
		for side: String in ["R", "L"]:
			var z := 1.0 if side == "R" else -1.0
			var foot := _step(t if side == "R" else t + 0.5, 0.6, 0.35, 0.17)
			_leg(r, side, 0.24, Vector3(foot.x - 0.02, 0.09 + foot.y, z * 0.24), foot.z * 0.8, Vector3(1, 0, z * 0.25))
			r.turn("pad" + side, Vector3(z * 0.14 * thud, 0, 0), Vector3(0, -0.02 * thud, 0))
		# Левая рука тяжело качается, правая волочит дубину
		r.turn("armL", Vector3(0.22, 0, 0.3 + 0.6 * cos(a - 0.3)))
		r.turn("foreL", Vector3(0, 0, 0.55 + 0.25 * cos(a - 0.7)))
		r.turn("handL", Vector3(0, 0, 0.2 + 0.2 * cos(a - 1.0)))
		r.turn("armR", Vector3(-0.3, 0, 0.55 - 0.3 * cos(a - 0.3)))
		r.turn("foreR", Vector3(0, 0, 1.25 - 0.2 * cos(a - 0.6)))
		r.face("handR", Vector3(0.12, 0, 0.75 - 0.16 * cos(a - 0.5) + 0.06 * thud))
		r.turn("cloth", Vector3(0, 0, 0.12 + 0.22 * absf(cos(a)))))

	r.clip("hurt", 0, func(_t: float) -> void:
		r.turn("hips", Vector3(0, 0.1, 0.05), Vector3(-0.03, -0.06, 0))
		r.turn("chest", Vector3(0.12, 0.35, 0.1))
		r.turn("head", Vector3(0.2, 0.3, 0.45))
		r.turn("jaw", Vector3(0, 0, -0.6))
		r.turn("armL", Vector3(0.6, 0, 0.9))
		r.turn("foreL", Vector3(0, 0, 1.3))
		r.turn("armR", Vector3(-0.5, 0, 0.3))
		r.turn("foreR", Vector3(0, 0, 1.2))
		r.face("handR", Vector3(0.12, 0, 0.8)))

	r.clip("front", 40, func(t: float) -> void:
		# Сначала падает на колени, потом всем телом вперёд
		var knees := smoothstep(0.0, 0.35, t)
		var k := _drop(clampf((t - 0.25) / 0.75, 0.0, 1.0))
		r.turn("hips", Vector3(0.12 * k, 0.15 * k, 0.12 * sin(PI * minf(t * 2.5, 1.0)) - 1.45 * k), Vector3(0.05 * knees + 0.15 * k, -0.24 * knees - 0.02 * k, 0))
		r.turn("belly", Vector3.ZERO, Vector3(0, -0.04 * k, 0))
		r.turn("chest", Vector3(0, -0.1 * k, 0.25 * sin(PI * t)))
		r.turn("head", Vector3(0.3 * k, 0.4 * k, lerpf(0.5 * knees, 0.35, k)))
		r.turn("jaw", Vector3(0, 0, -0.5))
		for side: String in ["R", "L"]:
			var z := 1.0 if side == "R" else -1.0
			r.turn("thigh" + side, Vector3(-z * 0.2, 0, 0.35 * knees * (1.0 - k)))
			r.turn("shin" + side, Vector3(0, 0, -1.75 * knees + 1.6 * k))
			r.turn("foot" + side, Vector3(0, 0, -1.1 * k))
			r.turn("arm" + side, Vector3(-z * lerpf(0.3, 0.8, k), 0, lerpf(0.4, 2.5, k)))
			r.turn("fore" + side, Vector3(0, 0, lerpf(1.1, 0.5, k)))
			r.turn("pad" + side, Vector3(z * 0.25 * k, 0, 0))
		r.face("handR", Vector3(0.1, 0.5 * k, lerpf(0.75, -1.5, k))))


static func _troll(s: Shape, r: Rig, color: Color, variant: int) -> void:
	var dark := color.darkened(0.25)
	var pale := color.lightened(0.1)
	for side: String in ["R", "L"]:
		s.surface = Shape.STONE
		s.bone = r.id("thigh" + side)
		s.move(0, 0, 0)
		s.lathe([Vector2(0.13, -0.26), Vector2(0.19, -0.1), Vector2(0.2, 0.05), Vector2(0, 0.15)], 8, [dark])
		s.bone = r.id("shin" + side)
		s.lathe([Vector2(0.13, -0.22), Vector2(0.17, -0.08), Vector2(0.13, 0.05), Vector2(0, 0.08)], 8, [dark, color])
		s.surface = Shape.IRON
		s.place(Vector3(0.12, 0.0, 0), Vector3(0, 0, -PI / 2.0))
		s.lathe([Vector2(0.11, 0), Vector2(0.08, 0.05), Vector2(0, 0.09)], 7, [IRON.darkened(0.1)])
		s.surface = Shape.STONE
		s.bone = r.id("foot" + side)
		s.move(0.07, -0.02, 0)
		s.box(Vector3(0.4, 0.15, 0.3), dark, 0.75)
		s.surface = Shape.HORN
		for z: float in [-0.09, 0.0, 0.09]:
			s.place(Vector3(0.25, -0.05, z), Vector3(0, 0, -1.75))
			s.lathe([Vector2(0.045, 0), Vector2(0, 0.11)], 5, [BONE.darkened(0.2)])
	s.bone = r.id("hips")
	s.surface = Shape.STONE
	s.move(0, 0.08, 0)
	s.ball(Vector3(0.38, 0.28, 0.42), dark, 1, 0.04)
	s.surface = Shape.WOOD
	s.move(0, 0.05, 0)
	s.lathe([Vector2(0.44, -0.07), Vector2(0.45, 0.07)], 10, [LEATHER])
	s.surface = Shape.IRON
	s.place(Vector3(0.43, 0.05, 0), Vector3(0, 0, -PI / 2.0))
	s.lathe([Vector2(0.12, 0), Vector2(0.1, 0.05), Vector2(0.05, 0.05), Vector2(0, 0.09)], 8, [Look.COIN.darkened(0.25)])
	s.bone = r.id("cloth")
	s.surface = Shape.CLOTH
	for z: float in [-0.12, 0.0, 0.12]:
		s.move(0.1, -0.14, z)
		s.box(Vector3(0.04, 0.28 - absf(z) * 0.6, 0.115), LEATHER.darkened(0.15 + absf(z)), 1.05)
	s.bone = r.id("belly")
	s.surface = Shape.STONE
	s.move(0.02, 0, 0)
	s.ball(Vector3(0.44, 0.34, 0.45), pale, 1, 0.03)

	s.bone = r.id("chest")
	s.move(0, 0.1, 0)
	s.ball(Vector3(0.43, 0.38, 0.52), color, 1, 0.05)
	s.move(-0.1, 0.28, 0)
	s.ball(Vector3(0.34, 0.24, 0.42), color.darkened(0.06), 1, 0.06)
	# На спине камни, мох и грибы
	for i in 5:
		s.surface = Shape.STONE
		s.place(Vector3(-0.32 + (i % 2) * 0.12, 0.42 - absf(i - 2.0) * 0.06, (i - 2) * 0.15), Vector3((i - 2) * 0.3, 0, 0.5))
		s.lathe([Vector2(0.1, -0.05), Vector2(0.08, 0.08), Vector2(0, 0.2)], 5, [Look.STONE.darkened(0.25), Look.STONE.darkened(0.1)])
		s.surface = Shape.LEAF
		s.move(s.rng.randf_range(-0.36, -0.05), s.rng.randf_range(0.4, 0.5), s.rng.randf_range(-0.3, 0.3))
		s.ball(Vector3(0.17, 0.06, 0.15) * s.rng.randf_range(0.7, 1.2), Look.GRASS_DARK, 1, 0.12)
	s.surface = Shape.TILE
	for i in 3:
		s.place(Vector3(-0.2, 0.47, 0.08 + i * 0.09), Vector3(0.2, 0, 0.3))
		s.lathe([Vector2(0.02, 0), Vector2(0.02, 0.08), Vector2(0.055, 0.08), Vector2(0, 0.13)], 6, [BONE, BONE, Color("b8573a")])
	# Нагрудник на цепях
	s.surface = Shape.IRON
	s.place(Vector3(0.32, 0.14, 0), Vector3(0, 0, -PI / 2.0 - 0.15))
	s.lathe([Vector2(0.33, 0), Vector2(0.31, 0.07), Vector2(0.24, 0.13), Vector2(0.09, 0.16), Vector2(0, 0.24)], 9, [IRON.darkened(0.25), IRON, IRON, IRON.lightened(0.1)])
	for side: float in [-1.0, 1.0]:
		for i in 4:
			s.place(Vector3(0.3 - i * 0.09, 0.34 + i * 0.035, side * (0.2 + i * 0.045)), Vector3(i * PI / 2.0, 0, 0.6))
			s.box(Vector3(0.09, 0.03, 0.05), IRON.darkened(0.3))
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		s.bone = r.id("pad" + side)
		s.surface = Shape.IRON
		s.place(Vector3(0, 0, z * 0.08), Vector3(z * 0.5, 0, 0))
		s.lathe([Vector2(0.28, -0.12), Vector2(0.27, -0.06), Vector2(0.21, 0.07), Vector2(0, 0.15)], 9, [IRON.darkened(0.3), IRON, IRON])
		s.surface = Shape.HORN
		for i in 1 + variant % 3:
			s.place(Vector3((i - (variant % 3) / 2.0) * 0.14, 0.08, z * 0.13), Vector3(z * 0.6, 0, 0))
			s.lathe([Vector2(0.05, 0), Vector2(0.03, 0.13), Vector2(0, 0.25)], 6, [BONE.darkened(0.15), BONE])
		s.surface = Shape.STONE
		s.bone = r.id("arm" + side)
		s.move(0, 0, 0)
		s.lathe([Vector2(0.11, -0.38), Vector2(0.15, -0.2), Vector2(0.17, 0.0), Vector2(0, 0.14)], 8, [color, pale])
		s.bone = r.id("fore" + side)
		s.lathe([Vector2(0.12, -0.35), Vector2(0.17, -0.2), Vector2(0.12, 0.02), Vector2(0, 0.08)], 8, [color, color])
		s.surface = Shape.IRON if variant % 2 == 0 else Shape.WOOD
		s.lathe([Vector2(0.15, -0.31), Vector2(0.175, -0.2), Vector2(0.165, -0.13)], 8, [IRON if variant % 2 == 0 else LEATHER])
		s.surface = Shape.STONE
		s.bone = r.id("hand" + side)
		s.move(0, -0.06, 0)
		s.ball(Vector3(0.14, 0.13, 0.13), pale, 1, 0.04)
		for i in 3:
			s.place(Vector3(0.1, -0.1, (i - 1) * 0.085), Vector3(0, 0, 0.35))
			s.box(Vector3(0.08, 0.15, 0.07), pale.darkened(0.06), 1.2)

	s.bone = r.id("head")
	s.surface = Shape.STONE
	s.move(0, 0.04, 0)
	s.ball(Vector3(0.21, 0.2, 0.2), pale, 1, 0.04)
	s.move(0.16, 0.02, 0)
	s.ball(Vector3(0.09, 0.075, 0.075), color.lightened(0.2), 1, 0.03)
	s.place(Vector3(0.15, 0.13, 0), Vector3(0, 0, -0.2))
	s.box(Vector3(0.11, 0.06, 0.32), color.darkened(0.12), 0.9)
	for side: float in [-1.0, 1.0]:
		s.place(Vector3(-0.02, 0.05, side * 0.18), Vector3(side * 1.4, 0, 0.3), Vector3(0.6, 1, 1))
		s.lathe([Vector2(0.07, 0), Vector2(0, 0.17)], 5, [pale])
	_eyes(s, Vector3(0.175, 0.08, 0.09), 0.04, Color("ff8a3c"))
	s.bone = r.id("jaw")
	s.surface = Shape.STONE
	s.move(0.07, -0.05, 0)
	s.box(Vector3(0.24, 0.1, 0.27), color.lightened(0.14), 0.9)
	s.surface = Shape.HORN
	for side: float in [-1.0, 1.0]:
		s.place(Vector3(0.17, -0.01, side * 0.1), Vector3(side * 0.15, 0, -0.1))
		s.lathe([Vector2(0.035, 0), Vector2(0.025, 0.08), Vector2(0, 0.17)], 5, [BONE])
	# Дубина из ствола, окованная железом
	s.bone = r.id("handR")
	s.place(Vector3(0, -0.06, 0))
	s.lathe([Vector2(0.05, -0.2), Vector2(0.07, 0.3), Vector2(0.15, 0.62), Vector2(0.17, 0.95), Vector2(0.13, 1.0), Vector2(0, 1.0)], 8,
		[WOOD.darkened(0.1), WOOD, WOOD, WOOD.darkened(0.1), WOOD.lightened(0.3)], [Shape.WOOD])
	s.surface = Shape.IRON
	for y: float in [0.66, 0.86]:
		s.lathe([Vector2(0.175, y - 0.03), Vector2(0.185, y + 0.03)], 8, [IRON.darkened(0.15)])
	for i in 9:
		var a := i * 2.4
		s.place(Vector3(cos(a) * 0.15, 0.6 + i * 0.03, sin(a) * 0.15), Vector3(0, -a, -PI / 2.0))
		s.lathe([Vector2(0.03, 0), Vector2(0, 0.13)], 5, [IRON.lightened(0.15)])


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
