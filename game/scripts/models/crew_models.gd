extends RefCounted
## Живая часть башен: стрелок, мортира с техником и парящая ЭМИ-катушка.
## У каждой две записи движения: fire (от выстрела до полной готовности) и idle (ждёт врагов).

const Shape = preload("res://scripts/models/shape.gd")
const Rig = preload("res://scripts/models/rig.gd")
const Look = preload("res://scripts/look.gd")
const STEEL := Color("8e97ad")
const DARK := Color("2a3047")
const RUBBER := Color("1b2033")
const COAT := Color("3a4a78")
const SKIN := Color("d9a98a")

static var _made := {}


## Модель и скелет: { mesh, rig }. Строится один раз, дальше берётся готовая.
static func get_model(kind: String, level: int) -> Dictionary:
	if kind == "gunner":
		level = 1 # уровень меняет число стрелков, а не их вид
	var key := "%s%d" % [kind, level]
	if not _made.has(key):
		var s := Shape.new(5 + level)
		var r := Rig.new()
		match kind:
			"gunner": _gunner(s, r)
			"mortar": _mortar(s, r, level)
			_: _coil(s, r, level)
		r.finish(Look.TOWER.emp.lightened(0.4) if kind == "emp" else Color.BLACK)
		_made[key] = { "mesh": s.mesh(), "rig": r }
	return _made[key]


## Плавный ход от 0 до 1 между моментами from и to.
static func _ease(t: float, from: float, to: float) -> float:
	return smoothstep(from, to, t)


## Скелет человека: одинаковый у стрелка и техника.
static func _person_bones(r: Rig, hips: Vector3) -> void:
	r.bone("hips", "", hips)
	r.bone("chest", "hips", Vector3(0, 0.06, 0))
	r.bone("head", "chest", Vector3(0.01, 0.23, 0))
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		r.bone("arm" + side, "chest", Vector3(0, 0.17, z * 0.13))
		r.bone("fore" + side, "arm" + side, Vector3(0, -0.15, 0))
		r.bone("hand" + side, "fore" + side, Vector3(0, -0.15, 0))
		r.bone("thigh" + side, "hips", Vector3(0, -0.01, z * 0.06))
		r.bone("shin" + side, "thigh" + side, Vector3(0, -0.12, 0))
		r.bone("foot" + side, "shin" + side, Vector3(0, -0.11, 0))


static func _person(s: Shape, r: Rig, coat: Color, light: Color) -> void:
	for side: String in ["R", "L"]:
		s.surface = Shape.CLOTH
		s.bone = r.id("thigh" + side)
		s.move(0, 0, 0)
		s.lathe([Vector2(0.045, -0.13), Vector2(0.06, 0.02), Vector2(0, 0.03)], 6, [DARK])
		s.bone = r.id("shin" + side)
		s.lathe([Vector2(0.036, -0.11), Vector2(0.046, 0.0), Vector2(0, 0.03)], 6, [RUBBER])
		s.bone = r.id("foot" + side)
		s.surface = Shape.TILE
		s.move(0.025, 0.0, 0)
		s.box(Vector3(0.13, 0.055, 0.07), RUBBER, 0.75)
		s.bone = r.id("arm" + side)
		s.surface = Shape.CLOTH
		s.move(0, 0, 0)
		s.lathe([Vector2(0.034, -0.15), Vector2(0.048, -0.02), Vector2(0, 0.05)], 6, [coat.lightened(0.1)])
		s.bone = r.id("fore" + side)
		s.surface = Shape.IRON
		s.lathe([Vector2(0.028, -0.14), Vector2(0.04, -0.07), Vector2(0.032, 0.02)], 6, [STEEL, DARK])
		s.bone = r.id("hand" + side)
		s.ball(Vector3.ONE * 0.034, RUBBER.lightened(0.1), 1)
	s.bone = r.id("hips")
	s.surface = Shape.CLOTH
	s.move(0, 0, 0)
	s.lathe([Vector2(0.135, -0.13), Vector2(0.11, 0.02), Vector2(0.1, 0.07)], 8, [coat.darkened(0.2), RUBBER])
	s.bone = r.id("chest")
	s.lathe([Vector2(0.1, 0), Vector2(0.135, 0.13), Vector2(0.095, 0.2), Vector2(0.045, 0.24)], 8, [coat, coat.lightened(0.08), coat])
	s.surface = Shape.TILE
	s.move(0.075, 0.12, 0)
	s.box(Vector3(0.09, 0.13, 0.17), DARK, 0.9)
	s.surface = Shape.GLOSS
	s.glow = 0.9
	s.move(0.122, 0.13, 0.03)
	s.box(Vector3(0.008, 0.02, 0.07), light)
	# Полосы на плечах: сверху видно, что это свои
	for z: float in [-1.0, 1.0]:
		s.place(Vector3(0, 0.215, z * 0.09), Vector3(z * 0.45, 0, 0))
		s.box(Vector3(0.09, 0.014, 0.045), light)
	s.glow = 0.0


