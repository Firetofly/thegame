extends RefCounted
## Враги: части тела и их движения. Число variant меняет оружие, доспехи и оттенок, поэтому в толпе они разные.
## Каждая часть строится вокруг своего сустава, скелет собирает их в фигуру (см. rig.gd).

const Shape = preload("res://scripts/models/shape.gd")
const Rig = preload("res://scripts/models/rig.gd")
const Look = preload("res://scripts/look.gd")
const VARIANTS := 6
const SIZE := { "cyborg": 1.25, "hound": 1.2, "walker": 1.05 }
## Метров дороги за один цикл шагов. Менять вместе с длиной шага ниже, иначе ноги скользят.
const CYCLE := { "cyborg": 1.3, "hound": 2.1, "walker": 1.25 }
const FALLS := { "cyborg": ["back", "front"], "hound": ["side"], "walker": ["front"] }
const FALL_SECONDS := { "cyborg": 0.75, "hound": 0.7, "walker": 1.2 }
const DARK := Color("3c4564")
const STEEL := Color("8e97ad")
const RUBBER := Color("262d45")
const GLOW := Look.RED ## глаза и огни врагов

static var _rigs := {}


static func rig(kind: String) -> Rig:
	if not _rigs.has(kind):
		var r := Rig.new()
		match kind:
			"hound": _hound_moves(r)
			"walker": _walker_moves(r)
			_: _cyborg_moves(r)
		r.finish(Color("ffd9b0"), Color("ff6a6a"))
		_rigs[kind] = r
	return _rigs[kind]


static func build(kind: String, variant: int) -> Mesh:
	var s := Shape.new(100 + variant * 7)
	var color: Color = Look.ENEMY[kind]
	color = Color.from_hsv(fposmod(color.h + s.rng.randf_range(-0.03, 0.03), 1.0), color.s, clampf(color.v * s.rng.randf_range(0.85, 1.2), 0, 1))
	match kind:
		"hound": _hound(s, rig(kind), color)
		"walker": _walker(s, rig(kind), color, variant)
		_: _cyborg(s, rig(kind), color, variant)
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


# --- Киборг ---

static func _cyborg_moves(r: Rig) -> void:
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
		# Правая рука держит оружие наготове, левая свободна и работает сильнее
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


