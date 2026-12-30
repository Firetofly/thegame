extends RefCounted
## Живая часть башен: стрелок, катапульта с наводчиком и парящий рунный камень.
## У каждой две записи движения: fire (от выстрела до полной готовности) и idle (ждёт врагов).

const Shape = preload("res://scripts/models/shape.gd")
const Rig = preload("res://scripts/models/rig.gd")
const Look = preload("res://scripts/look.gd")
const WOOD := Color("8a6242")
const WOOD_DARK := Color("60432c")
const STONE_DARK := Color("8d877b")
const IRON := Color("8f9399")
const LEATHER := Color("6b4a32")
const SKIN := Color("e0b48c")
const HUB := -0.36 ## где ворот катапульты, вдоль оси X

static var _made := {}


## Модель и скелет: { mesh, rig }. Строится один раз, дальше берётся готовая.
static func get_model(kind: String, level: int) -> Dictionary:
	if kind == "archer":
		level = 1 # уровень меняет число стрелков, а не их вид
	var key := "%s%d" % [kind, level]
	if not _made.has(key):
		var s := Shape.new(5 + level)
		var r := Rig.new()
		match kind:
			"archer": _ranger(s, r)
			"catapult": _catapult(s, r, level)
			_: _rune(s, r, level)
		r.finish(Look.TOWER.rune.lightened(0.4) if kind == "rune" else Color.BLACK)
		_made[key] = { "mesh": s.mesh(), "rig": r }
	return _made[key]


## Плавный ход от 0 до 1 между моментами from и to.
static func _ease(t: float, from: float, to: float) -> float:
	return smoothstep(from, to, t)


# --- Стрелок ---

const NOCK := Vector3(0.2, 0.44, 0.0) ## где стрела ложится на тетиву
const CHEEK := Vector3(0.0, 0.47, 0.05) ## куда тетива оттянута
const QUIVER := Vector3(-0.12, 0.62, 0.12)