# --- Стрелок ---

const HOLD := Vector3(0.1, 0.43, 0.05) ## рукоять винтовки у плеча
const BELT := Vector3(0.02, 0.26, 0.16)

static func _gunner(s: Shape, r: Rig) -> void:
	_person_bones(r, Vector3(0, 0.26, 0))
	r.bone("cloak", "chest", Vector3(-0.09, 0.05, 0))
	r.bone("hem", "cloak", Vector3(0, -0.15, 0))
	r.bone("rifle", "", Vector3.ZERO)
	r.bone("bolt", "rifle", Vector3(-0.02, 0.02, 0))
	r.bone("cell", "", Vector3.ZERO)

	r.clip("fire", 48, func(t: float) -> void:
		# Отдача, пустая батарея падает, рука берёт с пояса новую, вставляет и прижимает приклад
		var kick := (1.0 - _ease(t, 0.03, 0.2)) * _ease(t, 0.0, 0.015)
		var lower := _ease(t, 0.12, 0.3) * (1.0 - _ease(t, 0.72, 0.92))
		var reach := _ease(t, 0.2, 0.36)
		var insert := _ease(t, 0.42, 0.6)
		var clap := _ease(t, 0.56, 0.6) * (1.0 - _ease(t, 0.6, 0.72))
		_stand(r, -0.55 + 0.25 * lower, 0.12 * kick - 0.1)
		r.turn("head", Vector3(0.12 * (1.0 - lower), 0.55 - 0.25 * lower, 0.06 - 0.35 * lower + 0.08 * kick))
		var hold := HOLD + Vector3(-0.07 * kick + 0.03 * lower, 0.015 * kick - 0.07 * lower + 0.02 * clap, 0.0)
		_aim(r, hold, 0.22 * kick + 0.45 * lower, -0.5 * lower)
		r.turn("bolt", Vector3.ZERO, Vector3(-0.05 * kick - 0.04 * clap, 0, 0))
		var slot := r.find("rifle") * Vector3(0.09, -0.05, 0)
		var free := slot.lerp(BELT, reach).lerp(slot, insert)
		var hand := (r.find("rifle") * Vector3(0.22, -0.02, 0)).lerp(free, _ease(t, 0.16, 0.24) * (1.0 - _ease(t, 0.62, 0.72)))
		r.reach("armL", "foreL", 0.15, hand, Vector3(0.1, -0.9, -0.5))
		if t < 0.1:
			_cell(r, slot, r.find("rifle").basis, 1.0)
		elif t < 0.34: # выброшенная батарея летит вниз
			var fall := (t - 0.1) / 0.24
			_cell(r, slot + Vector3(0.03, -0.42 * fall * fall, 0.12 * fall), Basis(Vector3.BACK, fall * 5.0), 1.0 - _ease(fall, 0.8, 1.0))
		else:
			_cell(r, free, r.find("rifle").basis, 1.0)
		_flutter(r, t * 2.0, 0.25 + kick * 0.8))

	r.clip("idle", 64, func(t: float) -> void:
		var a := TAU * t
		var breath := sin(a * 2.0)
		_stand(r, -0.25 + 0.15 * sin(a), 0.03)
		r.turn("chest", Vector3(0, -0.1 * sin(a), 0.02 * breath), Vector3(0, 0.008 * breath, 0))
		r.turn("head", Vector3(0, 0.25 + 0.75 * sin(a) * absf(sin(a)), -0.05 + 0.05 * sin(a * 3.0)))
		_aim(r, Vector3(0.1, 0.33 + 0.008 * breath, 0.1), -0.55, 0.35)
		r.reach("armL", "foreL", 0.15, r.find("rifle") * Vector3(0.2, -0.02, 0), Vector3(0.1, -0.9, -0.5))
		_cell(r, r.find("rifle") * Vector3(0.09, -0.05, 0), r.find("rifle").basis, 1.0)
		_flutter(r, t * 3.0, 0.2))

	var light: Color = Look.TOWER.gunner
	_person(s, r, COAT, light)
	s.bone = r.id("head")
	s.surface = Shape.TILE
	s.move(0.005, 0.08, 0)
	s.ball(Vector3(0.088, 0.095, 0.085), STEEL.darkened(0.15), 1)
	s.surface = Shape.IRON
	s.move(-0.01, 0.16, 0)
	s.box(Vector3(0.13, 0.03, 0.03), DARK)
	s.surface = Shape.GLOSS
	s.glow = 0.95
	s.move(0.072, 0.09, 0)
	s.box(Vector3(0.035, 0.032, 0.13), light)
	s.move(-0.02, 0.178, 0)
	s.box(Vector3(0.09, 0.01, 0.014), light)
	s.glow = 0.0
	s.surface = Shape.IRON
	s.move(-0.02, 0.14, 0.085)
	s.lathe([Vector2(0.008, 0), Vector2(0.005, 0.16), Vector2(0, 0.16)], 4, [DARK])
	# Плащ
	s.surface = Shape.CLOTH
	for part: Array in [["cloak", 0.075, 0.19], ["hem", 0.09, 0.18]]:
		s.bone = r.id(part[0])
		for z: float in [-1.0, 0.0, 1.0]:
			s.place(Vector3(-0.02, -0.07, z * part[1]), Vector3(0, -z * 0.25, 0))
			s.box(Vector3(0.022, part[2], 0.09), COAT.darkened(0.3 if z == 0.0 else 0.15), 0.85)
	# Рельсовая винтовка: два полоза, между ними заряд
	s.bone = r.id("rifle")
	s.surface = Shape.TILE
	s.move(0.02, 0.0, 0)
	s.box(Vector3(0.24, 0.06, 0.036), DARK)
	s.move(-0.13, -0.012, 0)
	s.box(Vector3(0.1, 0.075, 0.03), RUBBER, 0.8)
	s.surface = Shape.IRON
	for y: float in [-0.013, 0.02]:
		s.move(0.28, y, 0)
		s.box(Vector3(0.3, 0.014, 0.026), STEEL)
	s.move(0.06, 0.05, 0)
	s.box(Vector3(0.1, 0.025, 0.022), RUBBER)
	s.surface = Shape.GLOSS
	s.glow = 0.95
	s.move(0.27, 0.004, 0)
	s.box(Vector3(0.3, 0.012, 0.012), light)
	s.move(0.115, 0.05, 0)
	s.box(Vector3(0.008, 0.02, 0.018), light)
	s.glow = 0.0
	s.bone = r.id("bolt")
	s.surface = Shape.IRON
	s.move(0, 0.0, 0.028)
	s.box(Vector3(0.05, 0.018, 0.02), STEEL.lightened(0.2))
	s.bone = r.id("cell")
	s.move(0, -0.01, 0)
	s.box(Vector3(0.045, 0.075, 0.03), STEEL.darkened(0.2))
	s.surface = Shape.GLOSS
	s.glow = 0.9
	s.move(0, -0.02, 0)
	s.box(Vector3(0.03, 0.03, 0.034), light)
	s.glow = 0.0