static func _cyborg(s: Shape, r: Rig, color: Color, variant: int) -> void:
	var coat := [Color("39406a"), Color("6a2f4f"), Color("2f5a5c")][variant % 3] as Color
	var plate := color.lightened(0.15)
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		# Одна нога живая в штанине, другая механическая
		var metal := side == "L" or variant % 2 == 0
		s.bone = r.id("thigh" + side)
		s.surface = Shape.IRON if metal else Shape.CLOTH
		s.move(0, 0, 0)
		s.lathe([Vector2(0.04, -0.2), Vector2(0.075, -0.1), Vector2(0.08, 0.02), Vector2(0, 0.06)], 7, [STEEL.darkened(0.2) if metal else DARK])
		s.bone = r.id("shin" + side)
		if metal:
			for x: float in [-0.025, 0.03]:
				s.move(x, -0.09, 0)
				s.lathe([Vector2(0.018, -0.09), Vector2(0.018, 0.09)], 5, [STEEL])
			s.surface = Shape.GLOSS
			s.glow = 0.7
			s.move(0.045, 0.0, 0)
			s.ball(Vector3.ONE * 0.028, GLOW, 0)
			s.glow = 0.0
			s.surface = Shape.IRON
		s.move(0, 0, 0)
		s.lathe([Vector2(0.05, -0.18), Vector2(0.065, -0.06), Vector2(0.05, 0.03), Vector2(0, 0.05)], 6, [plate if metal else RUBBER])
		s.bone = r.id("foot" + side)
		s.surface = Shape.TILE
		s.move(0.04, 0.0, 0)
		s.box(Vector3(0.21, 0.08, 0.11), RUBBER, 0.8)
		s.surface = Shape.IRON
		s.move(0.1, 0.02, 0)
		s.box(Vector3(0.09, 0.06, 0.12), plate, 0.8)
		s.bone = r.id("arm" + side)
		s.surface = Shape.IRON
		s.place(Vector3(0, 0.02, z * 0.02), Vector3(z * 0.45, 0, 0))
		s.lathe([Vector2(0.1, -0.07), Vector2(0.105, 0.0), Vector2(0.06, 0.07), Vector2(0, 0.08)], 6, [plate, plate.lightened(0.1)])
		s.move(0, 0, 0)
		s.lathe([Vector2(0.035, -0.17), Vector2(0.05, -0.06), Vector2(0.045, 0.0)], 6, [RUBBER])
		s.bone = r.id("fore" + side)
		s.lathe([Vector2(0.045, -0.16), Vector2(0.055, -0.09), Vector2(0.035, 0.02), Vector2(0, 0.03)], 6, [STEEL, plate])
		s.surface = Shape.GLOSS
		s.glow = 0.7
		s.move(0, -0.09, z * 0.052)
		s.box(Vector3(0.02, 0.1, 0.012), GLOW)
		s.glow = 0.0
		s.surface = Shape.IRON
		s.bone = r.id("hand" + side)
		s.move(0, 0, 0)
		s.ball(Vector3.ONE * 0.042, RUBBER.lightened(0.1), 1)
	s.bone = r.id("hips")
	s.surface = Shape.CLOTH
	s.move(0, -0.05, 0)
	s.lathe([Vector2(0.14, -0.05), Vector2(0.165, 0.06), Vector2(0.15, 0.15)], 8, [DARK, RUBBER])
	for i in 4:
		s.surface = Shape.TILE
		s.place(Vector3(0.12, 0.02, (i - 1.5) * 0.08))
		s.box(Vector3(0.06, 0.09, 0.06), coat.darkened(0.25))
	# Полы плаща
	s.bone = r.id("skirt")
	s.surface = Shape.CLOTH
	for z: float in [-0.11, 0.0, 0.11]:
		s.move(-0.02, -0.12, z)
		s.box(Vector3(0.025, 0.3, 0.105), coat.darkened(0.15 if z == 0.0 else 0.3), 0.9)

	s.bone = r.id("chest")
	s.surface = Shape.CLOTH
	s.move(0, 0, 0)
	s.lathe([Vector2(0.14, -0.02), Vector2(0.17, 0.12), Vector2(0.2, 0.25), Vector2(0.13, 0.33), Vector2(0.06, 0.37)], 8, [coat, coat, coat.lightened(0.08), RUBBER])
	s.surface = Shape.IRON
	s.place(Vector3(0.1, 0.2, 0), Vector3(0, 0, -0.12))
	s.box(Vector3(0.16, 0.2, 0.26), plate, 0.85)
	s.surface = Shape.GLOSS
	s.glow = 0.85
	s.place(Vector3(0.185, 0.21, 0), Vector3(0, 0, -PI / 2.0 - 0.12))
	s.lathe([Vector2(0.04, 0), Vector2(0.03, 0.02), Vector2(0, 0.02)], 6, [GLOW.lightened(0.15)])
	s.glow = 0.0
	# Ранец питания и трубки
	s.surface = Shape.TILE
	s.move(-0.19, 0.2, 0)
	s.box(Vector3(0.12, 0.26, 0.24), DARK, 0.9)
	s.surface = Shape.IRON
	for z: float in [-0.07, 0.07]:
		s.move(-0.21, 0.32, z)
		s.lathe([Vector2(0.03, 0), Vector2(0.03, 0.12), Vector2(0, 0.12)], 6, [STEEL])
	s.surface = Shape.GLOSS
	s.glow = 0.8
	s.move(-0.255, 0.2, 0)
	s.box(Vector3(0.012, 0.16, 0.03), GLOW)
	s.glow = 0.0

	# Голова: гладкий шлем с узким горящим визором
	s.bone = r.id("head")
	s.surface = Shape.SKIN if variant % 3 == 1 else Shape.TILE
	s.move(0.01, 0.1, 0)
	s.ball(Vector3(0.125, 0.14, 0.115), Color("c99b83") if variant % 3 == 1 else plate.darkened(0.1), 1)
	s.surface = Shape.IRON
	s.move(0.05, 0.03, 0)
	s.box(Vector3(0.15, 0.09, 0.15), STEEL.darkened(0.3), 1.15)
	s.surface = Shape.GLOSS
	s.move(0.075, 0.125, 0)
	s.box(Vector3(0.12, 0.07, 0.2), RUBBER)
	s.glow = 0.95
	s.move(0.137, 0.125, 0)
	s.box(Vector3(0.012, 0.03, 0.17), GLOW.lightened(0.1))
	s.glow = 0.0
	match variant % 3:
		0: # глухой шлем с гребнем
			s.surface = Shape.IRON
			s.place(Vector3(-0.02, 0.2, 0), Vector3(0, 0, 0.25))
			s.box(Vector3(0.24, 0.07, 0.035), plate.lightened(0.1))
		1: # светящийся ирокез
			s.surface = Shape.LEAF
			s.glow = 0.45
			for i in 6:
				s.place(Vector3(0.09 - i * 0.042, 0.215 - i * i * 0.004, 0), Vector3(0, 0, -0.1 + i * 0.25))
				s.lathe([Vector2(0.028, 0), Vector2(0, 0.15)], 4, [Look.PINK])
			s.glow = 0.0
		_: # капюшон
			s.surface = Shape.CLOTH
			s.place(Vector3(-0.035, 0.08, 0), Vector3(0, 0, 0.35))
			s.lathe([Vector2(0.15, -0.06), Vector2(0.16, 0.05), Vector2(0.1, 0.16), Vector2(0, 0.24)], 8, [coat.darkened(0.2), coat, coat.darkened(0.1)])
	# Кабели, которые болтаются на бегу
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		s.bone = r.id("ear" + side)
		s.surface = Shape.TILE
		s.place(Vector3(-0.05, -0.05, -z * 0.06), Vector3(z * 0.15, 0, -0.4))
		s.lathe([Vector2(0.012, -0.2), Vector2(0.014, 0.0)], 5, [RUBBER.lightened(0.15)])
		s.glow = 0.7
		s.ball(Vector3.ONE * 0.018, GLOW, 0)
		s.glow = 0.0

	s.bone = r.id("handR")
	s.move(0, 0, 0)
	match variant % 3:
		0: # шоковое копьё
			s.surface = Shape.IRON
			s.lathe([Vector2(0.018, -0.35), Vector2(0.018, 0.4), Vector2(0.035, 0.42), Vector2(0.03, 0.5), Vector2(0, 0.5)], 6, [RUBBER.lightened(0.1), STEEL, STEEL])
			s.surface = Shape.GLOSS
			s.glow = 0.9
			for x: float in [-0.03, 0.03]:
				s.place(Vector3(x, 0.5, 0), Vector3(0, 0, -x * 4.0))
				s.lathe([Vector2(0.012, 0), Vector2(0, 0.18)], 4, [GLOW.lightened(0.3)])
			s.glow = 0.0
		1: # энергоклинок
			s.surface = Shape.IRON
			s.lathe([Vector2(0.022, -0.09), Vector2(0.022, 0.08), Vector2(0.05, 0.09), Vector2(0, 0.1)], 6, [RUBBER.lightened(0.1), STEEL])
			s.surface = Shape.GLOSS
			s.glow = 0.9
			s.move(0.01, 0.36, 0)
			s.box(Vector3(0.05, 0.52, 0.014), Look.PINK.lightened(0.2), 0.5)
			s.glow = 0.0
		_: # короткий автомат стволом вверх
			s.surface = Shape.IRON
			s.move(0.0, 0.1, 0)
			s.box(Vector3(0.08, 0.3, 0.05), RUBBER.lightened(0.12))
			s.move(0.0, 0.3, 0)
			s.lathe([Vector2(0.018, -0.05), Vector2(0.018, 0.12), Vector2(0, 0.12)], 6, [STEEL])
			s.place(Vector3(0.09, 0.08, 0), Vector3(0, 0, 0.3))
			s.box(Vector3(0.12, 0.05, 0.035), STEEL.darkened(0.2))
			s.surface = Shape.GLOSS
			s.glow = 0.8
			s.move(0.0, 0.12, 0.028)
			s.box(Vector3(0.02, 0.2, 0.008), GLOW)
			s.glow = 0.0
	if variant % 3 == 0: # полицейский щит
		s.bone = r.id("foreL")
		s.surface = Shape.TILE
		s.place(Vector3(0.09, -0.1, -0.05), Vector3(0, -0.3, -1.25))
		s.box(Vector3(0.42, 0.025, 0.3), DARK.lightened(0.08), 0.95)
		s.surface = Shape.GLOSS
		s.glow = 0.8
		for z: float in [-0.14, 0.14]:
			s.place(Vector3(0.09, -0.1, -0.05), Vector3(0, -0.3, -1.25))
			s.at *= Transform3D(Basis.IDENTITY, Vector3(0, 0.012, z))
			s.box(Vector3(0.4, 0.012, 0.014), GLOW)
		s.glow = 0.0