static func _ranger(s: Shape, r: Rig) -> void:
	r.bone("hips", "", Vector3(0, 0.26, 0))
	r.bone("chest", "hips", Vector3(0, 0.06, 0))
	r.bone("head", "chest", Vector3(0.01, 0.23, 0))
	r.bone("cloak", "chest", Vector3(-0.08, 0.17, 0))
	r.bone("hem", "cloak", Vector3(0, -0.2, 0))
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		r.bone("arm" + side, "chest", Vector3(0, 0.16, z * 0.13))
		r.bone("fore" + side, "arm" + side, Vector3(0, -0.15, 0))
		r.bone("hand" + side, "fore" + side, Vector3(0, -0.15, 0))
		r.bone("thigh" + side, "hips", Vector3(0, -0.01, z * 0.06))
		r.bone("shin" + side, "thigh" + side, Vector3(0, -0.12, 0))
		r.bone("foot" + side, "shin" + side, Vector3(0, -0.11, 0))
	r.bone("bow", "", Vector3.ZERO)
	r.bone("limbA", "bow", Vector3(0, 0.08, 0))
	r.bone("limbB", "bow", Vector3(0, -0.08, 0))
	r.bone("stringA", "", Vector3.ZERO)
	r.bone("stringB", "", Vector3.ZERO)
	r.bone("arrow", "", Vector3.ZERO)

	r.clip("fire", 48, func(t: float) -> void:
		# Спустил тетиву, достал стрелу из колчана, наложил, натянул и держит
		var pull := _ease(t, 0.58, 0.9)
		var back := _ease(t, 0.06, 0.26) # рука идёт к колчану
		var come := _ease(t, 0.32, 0.54) # и возвращается со стрелой
		var kick := (1.0 - _ease(t, 0.02, 0.25)) * _ease(t, 0.0, 0.02)
		var hand := CHEEK + Vector3(-0.07, -0.02, 0.05) * kick
		hand = hand.lerp(QUIVER, back).lerp(NOCK, come).lerp(CHEEK, pull)
		if t > 0.06 and t < 0.54:
			hand += Vector3(0, 0.08, 0.1) * sin(PI * (t - 0.06) / 0.48)
		_stand(r, -1.05 + 0.3 * (back - come) - 0.12 * pull, 0.06 * kick - 0.04 * pull)
		r.turn("head", Vector3(0, 1.05 - 0.3 * (back - come) + 0.12 * pull, -0.04 - 0.08 * pull))
		var bow := Vector3(0.36, 0.45 - 0.05 * (back - come), -0.02)
		_draw_bow(r, bow, 0.25 * kick + 0.15 * (back - come), hand, pull if t > 0.02 else 1.0)
		r.reach("armR", "foreR", 0.15, hand + Vector3(-0.02, 0, 0.02), Vector3(-0.5, 0.35, 0.8))
		if t > 0.3 and t < 0.54:
			var turned := Basis(Vector3.BACK, lerpf(1.2, 0.0, come))
			r.stretch("arrow", hand, hand + turned * Vector3.RIGHT * 0.36)
		elif t >= 0.54 or t < 0.01:
			r.stretch("arrow", hand, hand + (bow + Vector3(0.0, 0.01, 0) - hand).normalized() * 0.36)
		else:
			r.stretch("arrow", QUIVER, QUIVER + Vector3(0, 0.001, 0))
		_flutter(r, t * 2.0, 0.25 + kick * 0.5))

	r.clip("idle", 64, func(t: float) -> void:
		var a := TAU * t
		var breath := sin(a * 2.0)
		_stand(r, -0.45 + 0.15 * sin(a), 0.03)
		r.turn("chest", Vector3(0, -0.1 * sin(a), 0.02 * breath), Vector3(0, 0.008 * breath, 0))
		r.turn("head", Vector3(0, 0.45 + 0.75 * sin(a) * absf(sin(a)), -0.05 + 0.05 * sin(a * 3.0)))
		var bow := Vector3(0.2, 0.27 + 0.01 * breath, -0.16)
		_draw_bow(r, bow, -0.75, bow, 0.0)
		r.reach("armR", "foreR", 0.15, Vector3(0.1, 0.3 + 0.01 * breath, 0.12), Vector3(-1, 0, 0.6))
		r.stretch("arrow", QUIVER, QUIVER + Vector3(0, 0.001, 0))
		_flutter(r, t * 3.0, 0.2))

	# Тело
	s.surface = Shape.CLOTH
	var color: Color = Look.TOWER.archer
	for side: String in ["R", "L"]:
		s.bone = r.id("thigh" + side)
		s.move(0, 0, 0)
		s.lathe([Vector2(0.045, -0.13), Vector2(0.06, 0.02), Vector2(0, 0.03)], 6, [LEATHER.darkened(0.2)])
		s.bone = r.id("shin" + side)
		s.lathe([Vector2(0.035, -0.11), Vector2(0.045, 0.0), Vector2(0, 0.03)], 6, [LEATHER.darkened(0.4)])
		s.bone = r.id("foot" + side)
		s.move(0.025, 0.0, 0)
		s.box(Vector3(0.12, 0.05, 0.065), LEATHER.darkened(0.45), 0.75)
		s.bone = r.id("arm" + side)
		s.move(0, 0, 0)
		s.lathe([Vector2(0.032, -0.15), Vector2(0.045, -0.02), Vector2(0, 0.04)], 6, [color.lightened(0.12)])
		s.bone = r.id("fore" + side)
		s.lathe([Vector2(0.026, -0.14), Vector2(0.035, -0.02), Vector2(0, 0.02)], 6, [LEATHER])
		s.bone = r.id("hand" + side)
		s.surface = Shape.SKIN
		s.ball(Vector3.ONE * 0.034, SKIN, 1)
		s.surface = Shape.CLOTH
	s.bone = r.id("hips")
	s.move(0, 0, 0)
	s.lathe([Vector2(0.15, -0.13), Vector2(0.115, 0.02), Vector2(0.1, 0.07)], 8, [color.darkened(0.12), color])
	s.bone = r.id("chest")
	s.lathe([Vector2(0.1, 0), Vector2(0.13, 0.13), Vector2(0.09, 0.2), Vector2(0.04, 0.24)], 8, [color.lightened(0.08), color, color])
	s.surface = Shape.WOOD
	s.lathe([Vector2(0.112, -0.015), Vector2(0.115, 0.02)], 8, [LEATHER])
	s.place(Vector3(0, 0.11, 0), Vector3(0.7, 0, 0))
	s.lathe([Vector2(0.133, -0.015), Vector2(0.133, 0.015)], 8, [LEATHER.darkened(0.2)])
	s.surface = Shape.GOLD
	s.move(0.1, 0.18, 0)
	s.ball(Vector3.ONE * 0.025, Look.COIN, 0)
	# Колчан со стрелами
	s.surface = Shape.WOOD
	s.place(Vector3(-0.13, 0.12, 0.04), Vector3(0.35, 0, 0.15))
	s.lathe([Vector2(0.035, -0.14), Vector2(0.045, 0.1)], 7, [LEATHER.darkened(0.1)])
	for i in 4:
		s.place(Vector3(-0.13 + (i % 2) * 0.03, 0.24, 0.07 + (i / 2) * 0.03), Vector3(0.35, 0, 0.15))
		s.surface = Shape.CLOTH
		s.box(Vector3(0.012, 0.07, 0.03), [Look.PAPER, Look.HEART][i % 2])
	s.bone = r.id("head")
	s.surface = Shape.SKIN
	s.move(0.015, 0.075, 0)
	s.ball(Vector3(0.075, 0.085, 0.075), SKIN, 1)
	s.place(Vector3(0.085, 0.07, 0), Vector3(0, 0, -1.9))
	s.lathe([Vector2(0.018, 0), Vector2(0, 0.035)], 4, [SKIN.darkened(0.08)])
	s.surface = Shape.CLOTH
	s.place(Vector3(0.0, 0.04, 0), Vector3(0, 0, 0.3))
	s.lathe([Vector2(0.105, -0.03), Vector2(0.108, 0.06), Vector2(0.075, 0.14), Vector2(0, 0.24)], 8, [color.darkened(0.15), color, color.darkened(0.05)])
	s.place(Vector3(-0.02, 0.15, 0.08), Vector3(0.4, 0, 0.9))
	s.box(Vector3(0.03, 0.16, 0.008), Look.HEART, 0.4)
	s.bone = r.id("cloak")
	for z: float in [-0.08, 0.0, 0.08]:
		s.place(Vector3(-0.03, -0.09, z), Vector3(0, -z * 3.0, 0))
		s.box(Vector3(0.025, 0.24, 0.09), color.darkened(0.22 if z == 0.0 else 0.12), 0.8)
	s.bone = r.id("hem")
	for z: float in [-0.1, 0.0, 0.1]:
		s.place(Vector3(-0.03, -0.09, z), Vector3(0, -z * 3.0, 0))
		s.box(Vector3(0.022, 0.22, 0.105), color.darkened(0.28 if z == 0.0 else 0.18), 0.85)
	# Лук, тетива и стрела
	s.surface = Shape.WOOD
	s.bone = r.id("bow")
	s.move(0, 0, 0)
	s.box(Vector3(0.035, 0.17, 0.035), LEATHER)
	for limb: Array in [["limbA", 1.0], ["limbB", -1.0]]:
		s.bone = r.id(limb[0])
		s.place(Vector3(-0.015, limb[1] * 0.07, 0), Vector3(0, 0, limb[1] * 0.25))
		s.box(Vector3(0.028, 0.16, 0.03), WOOD.lightened(0.25))
		s.place(Vector3(-0.045, limb[1] * 0.17, 0), Vector3(0, 0, limb[1] * 0.05))
		s.box(Vector3(0.022, 0.08, 0.024), Look.PAPER)
	for part: String in ["stringA", "stringB"]:
		s.bone = r.id(part)
		s.move(0, 0.5, 0)
		s.box(Vector3(0.009, 1.0, 0.009), Look.PAPER)
	s.bone = r.id("arrow")
	s.move(0, 0, 0)
	s.lathe([Vector2(0.011, 0), Vector2(0.011, 0.85), Vector2(0.03, 0.85), Vector2(0, 1.0)], 4, [Look.PAPER, IRON, IRON])
	for turn: float in [0.0, PI / 2.0]:
		s.place(Vector3(0, 0.1, 0), Vector3(0, turn, 0))
		s.box(Vector3(0.06, 0.16, 0.006), Look.HEART)