## Винтовка: рукоять в точке hold, up: ствол вверх, side: ствол вбок. Правая рука держит её всегда.
static func _aim(r: Rig, hold: Vector3, up: float, side: float) -> void:
	r.turn("rifle", Vector3(0, side, up), hold)
	r.reach("armR", "foreR", 0.15, r.find("rifle") * Vector3(-0.03, -0.045, 0.01), Vector3(-0.6, -0.5, 0.7))


static func _cell(r: Rig, at: Vector3, turn: Basis, size: float) -> void:
	r.turn("cell", turn.get_euler(), at)
	if size < 1.0:
		r.resize("cell", size)


static func _stand(r: Rig, yaw: float, lean: float) -> void:
	r.turn("hips", Vector3(0, yaw * 0.55, 0))
	r.turn("chest", Vector3(0, yaw * 0.45, lean))
	for side: String in ["R", "L"]:
		var z := 1.0 if side == "R" else -1.0
		r.reach("thigh" + side, "shin" + side, 0.11, Vector3(-z * 0.09, 0.03, z * 0.07), Vector3(1, 0, z * 0.6))
		r.face("foot" + side, Vector3(0, -0.5 - z * 0.5, 0))


static func _flutter(r: Rig, turns: float, power: float) -> void:
	r.turn("cloak", Vector3(0.05 * sin(TAU * turns), 0, -0.15 - 0.12 * power * (1.0 + sin(TAU * turns))))
	r.turn("hem", Vector3(0.08 * sin(TAU * turns - 1.0), 0, -0.1 - 0.4 * power * (1.0 + sin(TAU * turns - 1.0))))


