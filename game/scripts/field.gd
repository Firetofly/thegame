extends Node2D
## Рисует поле боя: траву, дорогу, башни, врагов и вспышки. На правила не влияет.

const Battle = preload("res://scripts/battle.gd")
const Look = preload("res://scripts/look.gd")
const SLOT_RADIUS := 28.0

var battle: Battle
var hovered_slot := -1
var selected_slot := -1
var preview_kind := ""
var _time := 0.0
var _road: PackedVector2Array
var _decor: Array[Dictionary] = []
var _effects: Array[Dictionary] = [] ## kind, pos, age, life и свои поля
var _recoil := {} ## площадка -> остаток отдачи
var _shake := 0.0


func setup(p_battle: Battle) -> void:
	battle = p_battle
	_road = battle.road.get_baked_points()
	_effects.clear()
	_recoil.clear()
	_shake = 0.0
	hovered_slot = -1
	selected_slot = -1
	preview_kind = ""
	battle.enemy_died.connect(_on_enemy_died)
	battle.enemy_leaked.connect(func() -> void: _shake = 0.35)
	battle.shot_landed.connect(_on_shot_landed)
	battle.tower_fired.connect(func(slot: int) -> void: _recoil[slot] = 1.0)
	if _decor.is_empty():
		_scatter_decor()


func advance(dt: float) -> void:
	_time += dt
	_shake = maxf(0.0, _shake - dt)
	position = Vector2(sin(_time * 71.0), cos(_time * 57.0)) * _shake * 14.0
	for slot: int in _recoil:
		_recoil[slot] = maxf(0.0, _recoil[slot] - dt * 6.0)
	for effect: Dictionary in _effects.duplicate():
		effect.age += dt
		if effect.age >= effect.life:
			_effects.erase(effect)


func _process(_dt: float) -> void:
	queue_redraw()


func slot_at(point: Vector2) -> int:
	for i in battle.slots.size():
		if battle.slots[i].distance_to(point) <= SLOT_RADIUS + 8.0:
			return i
	return -1


func _on_enemy_died(pos: Vector2, reward: int) -> void:
	_effects.append({ "kind": "coins", "pos": pos, "age": 0.0, "life": 0.8, "text": "+%d" % reward })
	_effects.append({ "kind": "puff", "pos": pos, "age": 0.0, "life": 0.35 })


func _on_shot_landed(pos: Vector2, kind: String, splash: float) -> void:
	if splash > 0.0:
		_effects.append({ "kind": "blast", "pos": pos, "age": 0.0, "life": 0.3, "radius": splash,
			"color": Look.TOWER.frost if kind == "frost" else Look.COIN })


func _scatter_decor() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 260:
		var pos := Vector2(rng.randf_range(0, 1280), rng.randf_range(66, 715))
		var clear := pos.distance_to(battle.road.get_closest_point(pos)) > 44.0
		for slot in battle.slots:
			clear = clear and pos.distance_to(slot) > 46.0
		if clear:
			_decor.append({ "pos": pos, "size": rng.randf_range(0.7, 1.3), "kind": rng.randi() % 9 })


func _draw() -> void:
	if battle == null:
		return
	_draw_ground()
	for i in battle.slots.size():
		if not battle.towers.has(i):
			_draw_empty_slot(i)
	_draw_range()
	for enemy in battle.enemies:
		_draw_enemy(enemy)
	for i: int in battle.towers:
		_draw_tower(i)
	for shot in battle.shots:
		_draw_shot(shot)
	for effect in _effects:
		_draw_effect(effect)


func _draw_ground() -> void:
	draw_rect(Rect2(-30, -30, 1340, 780), Look.GRASS)
	for item in _decor:
		var p: Vector2 = item.pos
		var s: float = item.size
		if item.kind == 0:
			draw_circle(p + Vector2(2, 3), 8 * s, Look.GRASS_DARK, true, -1.0, true)
			draw_circle(p, 7 * s, Look.STONE, true, -1.0, true)
		elif item.kind == 1:
			draw_circle(p, 3 * s, Look.PAPER, true, -1.0, true)
			draw_circle(p, 1.3 * s, Look.COIN, true, -1.0, true)
		else:
			var tone := Look.GRASS_LIGHT if item.kind < 5 else Look.GRASS_DARK
			for dx in [-4, 0, 4]:
				draw_line(p, p + Vector2(dx, -8) * s, tone, 2.0, true)
	draw_polyline(_road, Look.ROAD_EDGE, 62.0, true)
	draw_polyline(_road, Look.ROAD, 52.0, true)
	# Стрелки на дороге показывают, куда идут враги
	var length := battle.road.get_baked_length()
	var d := 110.0
	while d < length - 120.0:
		var p := battle.road.sample_baked(d)
		var dir := p.direction_to(battle.road.sample_baked(d + 4.0))
		var side := dir.orthogonal()
		draw_polyline([p - dir * 6 + side * 8, p + dir * 4, p - dir * 6 - side * 8], Color(Look.ROAD_EDGE, 0.55), 3.0, true)
		d += 130.0
	_draw_base(battle.road.sample_baked(length))