static func _stand(r: Rig, yaw: float, lean: float) -> void:
	r.turn("hips", Vector3(0, yaw * 0.55, 0))
	r.turn("chest", Vector3(0, yaw * 0.45, lean))
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		r.reach("thigh" + side, "shin" + side, 0.11, Vector3(-z * 0.09, 0.03, z * 0.07), Vector3(1, 0, z * 0.6))
		r.face("foot" + side, Vector3(0, -0.5 - z * 0.5, 0))


## Ставит лук в руку и тянет тетиву к hand, если pull больше 0.
static func _draw_bow(r: Rig, at: Vector3, tilt: float, hand: Vector3, pull: float) -> void:
	r.reach("armL", "foreL", 0.15, at, Vector3(0.2, -0.8, -0.6))
	r.turn("bow", Vector3(0.15, 0, tilt), at)
	r.turn("limbA", Vector3(0, 0, 0.35 * pull))
	r.turn("limbB", Vector3(0, 0, -0.35 * pull))
	var a := r.find("limbA") * Vector3(-0.05, 0.2, 0)
	var b := r.find("limbB") * Vector3(-0.05, -0.2, 0)
	var middle := (a + b) / 2.0
	if pull > 0.0:
		middle = middle.lerp(hand, minf(1.0, pull * 1.5))
	r.stretch("stringA", middle, a)
	r.stretch("stringB", middle, b)