# --- Мортира ---

## Ствол поднят на 55 градусов. Робот-заряжающий берёт снаряд из стойки и опускает в ствол, техник работает за пультом.
static func _mortar(s: Shape, r: Rig, level: int) -> void:
	var size := 0.85 + level * 0.13
	var pivot := Vector3(-0.12, 0.34, 0)
	var rack := Vector3(-0.35, 0.3, -0.5)
	var length := 0.95 * size
	r.bone("mount", "", Vector3.ZERO)
	r.bone("barrel", "mount", pivot)
	r.bone("tube", "barrel", Vector3.ZERO)
	r.bone("loader", "", Vector3(0.08, 0.1, -0.5))
	r.bone("boom", "loader", Vector3(0, 0.34, 0))
	r.bone("jib", "boom", Vector3(0, -0.62 * size, 0))
	r.bone("claw", "", Vector3.ZERO)
	r.bone("shell", "", Vector3.ZERO)
	_person_bones(r, Vector3(-0.4, 0.24, 0.52))

	var pose := func(t: float, look: float) -> void:
		var shot := _ease(t, 0.0, 0.02) if look < 0.0 else 0.0
		var recoil := shot * (1.0 - _ease(t, 0.05, 0.3))
		var shiver := sin(t * 90.0) * exp(-t * 14.0) * shot
		r.turn("mount", Vector3(0, 0, 0.05 * recoil + 0.02 * shiver), Vector3(-0.04 * recoil, 0, 0))
		var dip := _ease(t, 0.42, 0.52) * (1.0 - _ease(t, 0.8, 0.94)) if look < 0.0 else 0.0
		r.turn("barrel", Vector3(0, 0, -0.62 + 0.24 * dip + 0.03 * shiver))
		r.turn("tube", Vector3.ZERO, Vector3(0, -0.24 * size * recoil, 0))
		var mouth := r.find("tube") * Vector3(0, length + 0.16, 0)
		var inside := r.find("tube") * Vector3(0, length * 0.4, 0)
		# Путь клешни: стойка, дуло, снова стойка
		var grab := _ease(t, 0.14, 0.28)
		var lift := _ease(t, 0.34, 0.6)
		var back := _ease(t, 0.72, 0.92)
		var rest := rack + Vector3(0.2, 0.42, 0.05)
		var tip := rest.lerp(rack + Vector3(0, 0.2, 0), grab).lerp(mouth, lift).lerp(rest, back) if look < 0.0 else rest + Vector3(0.02, 0.025, 0) * sin(TAU * look)
		if look < 0.0:
			tip.y += 0.22 * sin(PI * lift) + 0.12 * sin(PI * back)
		r.face("loader", Vector3(0, atan2(-(tip.z + 0.5), tip.x - 0.08), 0))
		r.reach("boom", "jib", 0.62 * size, tip + Vector3(0, 0.1, 0), Vector3(0, 1, 0))
		r.turn("claw", Vector3(0, 0, -0.62 * lift * (1.0 - back)), tip)
		var drop := _ease(t, 0.62, 0.7)
		var at := (rack + Vector3(0, 0.1, 0)).lerp(tip - Vector3(0, 0.08, 0), _ease(t, 0.28, 0.34)) if look < 0.0 else inside
		if lift > 0.0 and look < 0.0:
			at = (tip - Vector3(0, 0.08, 0)).lerp(inside, drop)
		r.turn("shell", Vector3(0, 0, -0.62 * lift), at)
		if drop >= 1.0 or look >= 0.0 or t < 0.16:
			r.resize("shell", 0.0)
		# Техник
		var duck := shot * (1.0 - _ease(t, 0.12, 0.26))
		var work := _ease(t, 0.24, 0.32) * (1.0 - _ease(t, 0.9, 0.98)) if look < 0.0 else 0.35
		var tap := sin(t * 70.0) * work if look < 0.0 else sin(TAU * look * 4.0) * 0.3
		var idle := sin(TAU * maxf(look, 0.0))
		r.turn("hips", Vector3(0, -0.2, 0), Vector3(-0.03 * duck, -0.08 * duck, 0))
		r.turn("chest", Vector3(0, 0.12 * idle, -0.6 * duck - 0.16 * work))
		r.turn("head", Vector3(0, 0.5 * idle * absf(idle) + 0.5 * dip, 0.15 * duck - 0.1 * work + 0.25 * dip))
		for side: String in ["R", "L"]:
			var z := 1.0 if side == "R" else -1.0
			r.reach("thigh" + side, "shin" + side, 0.11, Vector3(-0.4 + z * 0.05, 0.03, 0.52 + z * 0.075), Vector3(1, 0, 0.0))
			r.face("foot" + side, Vector3(0, -0.2, 0))
			var chest := r.find("chest")
			var keys := Vector3(-0.19, 0.335 + 0.02 * maxf(0.0, tap * z), 0.48 + z * 0.06 + 0.02 * tap)
			r.reach("arm" + side, "fore" + side, 0.15, keys.lerp(chest * Vector3(0.08, 0.27, z * 0.09), duck), chest.basis * Vector3(-0.4, -0.8, z * 0.5))

	r.clip("fire", 110, func(t: float) -> void: pose.call(t, -1.0))
	r.clip("idle", 72, func(t: float) -> void: pose.call(1.0, t))

	var light: Color = Look.TOWER.mortar
	s.bone = r.id("mount")
	s.surface = Shape.IRON
	s.move(0, 0.0, 0)
	s.lathe([Vector2(0.46 * size, 0), Vector2(0.46 * size, 0.07), Vector2(0.4 * size, 0.11), Vector2(0, 0.11)], 12, [DARK, STEEL, DARK])
	for z: float in [-1.0, 1.0]:
		s.surface = Shape.TILE
		s.place(Vector3(-0.08, 0.26, z * 0.21 * size), Vector3(0, 0, 0.12))
		s.box(Vector3(0.36 * size, 0.36, 0.07), Color("4f5a78"), 0.6)
		s.surface = Shape.IRON
		s.place(pivot + Vector3(0, 0, z * 0.21 * size), Vector3(z * PI / 2.0, 0, 0))
		s.lathe([Vector2(0.1, 0), Vector2(0.09, 0.06), Vector2(0, 0.07)], 9, [STEEL, STEEL.lightened(0.1)])
	s.surface = Shape.GLOSS
	s.glow = 0.9
	s.move(0.3 * size, 0.09, 0)
	s.box(Vector3(0.05, 0.05, 0.36 * size), light)
	s.glow = 0.0
	s.bone = r.id("barrel")
	s.surface = Shape.TILE
	s.move(0, 0.06, 0)
	s.box(Vector3(0.36, 0.42, 0.32) * size, Color("5a678a"), 0.85)
	s.surface = Shape.IRON
	for z: float in [-0.14, 0.14]: # накатники
		s.move(0.13 * size, 0.2, z * size)
		s.lathe([Vector2(0.035, -0.1), Vector2(0.035, 0.3), Vector2(0, 0.3)], 7, [STEEL])
	s.bone = r.id("tube")
	s.move(0, 0, 0)
	var bore := 0.13 * size
	s.lathe([Vector2(bore * 1.15, 0.05), Vector2(bore * 1.1, length * 0.55), Vector2(bore, length * 0.6), Vector2(bore, length * 0.88), Vector2(bore * 1.3, length * 0.9), Vector2(bore * 1.3, length), Vector2(bore * 0.85, length), Vector2(bore * 0.8, length * 0.7), Vector2(0, length * 0.7)], 10,
		[DARK.lightened(0.12), STEEL, DARK.lightened(0.08), STEEL, STEEL, STEEL.lightened(0.1), RUBBER, RUBBER])
	s.surface = Shape.GLOSS
	s.glow = 0.9
	for i in level:
		var y := length * (0.64 + i * 0.075)
		s.lathe([Vector2(bore * 1.04, y), Vector2(bore * 1.04, y + 0.03)], 10, [light])
	s.glow = 0.0
	# Робот-заряжающий
	s.bone = r.id("loader")
	s.surface = Shape.IRON
	s.move(0, 0, 0)
	s.lathe([Vector2(0.13, -0.1), Vector2(0.12, 0.06), Vector2(0.06, 0.1), Vector2(0.05, 0.34), Vector2(0, 0.36)], 9, [DARK, STEEL, DARK])
	for part: Array in [["boom", 0.05], ["jib", 0.038]]:
		s.bone = r.id(part[0])
		s.surface = Shape.TILE
		s.move(0, -0.31 * size, 0)
		s.box(Vector3(part[1] * 1.7, 0.58 * size, part[1] * 1.5), Look.AMBER.darkened(0.12), 1.15)
		s.surface = Shape.IRON
		s.place(Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
		s.lathe([Vector2(0, -0.06), Vector2(part[1] * 1.3, -0.06), Vector2(part[1] * 1.3, 0.06), Vector2(0, 0.06)], 8, [STEEL, DARK])
	s.bone = r.id("claw")
	s.move(0, 0.05, 0)
	s.lathe([Vector2(0.05, -0.03), Vector2(0.05, 0.06), Vector2(0, 0.07)], 8, [STEEL])
	for i in 3:
		var a := TAU * i / 3.0
		s.place(Vector3(cos(a) * 0.075, -0.03, sin(a) * 0.075), Vector3(0, -a, 0))
		s.box(Vector3(0.022, 0.14, 0.04), DARK.lightened(0.15))
	s.bone = r.id("shell")
	s.surface = Shape.TILE
	s.move(0, 0, 0)
	s.lathe([Vector2(0.03, -0.12), Vector2(0.065, -0.06), Vector2(0.065, 0.05), Vector2(0, 0.14)], 8, [DARK, Color("a84a2c"), STEEL])
	# Стойка со снарядами и пульт стоят на платформе
	s.bone = r.id("mount")
	for i in 3:
		s.surface = Shape.TILE
		s.move(rack.x + (i % 2) * 0.15 - 0.02, 0.16, rack.z + (i / 2) * 0.15 - 0.02)
		s.lathe([Vector2(0.06, -0.1), Vector2(0.06, 0.06), Vector2(0, 0.15)], 8, [Color("a84a2c"), STEEL])
	s.surface = Shape.IRON
	s.place(Vector3(-0.15, 0.17, 0.48), Vector3(0, 0, 0.0))
	s.box(Vector3(0.12, 0.3, 0.24), DARK, 0.9)
	s.surface = Shape.GLOSS
	s.glow = 0.8
	s.place(Vector3(-0.15, 0.36, 0.48), Vector3(0, 0, -0.9))
	s.box(Vector3(0.02, 0.17, 0.24), Look.CYAN.darkened(0.1))
	s.glow = 0.0
	_person(s, r, Color("7a4a34"), light)
	s.bone = r.id("head")
	s.surface = Shape.SKIN
	s.move(0.01, 0.07, 0)
	s.ball(Vector3(0.078, 0.085, 0.076), SKIN, 1)
	s.surface = Shape.TILE # каска, наушники и очки
	s.place(Vector3(0, 0.095, 0), Vector3(0, 0, 0.12))
	s.lathe([Vector2(0.105, 0), Vector2(0.09, 0.03), Vector2(0.06, 0.08), Vector2(0, 0.1)], 9, [light.darkened(0.2), light.darkened(0.1)])
	for z: float in [-1.0, 1.0]:
		s.move(0, 0.07, z * 0.085)
		s.box(Vector3(0.05, 0.06, 0.03), RUBBER)
	s.surface = Shape.GLOSS
	s.glow = 0.6
	s.move(0.075, 0.08, 0)
	s.box(Vector3(0.025, 0.03, 0.1), Look.CYAN)
	s.glow = 0.0


# --- ЭМИ-катушка ---

static func _coil(s: Shape, r: Rig, level: int) -> void:
	var color: Color = Look.TOWER.emp
	var big := 0.8 + level * 0.16
	var wide := 0.17 + level * 0.03
	var shards := 2 + level * 2
	# Кольца парят отдельно, вокруг кружат электроды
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

	# Три кольца-обмотки вокруг светящегося заряда
	for part: Array in [["low", 1.15], ["mid", 1.5], ["high", 1.0]]:
		var ring: float = wide * part[1]
		s.bone = r.id(part[0])
		s.move(0, 0, 0)
		_ring(s, ring, 0.05, 0.05, STEEL, DARK, Shape.IRON)
		s.glow = 0.9
		_ring(s, ring + 0.045, 0.012, 0.02, color, color, Shape.GLOSS)
		s.glow = 0.0
		for i in 4:
			var a := TAU * (i + 0.5) / 4.0
			s.surface = Shape.TILE
			s.place(Vector3(cos(a) * ring, 0, sin(a) * ring), Vector3(0, -a, 0))
			s.box(Vector3(0.13, 0.15, 0.1), DARK.lightened(0.1))
	s.bone = r.id("core")
	s.surface = Shape.GLOSS
	s.glow = 0.95
	s.move(0, 0, 0)
	s.ball(Vector3.ONE * wide * 1.1, color.lightened(0.45), 1)
	s.lathe([Vector2(0, -big * 0.42), Vector2(0.03, -big * 0.2), Vector2(0.03, big * 0.2), Vector2(0, big * 0.42)], 5, [color.lightened(0.3)])
	# Электроды
	for i in shards:
		s.bone = r.id("shard%d" % i)
		s.surface = Shape.IRON
		s.glow = 0.0
		s.place(Vector3.ZERO, Vector3(0.3, 0, 0.3))
		s.lathe([Vector2(0, -0.12), Vector2(0.032, -0.08), Vector2(0.032, 0.02), Vector2(0, 0.03)], 6, [STEEL])
		s.surface = Shape.GLOSS
		s.glow = 0.9
		s.lathe([Vector2(0.026, 0.02), Vector2(0.026, 0.05), Vector2(0, 0.12)], 6, [color.lightened(0.35)])
	s.glow = 0.0


## Кольцо прямоугольного сечения.
static func _ring(s: Shape, r: float, thick: float, tall: float, outer: Color, inner: Color, surface: Vector4) -> void:
	s.surface = surface
	s.lathe([Vector2(r - thick, -tall), Vector2(r + thick, -tall), Vector2(r + thick, tall), Vector2(r - thick, tall), Vector2(r - thick, -tall)], 14, [inner, outer, outer.lightened(0.1), inner])


## gap: насколько разошлись кольца, push: насколько разлетелись электроды.
static func _float(r: Rig, t: float, big: float, shards: int, gap: float, push: float, core: float, bang: float) -> void:
	var a := TAU * t
	r.turn("low", Vector3(0.12 * sin(a), 0.25 * bang, 0.1 * cos(a)), Vector3(0, -gap, 0))
	r.turn("mid", Vector3(0.35 * sin(a) + TAU * bang * 0.12, -0.35 * bang, 0.35 * cos(a)), Vector3(0, 0.02 * bang, 0))
	r.turn("high", Vector3(-0.12 * sin(a), 0.5 * bang, 0.12 * cos(a) + 0.08 * bang), Vector3(0, gap * 1.3, 0))
	r.resize("core", core + 0.1 * sin(a))
	for i in shards:
		var phase := TAU * i / shards * 2.0
		var out := Vector3(cos(TAU * i / shards), 0, sin(TAU * i / shards))
		r.turn("shard%d" % i, Vector3(0, a, 0.3 * sin(a + phase) - 0.6 * bang), out * push + Vector3(0, 0.09 * sin(a + phase) + 0.12 * (i % 2) * big, 0))