func _draw_base(p: Vector2) -> void:
	draw_circle(p + Vector2(0, 8), 50, Color(Look.INK, 0.2), true, -1.0, true)
	draw_rect(Rect2(p + Vector2(-38, -26), Vector2(76, 60)), Look.PAPER)
	for x in [-46, 26]:
		draw_rect(Rect2(p + Vector2(x, -40), Vector2(20, 76)), Look.STONE)
		draw_colored_polygon([p + Vector2(x - 5, -40), p + Vector2(x + 10, -66), p + Vector2(x + 25, -40)], Look.HEART)
	draw_circle(p + Vector2(0, 10), 13, Look.INK, true, -1.0, true)
	draw_rect(Rect2(p + Vector2(-13, 10), Vector2(26, 24)), Look.INK)
	draw_line(p + Vector2(0, -26), p + Vector2(0, -62), Look.INK, 3.0, true)
	var wave := sin(_time * 4.0) * 3.0
	draw_colored_polygon([p + Vector2(1, -62), p + Vector2(26, -54 + wave), p + Vector2(1, -46)], Look.COIN)


func _draw_empty_slot(i: int) -> void:
	var p := battle.slots[i]
	var active := i == hovered_slot or i == selected_slot
	draw_circle(p + Vector2(0, 4), SLOT_RADIUS, Color(Look.INK, 0.18), true, -1.0, true)
	draw_circle(p, SLOT_RADIUS, Look.PAPER if active else Look.STONE, true, -1.0, true)
	draw_arc(p, SLOT_RADIUS - 5.0, 0, TAU, 40, Color(Look.INK, 0.25), 2.0, true)
	var ink := Color(Look.INK, 0.9 if active else 0.45)
	draw_line(p - Vector2(8, 0), p + Vector2(8, 0), ink, 4.0)
	draw_line(p - Vector2(0, 8), p + Vector2(0, 8), ink, 4.0)


func _draw_range() -> void:
	var slot := selected_slot if selected_slot >= 0 else hovered_slot
	if slot < 0:
		return
	var reach := 0.0
	if battle.towers.has(slot):
		reach = battle.range_of(battle.towers[slot].kind, battle.towers[slot].level)
	elif preview_kind != "":
		reach = battle.range_of(preview_kind, 1)
	if reach > 0.0:
		draw_circle(battle.slots[slot], reach, Color(1, 1, 1, 0.16), true, -1.0, true)
		draw_arc(battle.slots[slot], reach, 0, TAU, 90, Color(1, 1, 1, 0.8), 2.0, true)


func _draw_tower(i: int) -> void:
	var tower: Battle.Tower = battle.towers[i]
	var p := tower.pos
	if i == selected_slot or i == hovered_slot:
		draw_circle(p, SLOT_RADIUS + 5.0, Look.PAPER, true, -1.0, true)
	draw_circle(p + Vector2(0, 5), SLOT_RADIUS, Color(Look.INK, 0.25), true, -1.0, true)
	draw_circle(p, SLOT_RADIUS, Look.STONE, true, -1.0, true)
	draw_tower_top(self, tower.kind, p, tower.aim, _recoil.get(i, 0.0))
	for n in tower.level:
		var pip := p + Vector2((n - (tower.level - 1) / 2.0) * 13.0, SLOT_RADIUS + 3.0)
		draw_circle(pip, 6.0, Look.INK, true, -1.0, true)
		draw_circle(pip, 4.0, Look.COIN, true, -1.0, true)