# --- Гончая ---

static func _hound_moves(r: Rig) -> void:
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


static func _hound(s: Shape, r: Rig, color: Color) -> void:
	var dark := RUBBER.lightened(0.06)
	var plate := color.lightened(0.12)
	# Корпус из двух блоков, между ними гибкий хребет
	s.bone = r.id("rump")
	s.surface = Shape.TILE
	s.place(Vector3(-0.02, 0.0, 0), Vector3(0, 0, PI / 2.0))
	s.lathe([Vector2(0.11, -0.16), Vector2(0.16, -0.06), Vector2(0.15, 0.08), Vector2(0.09, 0.17), Vector2(0, 0.18)], 6, [plate.darkened(0.15), plate, plate.darkened(0.1), dark])
	s.surface = Shape.IRON
	for i in 4:
		s.place(Vector3(0.14 + i * 0.055, 0.02, 0), Vector3(0, 0, PI / 2.0))
		s.lathe([Vector2(0.085, -0.018), Vector2(0.1, 0), Vector2(0.085, 0.018)], 6, [dark.lightened(0.1)])
	s.surface = Shape.GLOSS
	s.glow = 0.75
	for side: float in [-1.0, 1.0]:
		s.move(-0.02, 0.04, side * 0.147)
		s.box(Vector3(0.2, 0.025, 0.012), GLOW)
	s.glow = 0.0
	s.bone = r.id("chest")
	s.surface = Shape.TILE
	s.place(Vector3(0.02, 0.0, 0), Vector3(0, 0, -PI / 2.0))
	s.lathe([Vector2(0.12, -0.2), Vector2(0.19, -0.08), Vector2(0.18, 0.08), Vector2(0.09, 0.2), Vector2(0, 0.21)], 6, [plate.darkened(0.1), plate, plate.lightened(0.08), dark])
	# Спинные пластины и блок питания
	s.surface = Shape.IRON
	for i in 4:
		s.place(Vector3(0.12 - i * 0.1, 0.18, 0), Vector3(0, 0, 0.6))
		s.box(Vector3(0.035, 0.16 - absf(i - 1.5) * 0.02, 0.09), STEEL.darkened(0.1), 0.35)
	s.surface = Shape.GLOSS
	s.glow = 0.9
	s.place(Vector3(0.215, -0.03, 0), Vector3(0, 0, -PI / 2.0))
	s.lathe([Vector2(0.05, 0), Vector2(0.035, 0.025), Vector2(0, 0.025)], 6, [GLOW.lightened(0.1)])
	s.glow = 0.0
	s.bone = r.id("neck")
	s.surface = Shape.IRON
	for i in 3:
		s.place(Vector3(0.0 + i * 0.06, 0.0 + i * 0.035, 0), Vector3(0, 0, -1.05))
		s.lathe([Vector2(0.08 - i * 0.008, -0.022), Vector2(0.095 - i * 0.008, 0), Vector2(0.08 - i * 0.008, 0.022)], 6, [dark.lightened(0.1)])
	# Клиновидная голова: один сплошной визор вместо глаз
	s.bone = r.id("head")
	s.surface = Shape.TILE
	s.place(Vector3(0.0, 0.03, 0), Vector3(0, 0, -PI / 2.0 - 0.08), Vector3(0.75, 1, 1))
	s.lathe([Vector2(0.09, -0.1), Vector2(0.14, -0.02), Vector2(0.11, 0.14), Vector2(0.055, 0.3), Vector2(0, 0.31)], 6, [dark, plate, plate.lightened(0.1), STEEL])
	s.surface = Shape.GLOSS
	s.glow = 0.95
	for side: float in [-1.0, 1.0]:
		s.place(Vector3(0.1, 0.075, side * 0.075), Vector3(0, side * 0.35, -0.2))
		s.box(Vector3(0.15, 0.03, 0.03), GLOW.lightened(0.1))
	s.glow = 0.0
	s.surface = Shape.IRON
	for side: float in [-1.0, 1.0]:
		for i in 3:
			s.place(Vector3(0.14 + i * 0.05, -0.03, side * (0.06 - i * 0.012)), Vector3(PI, 0, 0))
			s.lathe([Vector2(0.012, 0), Vector2(0, 0.05)], 4, [STEEL.lightened(0.3)])
	s.bone = r.id("jaw")
	s.surface = Shape.IRON
	s.place(Vector3(0.1, -0.03, 0), Vector3(0, 0, -PI / 2.0), Vector3(0.5, 1, 1))
	s.lathe([Vector2(0.075, -0.1), Vector2(0.06, 0.06), Vector2(0.03, 0.15), Vector2(0, 0.15)], 6, [STEEL.darkened(0.25), STEEL.darkened(0.1)])
	s.surface = Shape.GLOSS
	s.glow = 0.5
	s.move(0.1, 0.004, 0)
	s.box(Vector3(0.18, 0.012, 0.05), GLOW)
	s.glow = 0.0
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		# Уши-антенны
		s.bone = r.id("ear" + side)
		s.surface = Shape.IRON
		s.place(Vector3(0, -0.02, 0), Vector3(z * 0.2, 0, 0.3), Vector3(1, 1, 0.4))
		s.lathe([Vector2(0.04, 0), Vector2(0.03, 0.08), Vector2(0, 0.2)], 4, [plate, STEEL])
		for limb: Array in [["arm", "fore", 0.065], ["thigh", "shin", 0.09]]:
			s.bone = r.id(limb[0] + side)
			s.surface = Shape.IRON
			s.place(Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
			s.lathe([Vector2(0, -0.06), Vector2(0.065, -0.05), Vector2(0.065, 0.05), Vector2(0, 0.06)], 8, [STEEL, dark.lightened(0.12), STEEL])
			s.surface = Shape.TILE
			s.move(0, -0.1, 0)
			s.box(Vector3(limb[2] * 1.7, 0.2, 0.07), plate, 1.15)
			s.bone = r.id(limb[1] + side)
			s.surface = Shape.IRON
			s.place(Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
			s.lathe([Vector2(0, -0.045), Vector2(0.042, -0.045), Vector2(0.042, 0.045), Vector2(0, 0.045)], 7, [STEEL])
			for x: float in [-0.022, 0.022]: # поршни
				s.move(x, -0.11, 0)
				s.lathe([Vector2(0.014, -0.11), Vector2(0.014, 0.0), Vector2(0.02, 0.0), Vector2(0.02, 0.1)], 5, [STEEL.lightened(0.2), dark, dark.lightened(0.1)])
		s.bone = r.id("foot" + side)
		s.surface = Shape.IRON
		s.move(0, 0, 0)
		s.lathe([Vector2(0.02, -0.14), Vector2(0.035, 0.0), Vector2(0, 0.03)], 6, [STEEL.darkened(0.1)])
		_paw(s, Vector3(0.035, -0.15, 0), dark)
		s.bone = r.id("paw" + side)
		_paw(s, Vector3(0.025, -0.02, 0), dark)
	# Хвост: кабель с огоньком
	for part: Array in [["tail", 4], ["tip", 5]]:
		s.bone = r.id(part[0])
		s.surface = Shape.IRON
		for i in part[1]:
			s.place(Vector3(0.01 - i * 0.052, 0, 0), Vector3(0, 0, PI / 2.0))
			s.lathe([Vector2(0.024, -0.02), Vector2(0.032, 0), Vector2(0.024, 0.02)], 5, [dark.lightened(0.12)])
	s.surface = Shape.GLOSS
	s.glow = 0.95
	s.move(-0.27, 0, 0)
	s.ball(Vector3.ONE * 0.034, GLOW.lightened(0.15), 0)
	s.glow = 0.0


static func _paw(s: Shape, at: Vector3, color: Color) -> void:
	s.surface = Shape.TILE
	s.place(at)
	s.box(Vector3(0.1, 0.045, 0.08), color, 0.8)
	s.surface = Shape.IRON
	for z: float in [-0.028, 0.028]:
		s.place(at + Vector3(0.045, -0.002, z), Vector3(0, 0, -1.75))
		s.lathe([Vector2(0.015, 0), Vector2(0, 0.06)], 4, [STEEL.lightened(0.15)])


# --- Шагоход ---

static func _walker_moves(r: Rig) -> void:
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


static func _walker(s: Shape, r: Rig, color: Color, variant: int) -> void:
	var paint := [Color("a8792f"), Color("7c8494"), Color("8a4038")][variant % 3] as Color # угнанная строительная, военная и пожарная техника
	paint = paint.lerp(color, 0.25)
	var dark := DARK.lightened(0.05)
	for side: String in ["R", "L"]:
		s.bone = r.id("thigh" + side)
		s.surface = Shape.IRON
		s.place(Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
		s.lathe([Vector2(0, -0.16), Vector2(0.15, -0.14), Vector2(0.15, 0.14), Vector2(0, 0.16)], 9, [STEEL, dark, STEEL])
		s.surface = Shape.TILE
		s.move(0, -0.14, 0)
		s.box(Vector3(0.24, 0.26, 0.24), paint, 1.1)
		s.bone = r.id("shin" + side)
		s.surface = Shape.IRON
		s.place(Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
		s.lathe([Vector2(0, -0.14), Vector2(0.1, -0.14), Vector2(0.1, 0.14), Vector2(0, 0.14)], 8, [STEEL, dark])
		for z: float in [-0.08, 0.08]:
			s.move(-0.09, -0.1, z)
			s.lathe([Vector2(0.025, -0.13), Vector2(0.025, 0.0), Vector2(0.04, 0.0), Vector2(0.04, 0.12)], 6, [STEEL.lightened(0.25), dark, dark])
		s.surface = Shape.TILE
		s.move(0.03, -0.13, 0)
		s.box(Vector3(0.22, 0.24, 0.22), paint.darkened(0.12), 0.85)
		s.bone = r.id("foot" + side)
		s.surface = Shape.IRON
		s.move(0.05, -0.02, 0)
		s.box(Vector3(0.42, 0.13, 0.32), dark.lightened(0.05), 0.8)
		for z: float in [-0.1, 0.1]:
			s.place(Vector3(0.27, -0.04, z), Vector3(0, 0, -PI / 2.0))
			s.box(Vector3(0.09, 0.1, 0.12), STEEL.darkened(0.15), 0.6)
	s.bone = r.id("hips")
	s.surface = Shape.IRON
	s.move(0, 0.0, 0)
	s.box(Vector3(0.36, 0.2, 0.5), dark, 1.1)
	s.move(0, 0.12, 0)
	s.lathe([Vector2(0.3, -0.04), Vector2(0.34, 0.02), Vector2(0.3, 0.08)], 10, [STEEL.darkened(0.2), STEEL])
	s.bone = r.id("cloth")
	s.surface = Shape.TILE
	s.move(-0.06, -0.08, 0)
	s.box(Vector3(0.06, 0.26, 0.3), paint, 1.2)
	s.bone = r.id("belly")
	s.surface = Shape.IRON
	s.move(0, 0.02, 0)
	s.lathe([Vector2(0.27, -0.12), Vector2(0.31, -0.04), Vector2(0.27, 0.04), Vector2(0.32, 0.12)], 10, [dark, RUBBER, dark])

	# Кабина с реактором
	s.bone = r.id("chest")
	s.surface = Shape.TILE
	s.move(-0.02, 0.17, 0)
	s.box(Vector3(0.62, 0.5, 0.78), paint, 0.86)
	s.move(-0.06, 0.45, 0)
	s.box(Vector3(0.46, 0.14, 0.56), paint.darkened(0.15), 0.8)
	s.surface = Shape.IRON
	for z: float in [-0.36, 0.36]:
		s.move(0.27, 0.17, z)
		s.box(Vector3(0.08, 0.5, 0.06), STEEL.darkened(0.2), 0.95)
	s.place(Vector3(0.3, 0.14, 0), Vector3(0, 0, -PI / 2.0))
	s.lathe([Vector2(0.2, -0.05), Vector2(0.2, 0.04), Vector2(0.15, 0.06), Vector2(0.15, 0.02)], 10, [dark, STEEL, dark])
	s.surface = Shape.GLOSS
	s.glow = 0.95
	s.lathe([Vector2(0.14, 0.03), Vector2(0.08, 0.05), Vector2(0, 0.05)], 10, [GLOW, GLOW.lightened(0.4)])
	s.glow = 0.0
	# Предупреждающие полосы
	s.surface = Shape.TILE
	for i in 6:
		s.place(Vector3(0.302, 0.385, -0.25 + i * 0.1), Vector3(0.5, 0, 0.09))
		s.box(Vector3(0.012, 0.07, 0.045), RUBBER if i % 2 == 0 else Look.AMBER)
	# Трубы на спине
	s.surface = Shape.IRON
	for z: float in [-0.22, 0.22]:
		s.place(Vector3(-0.32, 0.35, z), Vector3(0, 0, 0.2))
		s.lathe([Vector2(0.07, -0.25), Vector2(0.07, 0.2), Vector2(0.09, 0.2), Vector2(0.09, 0.28), Vector2(0, 0.24)], 8, [dark, STEEL, STEEL, RUBBER])
	s.surface = Shape.TILE
	s.move(-0.34, 0.12, 0)
	s.box(Vector3(0.18, 0.36, 0.3), dark, 0.9)
	s.surface = Shape.GLOSS
	s.glow = 0.8
	for i in 3:
		s.move(-0.435, 0.02 + i * 0.09, 0)
		s.box(Vector3(0.012, 0.04, 0.2), GLOW)
	s.glow = 0.0
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		s.bone = r.id("pad" + side)
		s.surface = Shape.TILE
		s.place(Vector3(0, 0, z * 0.1), Vector3(z * 0.3, 0, 0))
		s.box(Vector3(0.44, 0.16, 0.34), paint, 0.72)
		if side == "L" or variant % 2 == 0: # ракетный короб
			s.surface = Shape.IRON
			s.move(0.0, 0.19, z * 0.06)
			s.box(Vector3(0.32, 0.2, 0.26), dark)
			s.surface = Shape.GLOSS
			s.glow = 0.6
			for y: float in [-0.045, 0.045]:
				for w: float in [-0.065, 0.065]:
					s.place(Vector3(0.162, 0.19 + y, z * 0.06 + w), Vector3(0, 0, -PI / 2.0))
					s.lathe([Vector2(0.034, 0), Vector2(0, 0.012)], 6, [GLOW])
			s.glow = 0.0
		else:
			s.surface = Shape.GLOSS
			s.glow = 0.9
			s.move(0.1, 0.13, z * 0.1)
			s.lathe([Vector2(0.05, 0), Vector2(0.05, 0.09), Vector2(0, 0.11)], 7, [Look.AMBER])
			s.glow = 0.0
		s.bone = r.id("arm" + side)
		s.surface = Shape.IRON
		s.place(Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
		s.lathe([Vector2(0, -0.12), Vector2(0.13, -0.11), Vector2(0.13, 0.11), Vector2(0, 0.12)], 9, [STEEL, dark, STEEL])
		s.move(0, -0.2, 0)
		s.box(Vector3(0.17, 0.32, 0.17), dark.lightened(0.06))
		s.bone = r.id("fore" + side)
		s.place(Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
		s.lathe([Vector2(0, -0.12), Vector2(0.1, -0.12), Vector2(0.1, 0.12), Vector2(0, 0.12)], 8, [STEEL, dark])
		s.surface = Shape.TILE
		s.move(0, -0.19, 0)
		s.box(Vector3(0.26, 0.3, 0.24), paint, 0.8)
		s.surface = Shape.GLOSS
		s.glow = 0.7
		s.move(0, -0.18, z * 0.122)
		s.box(Vector3(0.03, 0.2, 0.012), GLOW)
		s.glow = 0.0
		s.bone = r.id("hand" + side)
		s.surface = Shape.IRON
		s.move(0, -0.03, 0)
		s.lathe([Vector2(0, -0.09), Vector2(0.11, -0.07), Vector2(0.11, 0.05), Vector2(0, 0.06)], 8, [STEEL.darkened(0.15), dark])
		for i in 3: # захват
			var a := TAU * i / 3.0
			s.place(Vector3(cos(a) * 0.09, -0.13, sin(a) * 0.09), Vector3(sin(a) * 0.35, 0, -cos(a) * 0.35))
			s.box(Vector3(0.05, 0.18, 0.05), STEEL)

	# Голова: блок камер
	s.bone = r.id("head")
	s.surface = Shape.TILE
	s.move(-0.02, 0.06, 0)
	s.box(Vector3(0.28, 0.2, 0.3), paint.lightened(0.08), 0.8)
	s.surface = Shape.IRON
	s.move(-0.06, -0.05, 0)
	s.lathe([Vector2(0.09, -0.08), Vector2(0.09, 0.04)], 8, [dark])
	s.surface = Shape.GLOSS
	s.move(0.105, 0.07, 0)
	s.box(Vector3(0.05, 0.12, 0.24), RUBBER)
	s.glow = 0.95
	for eye: Vector3 in [Vector3(0.132, 0.08, -0.055), Vector3(0.132, 0.08, 0.06)]:
		s.place(eye, Vector3(0, 0, -PI / 2.0))
		s.lathe([Vector2(0.045 if eye.z > 0.0 else 0.03, 0), Vector2(0, 0.02)], 7, [GLOW.lightened(0.15)])
	s.glow = 0.0
	s.bone = r.id("jaw")
	s.surface = Shape.IRON
	s.move(0.05, 0.0, 0)
	s.box(Vector3(0.16, 0.06, 0.24), dark, 0.9)
	# Таран: силовой молот
	s.bone = r.id("handR")
	s.surface = Shape.IRON
	s.place(Vector3(0, -0.06, 0))
	s.lathe([Vector2(0.045, -0.2), Vector2(0.045, 0.62)], 8, [STEEL])
	s.move(0, 0.72, 0)
	s.box(Vector3(0.52, 0.26, 0.28), dark.lightened(0.05))
	for x: float in [-1.0, 1.0]:
		s.place(Vector3(x * 0.26, 0.72, 0), Vector3(0, 0, -x * PI / 2.0))
		s.lathe([Vector2(0.17, 0), Vector2(0.19, 0.03), Vector2(0.19, 0.1), Vector2(0, 0.12)], 9, [STEEL, STEEL.lightened(0.1), STEEL.darkened(0.1)])
	s.surface = Shape.GLOSS
	s.glow = 0.9
	for z: float in [-0.143, 0.143]:
		s.move(0, 0.72, z)
		s.box(Vector3(0.34, 0.07, 0.012), Look.AMBER)
	s.glow = 0.0