static func _flutter(r: Rig, turns: float, power: float) -> void:
	r.turn("cloak", Vector3(0.05 * sin(TAU * turns), 0, -0.15 - 0.12 * power * (1.0 + sin(TAU * turns))))
	r.turn("hem", Vector3(0.08 * sin(TAU * turns - 1.0), 0, -0.1 - 0.4 * power * (1.0 + sin(TAU * turns - 1.0))))


# --- Катапульта ---

static func _catapult(s: Shape, r: Rig, level: int) -> void:
	var size := 0.9 + level * 0.1
	var axle := 0.62 * size
	var beam := 0.26 * size
	var crank := Vector3(HUB * size, 0.36, 0.0)
	r.bone("frame", "", Vector3.ZERO)
	r.bone("arm", "frame", Vector3(0, axle, 0))
	r.bone("weight", "arm", Vector3(0.26 * size, -0.03, 0))
	r.bone("stone", "arm", Vector3(-0.84 * size, 0.13, 0))
	r.bone("winch", "frame", crank)
	r.bone("rope", "", Vector3.ZERO)
	for i in 4:
		r.bone("wheel%d" % i, "frame", Vector3((0.38 if i < 2 else -0.38) * size, 0.14, (beam + 0.09) * (1.0 if i % 2 == 0 else -1.0)))
	r.bone("hips", "", Vector3(crank.x + 0.04, 0.24, beam + 0.33))
	r.bone("chest", "hips", Vector3(0, 0.05, 0))
	r.bone("head", "chest", Vector3(0.01, 0.23, 0))
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		r.bone("arm" + side, "chest", Vector3(0, 0.16, z * 0.14))
		r.bone("fore" + side, "arm" + side, Vector3(0, -0.15, 0))
		r.bone("hand" + side, "fore" + side, Vector3(0, -0.15, 0))
		r.bone("thigh" + side, "hips", Vector3(0, -0.01, z * 0.06))
		r.bone("shin" + side, "thigh" + side, Vector3(0, -0.11, 0))
		r.bone("foot" + side, "shin" + side, Vector3(0, -0.11, 0))

	r.clip("fire", 110, func(t: float) -> void:
		var whip := pow(clampf(t / 0.045, 0.0, 1.0), 2.0)
		var after := maxf(0.0, t - 0.045)
		var ring := sin(after * 75.0) * exp(-after * 16.0) if t > 0.045 else 0.0
		var wound := _ease(t, 0.24, 0.8)
		# Ворот идёт рывками: зубец за зубцом
		var notch := wound * 9.0
		wound = (floorf(notch) + smoothstep(0.15, 0.7, fposmod(notch, 1.0))) / 9.0
		var angle := lerpf(lerpf(0.36, -1.3, whip), 0.36, wound) + ring * 0.28
		var jolt := sin(PI * clampf((t - 0.03) / 0.14, 0.0, 1.0))
		_machine(r, size, angle, -0.07 * jolt, 0.07 * jolt + ring * 0.03, wound * TAU * 4.0, ring * 0.8 - whip * (1.0 - wound) * 0.15)
		var load := _ease(t, 0.84, 0.9)
		r.resize("stone", 1.0 if t < 0.035 else load)
		var duck := _ease(t, 0.0, 0.04) * (1.0 - _ease(t, 0.12, 0.24))
		var cheer := _ease(t, 0.1, 0.16) * (1.0 - _ease(t, 0.2, 0.26))
		var work := _ease(t, 0.2, 0.26) * (1.0 - _ease(t, 0.8, 0.86))
		_gunner(r, size, beam, duck, cheer, work, wound * TAU * 4.0, 0.0))

	r.clip("idle", 72, func(t: float) -> void:
		_machine(r, size, 0.36, 0.0, 0.0, 0.0, 0.03 * sin(TAU * t))
		_gunner(r, size, beam, 0.0, 0.0, 0.0, 0.0, t))

	var color: Color = Look.TOWER.catapult
	var metal := IRON if level > 1 else WOOD_DARK
	var metal_surface := Shape.IRON if level > 1 else Shape.WOOD
	s.bone = r.id("frame")
	for side: float in [-1.0, 1.0]:
		s.surface = Shape.WOOD
		s.move(0, 0.16, side * beam)
		s.box(Vector3(1.1, 0.12, 0.1) * size, WOOD)
		for lean: float in [-0.45, 0.45]:
			s.place(Vector3(lean * 0.34, 0.42, side * beam), Vector3(0, 0, lean))
			s.box(Vector3(0.09, 0.6 * size, 0.09), WOOD_DARK)
		s.move(0, axle, side * beam)
		s.box(Vector3(0.2, 0.17, 0.11), WOOD.darkened(0.1))
		# Оковка и заклёпки
		s.surface = metal_surface
		for x: float in [-0.5, 0.0, 0.5]:
			s.move(x * size, 0.16, side * beam)
			s.box(Vector3(0.07, 0.135 * size, 0.115 * size), metal)
			s.move(x * size, 0.17, side * (beam + 0.062 * size))
			s.ball(Vector3.ONE * 0.018, metal.lightened(0.25), 0)
		s.surface = Shape.WOOD
		s.move(crank.x, 0.28, side * (beam - 0.02))
		s.box(Vector3(0.09, 0.26, 0.06), WOOD_DARK)
		if level == 3:
			s.surface = Shape.GOLD
			s.move(0.56 * size, 0.18, side * beam)
			s.ball(Vector3.ONE * 0.085, Look.COIN, 1)
			s.place(Vector3(0, axle, side * (beam + 0.06)), Vector3(side * PI / 2.0, 0, 0))
			s.lathe([Vector2(0.07, 0), Vector2(0.05, 0.03), Vector2(0, 0.04)], 8, [Look.COIN])
	s.surface = Shape.WOOD
	for x: float in [-0.42, 0.42]:
		s.move(x * size, 0.18, 0)
		s.box(Vector3(0.1, 0.1, 0.56 * size), WOOD)
	s.surface = Shape.CLOTH
	s.place(Vector3(0.24, axle - 0.2, beam + 0.04), Vector3(0, 0, 0))
	s.box(Vector3(0.24, 0.26, 0.02), color)
	s.surface = Shape.GOLD
	s.place(Vector3(0.24, axle - 0.18, beam + 0.055), Vector3(0, 0, PI / 4.0))
	s.box(Vector3(0.09, 0.09, 0.012), Look.COIN)
	s.surface = Shape.STONE # запас камней
	for p: Vector3 in [Vector3(-0.2, 0.08, -0.52), Vector3(-0.02, 0.08, -0.55), Vector3(-0.11, 0.2, -0.53)]:
		s.move(p.x, p.y, p.z)
		s.ball(Vector3.ONE * 0.1, STONE_DARK.lightened(0.05), 1, 0.08)
	for i in 4:
		s.bone = r.id("wheel%d" % i)
		s.place(Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
		s.lathe([Vector2(0.13, -0.035), Vector2(0.17, -0.04), Vector2(0.17, 0.04), Vector2(0.13, 0.035)], 12, [WOOD_DARK, metal, WOOD_DARK], [Shape.WOOD, metal_surface, Shape.WOOD])
		s.lathe([Vector2(0, -0.055), Vector2(0.045, -0.05), Vector2(0.045, 0.05), Vector2(0, 0.055)], 7, [metal], [metal_surface])
		s.surface = Shape.WOOD
		for spoke in 3:
			s.place(Vector3.ZERO, Vector3(0, 0, spoke * PI / 3.0))
			s.box(Vector3(0.28, 0.035, 0.03), WOOD.lightened(0.05))
	s.bone = r.id("arm")
	s.surface = Shape.WOOD
	s.place(Vector3(-0.3 * size, 0, 0), Vector3(0, 0, PI / 2.0))
	s.box(Vector3(0.11, 1.12 * size, 0.12), WOOD.lightened(0.15), 0.7)
	s.surface = metal_surface
	for x: float in [-0.6, -0.3]:
		s.move(x * size, 0, 0)
		s.box(Vector3(0.05, 0.125, 0.125), metal)
	s.place(Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
	s.lathe([Vector2(0, -0.34 * size), Vector2(0.055, -0.34 * size), Vector2(0.055, 0.34 * size), Vector2(0, 0.34 * size)], 8, [metal])
	s.surface = Shape.IRON
	s.move(-0.84 * size, 0.0, 0)
	s.lathe([Vector2(0, -0.06), Vector2(0.17, 0.0), Vector2(0.2, 0.1), Vector2(0.16, 0.1), Vector2(0, 0.02)], 9, [IRON])
	s.bone = r.id("stone")
	s.surface = Shape.STONE
	s.move(0, 0, 0)
	s.ball(Vector3.ONE * (0.13 + level * 0.015), STONE_DARK, 1, 0.1)
	s.bone = r.id("weight")
	s.surface = Shape.STONE
	s.move(0, -0.17 * size, 0)
	s.box(Vector3(0.23, 0.24, 0.28) * size, STONE_DARK, 0.9)
	s.surface = metal_surface
	for z: float in [-0.08, 0.08]:
		s.move(0, -0.14 * size, z * size)
		s.box(Vector3(0.24 * size, 0.29 * size, 0.035), metal)
	s.bone = r.id("winch")
	s.surface = Shape.WOOD
	s.place(Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
	s.lathe([Vector2(0, -beam), Vector2(0.05, -beam), Vector2(0.05, beam + 0.09), Vector2(0, beam + 0.09)], 8, [WOOD])
	s.surface = Shape.CLOTH
	s.lathe([Vector2(0.075, -0.07), Vector2(0.08, 0.0), Vector2(0.075, 0.07)], 8, [Look.PAPER.darkened(0.25)])
	s.surface = Shape.IRON
	s.move(0, 0.06, beam + 0.08)
	s.box(Vector3(0.035, 0.16, 0.025), IRON)
	s.place(Vector3(0, 0.13, beam + 0.15), Vector3(PI / 2.0, 0, 0))
	s.lathe([Vector2(0.018, -0.07), Vector2(0.018, 0.08), Vector2(0, 0.08)], 6, [WOOD_DARK])
	s.bone = r.id("rope")
	s.surface = Shape.CLOTH
	s.move(0, 0.5, 0)
	s.box(Vector3(0.028, 1.0, 0.028), Look.PAPER.darkened(0.2))
	_gunner_body(s, r, color)


## Поза механизма: наклон рычага, сдвиг и крен рамы, поворот ворота, качание противовеса.
static func _machine(r: Rig, size: float, angle: float, shift: float, tilt: float, wind: float, hang: float) -> void:
	r.turn("frame", Vector3(0, 0, tilt), Vector3(shift, absf(tilt) * 0.3, 0))
	r.turn("arm", Vector3(0, 0, angle))
	r.turn("weight", Vector3(0, 0, -angle - tilt + hang))
	r.turn("winch", Vector3(0, 0, wind))
	r.stretch("rope", r.find("winch").origin + Vector3(0, 0.06, 0), r.find("arm") * Vector3(-0.62 * size, -0.05, 0))
	for i in 4:
		r.turn("wheel%d" % i, Vector3(0, 0, -shift / 0.17))


## Наводчик: пригибается при выстреле, радуется и крутит ворот. look: ход времени, когда он ждёт.
static func _gunner(r: Rig, size: float, beam: float, duck: float, cheer: float, work: float, wind: float, look: float) -> void:
	var grip := Vector3(HUB * size, 0.36, beam + 0.15) + Basis(Vector3.BACK, wind) * Vector3(0, 0.13, 0)
	var sway := (grip - Vector3(HUB * size, 0.36, beam + 0.15)) * work
	var idle := sin(TAU * look)
	r.turn("hips", Vector3(-0.15 * work, 1.45 - 1.0 * (1.0 - work), 0), Vector3(sway.x * 0.3, -0.08 * duck + 0.05 * cheer + sway.y * 0.2, 0))
	r.turn("chest", Vector3(0, 0.1 * idle, -0.7 * duck - 0.35 * work - sway.y * 0.8 + 0.12 * cheer), Vector3(0, 0.006 * sin(TAU * look * 3.0), 0))
	r.turn("head", Vector3(0, 0.6 * idle * absf(idle), 0.1 * duck + 0.2 * work + 0.2 * cheer))
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		var hips := r.find("hips")
		r.reach("thigh" + side, "shin" + side, 0.11, Vector3(HUB * size + 0.04 + z * 0.09, 0.03, beam + 0.34 + z * 0.02), hips.basis.x)
		r.face("foot" + side, Vector3(0, 1.0, 0))
		var chest := r.find("chest")
		var free := chest * Vector3(0.12, -0.06, z * 0.15)
		free = free.lerp(chest * Vector3(0.1, 0.25, z * 0.08), duck).lerp(chest * Vector3(0.05, 0.42, z * 0.2), cheer)
		r.reach("arm" + side, "fore" + side, 0.15, free.lerp(grip + Vector3(0, 0, z * 0.02), work), chest.basis * Vector3(-0.4, -0.7, z * 0.6))


static func _gunner_body(s: Shape, r: Rig, color: Color) -> void:
	s.surface = Shape.CLOTH
	for side: String in ["R", "L"]:
		s.bone = r.id("thigh" + side)
		s.move(0, 0, 0)
		s.lathe([Vector2(0.05, -0.12), Vector2(0.065, 0.02), Vector2(0, 0.03)], 6, [LEATHER.darkened(0.2)])
		s.bone = r.id("shin" + side)
		s.lathe([Vector2(0.04, -0.1), Vector2(0.05, 0.0), Vector2(0, 0.03)], 6, [LEATHER.darkened(0.4)])
		s.bone = r.id("foot" + side)
		s.move(0.025, 0.0, 0)
		s.box(Vector3(0.13, 0.055, 0.075), LEATHER.darkened(0.45), 0.75)
		s.bone = r.id("arm" + side)
		s.move(0, 0, 0)
		s.lathe([Vector2(0.036, -0.15), Vector2(0.052, -0.02), Vector2(0, 0.05)], 6, [Look.PAPER.darkened(0.1)])
		s.bone = r.id("fore" + side)
		s.surface = Shape.SKIN
		s.lathe([Vector2(0.03, -0.14), Vector2(0.038, -0.02), Vector2(0, 0.02)], 6, [SKIN])
		s.bone = r.id("hand" + side)
		s.ball(Vector3.ONE * 0.04, SKIN.darkened(0.05), 1)
		s.surface = Shape.CLOTH
	s.bone = r.id("hips")
	s.move(0, 0, 0)
	s.lathe([Vector2(0.14, -0.09), Vector2(0.12, 0.03), Vector2(0.11, 0.06)], 8, [color.darkened(0.2), LEATHER])
	s.bone = r.id("chest")
	s.lathe([Vector2(0.115, 0), Vector2(0.145, 0.13), Vector2(0.1, 0.2), Vector2(0.05, 0.24)], 8, [color, color.lightened(0.08), color])
	s.bone = r.id("head")
	s.surface = Shape.SKIN
	s.move(0.01, 0.07, 0)
	s.ball(Vector3(0.08, 0.085, 0.08), SKIN, 1)
	s.place(Vector3(0.09, 0.07, 0), Vector3(0, 0, -1.8))
	s.lathe([Vector2(0.024, 0), Vector2(0, 0.04)], 5, [SKIN.darkened(0.12)])
	s.surface = Shape.LEAF # борода
	s.place(Vector3(0.05, 0.03, 0), Vector3(PI, 0, -0.25))
	s.lathe([Vector2(0.07, -0.02), Vector2(0.05, 0.06), Vector2(0, 0.14)], 6, [Color("9a5a34")])
	s.surface = Shape.IRON
	s.place(Vector3(0, 0.1, 0), Vector3(0, 0, 0.1))
	s.lathe([Vector2(0.11, 0), Vector2(0.085, 0.03), Vector2(0.06, 0.08), Vector2(0, 0.11)], 8, [IRON.darkened(0.15), IRON])


# --- Рунный камень ---

static func _rune(s: Shape, r: Rig, level: int) -> void:
	var color: Color = Look.TOWER.rune
	var big := 0.8 + level * 0.16
	var wide := 0.17 + level * 0.03
	var shards := 2 + level * 2
	# Глыба расколота на три части, вокруг неё кружат осколки
	r.bone("low", "", Vector3(0, -big * 0.16, 0))
	r.bone("mid", "", Vector3(0, big * 0.1, 0))
	r.bone("high", "", Vector3(0, big * 0.36, 0))
	r.bone("core", "", Vector3(0, big * 0.1, 0))
	for i in shards:
		var a := TAU * i / shards
		r.bone("shard%d" % i, "", Vector3(cos(a), 0, sin(a)) * (wide + 0.24))

	r.clip("fire", 48, func(t: float) -> void:
		var bang := _ease(t, 0.0, 0.07) * (1.0 - _ease(t, 0.12, 0.6))
		var ring := sin(t * 26.0) * exp(-t * 6.0)
		var charge := _ease(t, 0.7, 1.0)
		_float(r, t, big, shards, 0.17 * bang + 0.02 * ring, 0.32 * bang - 0.05 * charge, 0.35 + bang + charge * 0.5, bang))
	r.clip("idle", 64, func(t: float) -> void:
		_float(r, t, big, shards, 0.015 + 0.012 * sin(TAU * t), 0.02 * sin(TAU * t), 0.3, 0.0))

	var stones: Array = [["low", [Vector2(0, -big * 0.34), Vector2(wide * 0.62, -big * 0.16), Vector2(wide, big * 0.04), Vector2(wide * 0.8, big * 0.1), Vector2(0, big * 0.1)]],
		["mid", [Vector2(0, -big * 0.12), Vector2(wide * 0.85, -big * 0.12), Vector2(wide * 1.05, -big * 0.04), Vector2(wide, big * 0.09), Vector2(wide * 0.8, big * 0.12), Vector2(0, big * 0.12)]],
		["high", [Vector2(0, -big * 0.1), Vector2(wide * 0.8, -big * 0.1), Vector2(wide * 0.95, -big * 0.04), Vector2(wide * 0.7, big * 0.08), Vector2(0, big * 0.24)]]]
	for stone: Array in stones:
		s.bone = r.id(stone[0])
		s.surface = Shape.STONE
		s.glow = 0.0
		s.place(Vector3.ZERO, Vector3(0, PI / 4.0, 0))
		s.lathe(stone[1], 5, [STONE_DARK.darkened(0.25), STONE_DARK.darkened(0.15), STONE_DARK, Color("a9b9c4")])
		s.glow = 0.85
		for side in 5:
			var turn := Basis(Vector3.UP, side * TAU / 5.0 + TAU / 10.0)
			glyph(s, Transform3D(turn, turn * Vector3(wide * 0.8, 0, 0)), color, side + stone[0].length(), 0.8)
		s.glow = 0.0
	s.bone = r.id("core")
	s.surface = Shape.ICE
	s.glow = 0.9
	s.move(0, 0, 0)
	s.lathe([Vector2(0, -big * 0.34), Vector2(wide * 0.55, 0), Vector2(0, big * 0.34)], 6, [color.lightened(0.35), color.lightened(0.55)])
	for i in shards:
		s.bone = r.id("shard%d" % i)
		s.glow = 0.35
		s.place(Vector3.ZERO, Vector3(0.3, 0, 0.3))
		s.lathe([Vector2(0, -0.09), Vector2(0.045, 0), Vector2(0, 0.13)], 5, [color.lightened(0.2), color.lightened(0.5)])
	s.glow = 0.0


## gap: насколько разошлись части глыбы, push: насколько разлетелись осколки.
static func _float(r: Rig, t: float, big: float, shards: int, gap: float, push: float, core: float, bang: float) -> void:
	var a := TAU * t
	r.turn("low", Vector3(0, 0.25 * bang, 0), Vector3(0, -gap, 0))
	r.turn("mid", Vector3(0.05 * sin(a), -0.35 * bang, 0), Vector3(0, 0.02 * bang, 0))
	r.turn("high", Vector3(0, 0.5 * bang, 0.08 * bang), Vector3(0, gap * 1.3, 0))
	r.resize("core", core + 0.1 * sin(a))
	for i in shards:
		var phase := TAU * i / shards * 2.0
		var out := Vector3(cos(TAU * i / shards), 0, sin(TAU * i / shards))
		r.turn("shard%d" % i, Vector3(0, a, 0.3 * sin(a + phase) - 0.6 * bang), out * push + Vector3(0, 0.09 * sin(a + phase) + 0.12 * (i % 2) * big, 0))


## Свой знак из трёх чёрточек, на настоящие алфавиты не похож.
static func glyph(s: Shape, where: Transform3D, color: Color, variant: int, size := 1.0) -> void:
	s.surface = Shape.ICE
	for part: Array in [[Vector3(0, 0, 0), 0.0, 0.2], [Vector3(0, 0.05, 0.035), 0.8 if variant % 2 == 0 else -0.8, 0.1], [Vector3(0, -0.04, -0.035), -0.7 if variant % 3 == 0 else 0.7, 0.1]]:
		s.at = where * Transform3D(Basis(Vector3.RIGHT, part[1]), part[0] * size)
		s.box(Vector3(0.03, part[2], 0.03) * size, color.lightened(0.35))