## Силуэт башни. Им же рисуются значки на кнопках.
static func draw_tower_top(on: CanvasItem, kind: String, p: Vector2, aim: Vector2, recoil: float) -> void:
	var color: Color = Look.TOWER[kind]
	var side := aim.orthogonal()
	var back := -aim * recoil
	match kind:
		"archer":
			var c := p + back * 3.0
			on.draw_circle(p, 17, color.darkened(0.25), true, -1.0, true)
			on.draw_arc(c + aim * 2.0, 15.0, aim.angle() - 1.25, aim.angle() + 1.25, 16, Look.PAPER, 4.0, true)
			on.draw_line(c - aim * 10.0, c + aim * 20.0, Look.PAPER, 3.0, true)
			on.draw_colored_polygon([c + aim * 28.0, c + aim * 18.0 + side * 6.0, c + aim * 18.0 - side * 6.0], Look.PAPER)
			on.draw_circle(p, 7, color, true, -1.0, true)
		"cannon":
			var c := p + back * 7.0
			on.draw_circle(p, 19, color.lightened(0.15), true, -1.0, true)
			on.draw_line(c, c + aim * 30.0, color.darkened(0.3), 18.0, true)
			on.draw_line(c + aim * 24.0, c + aim * 31.0, Look.INK, 22.0, true)
			on.draw_circle(p, 11, color, true, -1.0, true)
			on.draw_circle(p, 4, Look.COIN, true, -1.0, true)
		"frost":
			var s := 1.0 + recoil * 0.2
			var gem := PackedVector2Array([p + Vector2(0, -24) * s, p + Vector2(14, -4) * s, p + Vector2(0, 18) * s, p + Vector2(-14, -4) * s])
			on.draw_circle(p, 19, Color(color, 0.35), true, -1.0, true)
			on.draw_colored_polygon(gem, color)
			on.draw_colored_polygon([gem[0], gem[1], p + Vector2(0, -4) * s], color.lightened(0.55))
			on.draw_colored_polygon([gem[0], gem[3], p + Vector2(0, -4) * s], color.lightened(0.3))


func _draw_enemy(enemy: Battle.Enemy) -> void:
	var p := enemy.pos
	var r := enemy.radius
	var dir := p.direction_to(battle.road.sample_baked(enemy.distance + 5.0))
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	draw_circle(p + Vector2(0, r * 0.45), r, Color(Look.INK, 0.22), true, -1.0, true)
	p.y -= absf(sin(enemy.distance * 0.09)) * 3.0
	draw_enemy_body(self, enemy.kind, p, r, dir)
	if enemy.slow_left > 0.0:
		draw_arc(p, r + 3.0, 0, TAU, 30, Look.TOWER.frost.lightened(0.4), 3.0, true)
	if enemy.health < enemy.max_health:
		var w := r * 2.0 + 6.0
		var bar := Rect2(p + Vector2(-w / 2.0, -r - 13.0), Vector2(w, 6))
		draw_rect(bar.grow(1.5), Look.INK)
		draw_rect(Rect2(bar.position, Vector2(w * enemy.health / enemy.max_health, 6)), Look.HEART)


static func draw_enemy_body(on: CanvasItem, kind: String, p: Vector2, r: float, dir: Vector2) -> void:
	var color: Color = Look.ENEMY[kind]
	var side := dir.orthogonal()
	match kind:
		"fast":
			on.draw_colored_polygon([p + dir * r * 1.5, p + side * r - dir * r * 0.4, p - dir * r * 1.4, p - side * r - dir * r * 0.4], color)
		"tank":
			var hex := PackedVector2Array()
			for i in 6:
				hex.append(p + dir.rotated(i * TAU / 6.0) * r)
			on.draw_colored_polygon(hex, color)
			hex.append(hex[0])
			on.draw_polyline(hex, Look.STONE, 4.0, true)
		_:
			on.draw_circle(p, r, color, true, -1.0, true)
	for s: float in [-1.0, 1.0]:
		var eye := p + dir * r * 0.35 + side * r * 0.38 * s
		on.draw_circle(eye, r * 0.24, Color.WHITE, true, -1.0, true)
		on.draw_circle(eye + dir * r * 0.08, r * 0.12, Look.INK, true, -1.0, true)


func _draw_shot(shot: Battle.Shot) -> void:
	var dir := shot.pos.direction_to(shot.point)
	match shot.kind:
		"archer":
			draw_line(shot.pos - dir * 14.0, shot.pos, Look.INK, 3.0, true)
		"cannon":
			draw_circle(shot.pos, 7, Look.INK, true, -1.0, true)
		"frost":
			draw_circle(shot.pos, 6, Look.TOWER.frost.lightened(0.5), true, -1.0, true)


func _draw_effect(effect: Dictionary) -> void:
	var t: float = effect.age / effect.life
	match effect.kind:
		"coins":
			var at: Vector2 = effect.pos + Vector2(-14, -20 - t * 26.0)
			var font := ThemeDB.fallback_font
			draw_string_outline(font, at, effect.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(Look.INK, 1.0 - t))
			draw_string(font, at, effect.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(Look.COIN, 1.0 - t))
		"puff":
			for i in 7:
				var at: Vector2 = effect.pos + Vector2.from_angle(i * TAU / 7.0) * (6.0 + t * 24.0)
				draw_circle(at, 6.0 * (1.0 - t), Color(Look.PAPER, 0.9), true, -1.0, true)
		"blast":
			draw_circle(effect.pos, effect.radius * (0.4 + 0.6 * t), Color(effect.color, 0.45 * (1.0 - t)), true, -1.0, true)
			draw_arc(effect.pos, effect.radius * (0.4 + 0.6 * t), 0, TAU, 40, Color(effect.color, 1.0 - t), 3.0, true)
