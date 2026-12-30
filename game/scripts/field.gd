extends Node3D
## Показывает бой в объёме: ставит модели туда, где они находятся по правилам. На правила не влияет.
## Правила считают в точках плоскости, поле боя переводит их в метры: 40 точек = 1 метр.

const Battle = preload("res://scripts/battle.gd")
const Look = preload("res://scripts/look.gd")
const Shape = preload("res://scripts/models/shape.gd")
const Towers = preload("res://scripts/models/tower_models.gd")
const Enemies = preload("res://scripts/models/enemy_models.gd")
const World = preload("res://scripts/models/world_models.gd")
const Crowd = preload("res://scripts/crowd.gd")
const SCALE := 1.0 / 40.0
const AREA := Rect2(-14, -16, 60, 42)
const SLOT_REACH := 0.95
const CELL := 0.4 ## шаг сетки земли, метров
const FLASHES := 2 ## вспышек взрывов одновременно, каждая со своей картой теней
const CASTERS := 2 ## слой тех, кто даёт тень от вспышки: башни и враги
const WAVES := 6 ## столько же в shaders/common.gdshaderinc

var battle: Battle
var hovered_slot := -1
var selected_slot := -1
var preview_kind := ""
var _time := 0.0
var _shake := 0.0
var _camera: Camera3D
var _camera_home: Vector3
var _castle: Node3D
var _flag: MeshInstance3D
var _range: MeshInstance3D
var _slot_nodes: Array[MeshInstance3D] = []
var _slot_meshes: Array[Mesh] = []
var _tower_nodes := {} ## площадка -> { node, top, kind, level, age, recoil, spin }
var _enemy_looks := {} ## Enemy -> { crowd, phase, spot }
var _enemy_crowds := {} ## вид -> толпа на каждый вариант модели
var _shot_starts := {} ## Shot -> откуда вылетел
var _shot_crowds := {}
var _bits: Crowd ## все осколки
var _pieces: Array[Dictionary] = [] ## осколки: pos, turn, speed, size, color, age, life
var _blasts: Array[Dictionary] = []
var _waves: Array[Vector4] = [] ## волны по земле: x, z, возраст, сила
var _next_wave := 0
var _flashes: Array[OmniLight3D] = []
var _popups: Array[Dictionary] = [] ## надписи «+7»
var _materials: Array[ShaderMaterial] = [] ## им нужны время и волны
var _spawned := 0
var _overlay: Node2D


func setup(p_battle: Battle) -> void:
	battle = p_battle
	if _camera == null:
		_make_world()
	for item: Dictionary in _tower_nodes.values():
		item.node.queue_free()
	for blast in _blasts:
		blast.node.queue_free()
	_tower_nodes.clear()
	_blasts.clear()
	_enemy_looks.clear()
	_shot_starts.clear()
	_pieces.clear()
	_waves.clear()
	for flash in _flashes:
		flash.light_energy = 0.0
		flash.visible = false
	for i in WAVES:
		_waves.append(Vector4.ZERO)
	_popups.clear()
	_shake = 0.0
	hovered_slot = -1
	selected_slot = -1
	preview_kind = ""
	battle.enemy_died.connect(_on_enemy_died)
	battle.enemy_leaked.connect(func() -> void: _shake = 0.35)
	battle.shot_landed.connect(_on_shot_landed)
	battle.tower_fired.connect(func(slot: int) -> void:
		if _tower_nodes.has(slot):
			_tower_nodes[slot].recoil = 1.0)


# --- Перевод координат ---

func to_world(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x * SCALE, y, p.y * SCALE)


## Точка экрана над площадкой, у которой открывается окошко.
func screen_of(slot: int) -> Vector2:
	return _camera.unproject_position(to_world(battle.slots[slot], 0.2))


func slot_at(point: Vector2) -> int:
	var origin := _camera.project_ray_origin(point)
	var ray := _camera.project_ray_normal(point)
	for y: float in [0.9, 0.15]:
		var hit := origin + ray * ((y - origin.y) / ray.y)
		for i in battle.slots.size():
			if y > 0.5 and not battle.towers.has(i):
				continue
			if Vector2(hit.x, hit.z).distance_to(battle.slots[i] * SCALE) <= SLOT_REACH:
				return i
	return -1


# --- Каждый кадр ---

## Время боя: на паузе не вызывается.
func advance(dt: float) -> void:
	_time += dt
	_shake = maxf(0.0, _shake - dt)
	_camera.position = _camera_home + Vector3(sin(_time * 71.0), cos(_time * 57.0), 0) * _shake * 0.4
	_flag.rotation.y = 0.35 + sin(_time * 3.0) * 0.3
	for slot: int in _tower_nodes:
		_tower_nodes[slot].recoil = maxf(0.0, _tower_nodes[slot].recoil - dt * (1.5 if _tower_nodes[slot].arm != null else 6.0))
	for i in WAVES:
		_waves[i].z += dt
	for flash in _flashes:
		flash.light_energy = maxf(0.0, flash.light_energy - dt * 4.5)
		flash.visible = flash.light_energy > 0.0
	for blast: Dictionary in _blasts.duplicate():
		blast.age += dt
		var t: float = blast.age / 0.3
		if t >= 1.0:
			blast.node.queue_free()
			_blasts.erase(blast)
		else:
			blast.node.scale = Vector3(1, 0.55, 1) * blast.radius * (0.35 + 0.65 * sqrt(t))
			blast.material.albedo_color.a = 0.55 * (1.0 - t)
	for piece in _pieces:
		piece.age += dt
		piece.speed.y -= 14.0 * dt
		piece.pos += piece.speed * dt
		if piece.pos.y < 0.1:
			piece.pos.y = 0.1
			piece.speed *= 0.4
		piece.turn += Vector3(5, 3, 4) * dt
	_pieces = _pieces.filter(func(piece: Dictionary) -> bool: return piece.age < piece.life)
	for popup: Dictionary in _popups.duplicate():
		popup.age += dt
		if popup.age > 0.8:
			_popups.erase(popup)


func _process(dt: float) -> void:
	if battle == null:
		return
	_show_slots()
	_show_towers(dt)
	_show_enemies()
	_show_shots()
	_show_bits()
	_show_range()
	for material in _materials:
		material.set_shader_parameter("time", _time)
		material.set_shader_parameter("waves", _waves)
	_overlay.queue_redraw()


func _show_slots() -> void:
	for i in _slot_nodes.size():
		_slot_nodes[i].visible = not battle.towers.has(i)
		_slot_nodes[i].mesh = _slot_meshes[1 if i == hovered_slot or i == selected_slot else 0]


func _show_towers(dt: float) -> void:
	for slot: int in _tower_nodes.keys():
		if not battle.towers.has(slot):
			_burst(_tower_nodes[slot].node.position + Vector3.UP * 0.5, Look.STONE, 8)
			_tower_nodes[slot].node.queue_free()
			_tower_nodes.erase(slot)
	for slot: int in battle.towers:
		var tower: Battle.Tower = battle.towers[slot]
		if not _tower_nodes.has(slot) or _tower_nodes[slot].level != tower.level:
			_make_tower(slot, tower)
		var item: Dictionary = _tower_nodes[slot]
		# Новая постройка вырастает с небольшим отскоком
		item.age = minf(item.age + dt * 3.0, 1.0)
		var k: float = item.age - 1.0
		var grow := 1.0 + 2.7 * k * k * k + 1.7 * k * k
		item.node.scale = Vector3(1, maxf(grow, 0.05), 1)
		if item.spin:
			item.top.rotation.y = _time * 1.2
			item.top.position.y = item.top_y + sin(_time * 2.0 + slot) * 0.06
			item.top.scale = Vector3.ONE * (1.0 + item.recoil * 0.25)
		else:
			item.top.rotation.y = lerp_angle(item.top.rotation.y, -tower.aim.angle(), minf(1.0, dt * 14.0))
			item.top.position = Vector3(0, item.top_y, 0) - item.top.basis.x * item.recoil * 0.06
			if item.arm != null:
				# Рычаг бросает вверх и медленно возвращается
				item.arm.rotation.z = lerpf(0.35, -1.35, smoothstep(0.0, 1.0, item.recoil))


func _make_tower(slot: int, tower: Battle.Tower) -> void:
	var aim := -tower.aim.angle()
	if _tower_nodes.has(slot):
		aim = _tower_nodes[slot].top.rotation.y
		_tower_nodes[slot].node.queue_free()
	var model := Towers.build(tower.kind, tower.level)
	var node := Node3D.new()
	node.position = to_world(tower.pos)
	add_child(node)
	_instance(model.base, node).layers |= CASTERS
	var top := _instance(model.top, node)
	top.layers |= CASTERS
	top.position.y = model.top_y
	top.rotation.y = aim
	var arm: MeshInstance3D = null
	if model.has("arm"):
		arm = _instance(model.arm, top)
		arm.layers |= CASTERS
		arm.position = model.arm_at
	_tower_nodes[slot] = { "node": node, "top": top, "arm": arm, "top_y": model.top_y, "spin": model.spin,
		"level": tower.level, "age": 0.0 if tower.level == 1 else 0.45, "recoil": 0.0 }
	_burst(node.position + Vector3.UP * 0.3, Look.PAPER, 8)


func _show_enemies() -> void:
	for enemy: Battle.Enemy in _enemy_looks.keys():
		if enemy.health <= 0.0 or enemy not in battle.enemies:
			if enemy.health <= 0.0:
				_burst(_enemy_looks[enemy].spot + Vector3.UP * 0.4, Look.ENEMY[enemy.kind], 14 if enemy.kind != "troll" else 30)
			_enemy_looks.erase(enemy)
	for crowds: Array in _enemy_crowds.values():
		for crowd: Crowd in crowds:
			crowd.begin()
	for enemy in battle.enemies:
		if not _enemy_looks.has(enemy):
			var crowds: Array = _enemy_crowds[enemy.kind]
			_enemy_looks[enemy] = { "crowd": crowds[_spawned % crowds.size()], "phase": _spawned * 1.7, "ice": 0.0 }
			_spawned += 1
		var item: Dictionary = _enemy_looks[enemy]
		var ahead := battle.road.sample_baked(enemy.distance + 6.0) - battle.road.sample_baked(enemy.distance - 6.0)
		var heavy := enemy.kind == "troll"
		var stride := enemy.distance * (0.07 if heavy else 0.1)
		var hop := absf(sin(stride))
		item.spot = to_world(enemy.pos, 0.07 + hop * (0.03 if heavy else 0.08))
		item.ice = move_toward(item.ice, 1.0 if enemy.slow_left > 0.0 else 0.0, 0.08)
		var turn := Basis.from_euler(Vector3(sin(stride) * 0.08, -ahead.angle(), 0))
		turn = turn * Basis.from_scale(Vector3(1.0 - hop * 0.04, 1.0 + hop * 0.08, 1.0 - hop * 0.04) * (1.0 if heavy else 1.2))
		item.crowd.put(Transform3D(turn, item.spot), Color(item.ice, stride + item.phase, 0, 0))
	for crowds: Array in _enemy_crowds.values():
		for crowd: Crowd in crowds:
			crowd.end()


func _show_shots() -> void:
	for shot: Battle.Shot in _shot_starts.keys():
		if shot not in battle.shots:
			_shot_starts.erase(shot)
	for crowd: Crowd in _shot_crowds.values():
		crowd.begin()
	for shot in battle.shots:
		if not _shot_starts.has(shot):
			_shot_starts[shot] = shot.pos
		var start: Vector2 = _shot_starts[shot]
		var t := clampf(start.distance_to(shot.pos) / maxf(start.distance_to(shot.point), 1.0), 0.0, 1.0)
		# Снаряд спускается с башни, ядро летит дугой
		var y := lerpf(1.3, 0.4, t) + (sin(t * PI) * 1.1 if shot.kind == "catapult" else 0.0)
		var turn := Basis.from_euler(Vector3(0, -shot.pos.angle_to_point(shot.point), -0.25))
		_shot_crowds[shot.kind].put(Transform3D(turn, to_world(shot.pos, y)))
	for crowd: Crowd in _shot_crowds.values():
		crowd.end()


func _show_bits() -> void:
	_bits.begin()
	for piece in _pieces:
		var t: float = piece.age / piece.life
		var turn := Basis.from_euler(piece.turn) * Basis.from_scale(Vector3.ONE * piece.size * (1.0 - t * t))
		_bits.put(Transform3D(turn, piece.pos), piece.color)
	_bits.end()


func _show_range() -> void:
	var slot := selected_slot if selected_slot >= 0 else hovered_slot
	var reach := 0.0
	if slot >= 0 and battle.towers.has(slot):
		reach = battle.range_of(battle.towers[slot].kind, battle.towers[slot].level)
	elif slot >= 0 and preview_kind != "":
		reach = battle.range_of(preview_kind, 1)
	_range.visible = reach > 0.0
	if _range.visible:
		_range.position = to_world(battle.slots[slot], 0.2)
		_range.scale = Vector3(reach * SCALE, 1, reach * SCALE)


## Полоски здоровья и надписи рисуются плоско, чтобы оставались чёткими.
func _draw_overlay() -> void:
	for enemy in battle.enemies:
		if enemy.health < enemy.max_health:
			var p := _camera.unproject_position(to_world(enemy.pos, { "goblin": 1.55, "wolf": 1.35, "troll": 1.95 }[enemy.kind]))
			var w := enemy.radius * 2.0 + 8.0
			var bar := Rect2(p + Vector2(-w / 2.0, -3), Vector2(w, 6))
			_overlay.draw_rect(bar.grow(1.5), Look.INK)
			_overlay.draw_rect(Rect2(bar.position, Vector2(w * enemy.health / enemy.max_health, 6)), Look.HEART)
	var font := ThemeDB.fallback_font
	for popup in _popups:
		var t: float = popup.age / 0.8
		var p := _camera.unproject_position(to_world(popup.pos, 1.2 + t)) - Vector2(14, 0)
		_overlay.draw_string_outline(font, p, popup.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(Look.INK, 1.0 - t))
		_overlay.draw_string(font, p, popup.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(Look.COIN, 1.0 - t))


# --- Вспышки и осколки ---

func _on_enemy_died(pos: Vector2, reward: int) -> void:
	_popups.append({ "pos": pos, "age": 0.0, "text": "+%d" % reward })


func _on_shot_landed(pos: Vector2, kind: String, splash: float) -> void:
	if splash <= 0.0:
		return
	var color: Color = Look.TOWER.rune.lightened(0.4) if kind == "rune" else Look.COIN
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 14
	sphere.rings = 6
	sphere.material = _clear_material(color)
	var node := _instance(sphere, self)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = to_world(pos, 0.1)
	node.scale = Vector3.ONE * 0.01
	_blasts.append({ "node": node, "age": 0.0, "radius": splash * SCALE, "material": sphere.material })
	if kind == "catapult":
		_waves[_next_wave] = Vector4(pos.x * SCALE, pos.y * SCALE, 0.0, 0.3)
		_flashes[_next_wave % FLASHES].position = to_world(pos, 2.2)
		_flashes[_next_wave % FLASHES].light_energy = 1.3
		_next_wave = (_next_wave + 1) % WAVES
	_burst(to_world(pos, 0.3), color if kind == "rune" else Look.ROAD_EDGE, 6)


func _burst(pos: Vector3, color: Color, count: int) -> void:
	for i in count:
		var way := Vector2.from_angle(randf() * TAU) * randf_range(0.8, 2.6)
		_pieces.append({ "pos": pos, "turn": Vector3.ZERO, "color": color, "age": 0.0, "life": randf_range(0.4, 0.7),
			"size": randf_range(0.16, 0.34), "speed": Vector3(way.x, randf_range(2.0, 4.5), way.y) })


# --- Сборка мира, один раз ---

func _make_world() -> void:
	_camera = Camera3D.new()
	_camera.fov = 30.0
	add_child(_camera)
	_camera.look_at_from_position(Vector3(16.35, 28.0, 32.6), Vector3(16.35, 0, 9.1))
	_camera_home = _camera.position

	add_child(World.sun(true))
	var world := WorldEnvironment.new()
	world.environment = World.air()
	add_child(world)
	for i in FLASHES:
		var flash := OmniLight3D.new()
		flash.omni_range = 5.0
		flash.shadow_caster_mask = CASTERS # лес и земля в этой карте теней не нужны
		flash.light_color = Color("ffc88a")
		flash.shadow_enabled = true
		flash.visible = false
		add_child(flash)
		_flashes.append(flash)

	var noise := FastNoiseLite.new()
	noise.seed = 4
	noise.frequency = 0.09
	_make_ground(noise)
	_instance(World.road(battle.road, SCALE), self).material_override = _shader("road")
	_castle = _instance(World.castle(), self)
	_castle.position = to_world(battle.road.sample_baked(battle.road.get_baked_length()))
	_flag = _instance(World.flag(), _castle)
	_flag.position = Vector3(0.3, 4.5, 0)
	_plant(noise)

	_slot_meshes = [Towers.empty_slot(false), Towers.empty_slot(true)]
	for slot in battle.slots:
		var node := _instance(_slot_meshes[0], self)
		node.position = to_world(slot)
		_slot_nodes.append(node)
	for kind: String in battle.rules.enemies:
		var skin := _shader("enemy")
		skin.set_shader_parameter("hip", Enemies.HIP[kind])
		skin.set_shader_parameter("stride", 0.2 if kind == "goblin" else 0.24)
		skin.set_shader_parameter("four_legs", kind == "wolf")
		_enemy_crowds[kind] = range(Enemies.VARIANTS).map(func(v: int) -> Crowd:
			return _crowd(Crowd.new(Enemies.build(kind, v), 64, false, true), skin, CASTERS))
	for kind: String in battle.rules.towers:
		_shot_crowds[kind] = _crowd(Crowd.new(Towers.shot(kind), 128))
	var bit := Shape.new(2)
	bit.surface = Shape.SKIN
	bit.ball(Vector3.ONE * 0.5, Color.WHITE, 0, 0.2)
	_bits = _crowd(Crowd.new(bit.mesh(), 600, true))

	_range = MeshInstance3D.new()
	_range.mesh = _range_mesh()
	_range.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_range)

	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_overlay = Node2D.new()
	layer.add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)


## Метров до ближайшей дороги, площадки или замка.
func _clearance(p: Vector2) -> float:
	var q := p / SCALE
	var best := q.distance_to(battle.road.get_closest_point(q)) * SCALE - 0.6
	for slot in battle.slots:
		best = minf(best, p.distance_to(slot * SCALE) - 0.6)
	return minf(best, p.distance_to(battle.road.sample_baked(battle.road.get_baked_length()) * SCALE) - 1.7)


## Плоская сетка, которую поднимает шейдер ground по карте высот.
func _make_ground(noise: FastNoiseLite) -> void:
	var plane := PlaneMesh.new()
	plane.size = AREA.size
	plane.subdivide_width = int(AREA.size.x / CELL) - 1
	plane.subdivide_depth = int(AREA.size.y / CELL) - 1
	plane.center_offset = Vector3(AREA.get_center().x, 0, AREA.get_center().y)
	var node := _instance(plane, self)
	node.custom_aabb = AABB(Vector3(AREA.position.x, -1, AREA.position.y), Vector3(AREA.size.x, 6, AREA.size.y))
	var material := _shader("ground")
	material.set_shader_parameter("relief", World.relief(AREA, CELL, _clearance, noise))
	material.set_shader_parameter("area", Vector4(AREA.position.x, AREA.position.y, AREA.size.x, AREA.size.y))
	material.set_shader_parameter("cell", CELL)
	material.set_shader_parameter("dark", Look.GRASS_DARK)
	material.set_shader_parameter("light", Look.GRASS_LIGHT)
	node.material_override = material


## Деревья, камни и трава. Высокие деревья не ставим там, где они заслонят дорогу или площадку.
func _plant(noise: FastNoiseLite) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var kinds: Array[Dictionary] = [
		{ "model": World.crag, "variants": 4, "count": 130, "gap": 1.9, "behind": 3.0, "sway": 0.0 },
		{ "model": World.ruin, "variants": 4, "count": 26, "gap": 1.3, "behind": 1.4, "sway": 0.0 },
		{ "model": World.pine, "variants": 4, "count": 260, "gap": 1.0, "behind": 1.7, "sway": 0.03 },
		{ "model": World.leafy, "variants": 4, "count": 120, "gap": 0.9, "behind": 1.6, "sway": 0.05 },
		{ "model": World.rock, "variants": 3, "count": 70, "gap": 0.45, "behind": 0.0, "sway": 0.0 },
		{ "model": World.flower, "variants": 6, "count": 260, "gap": 0.25, "behind": 0.0, "sway": 0.7 },
		{ "model": World.grass, "variants": 4, "count": 9000, "gap": 0.32, "behind": 0.0, "sway": 0.9 },
	]
	for kind in kinds:
		var crowds: Array[Crowd] = []
		var material := _shader("plant")
		material.set_shader_parameter("sway", kind.sway)
		for v: int in kind.variants:
			crowds.append(_crowd(Crowd.new(kind.model.call(v), ceili(float(kind.count) / kind.variants)), material))
			if kind.sway > 0.5:
				crowds[v].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			crowds[v].begin()
		for i: int in kind.count:
			var p := Vector2(rng.randf_range(AREA.position.x, AREA.end.x), rng.randf_range(AREA.position.y, AREA.end.y))
			var spot := _clearance(p)
			if spot > kind.gap and kind.behind > 0.0:
				spot = _clearance(p - Vector2(0, kind.behind))
			if spot < kind.gap:
				continue
			var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.35))
			crowds[i % crowds.size()].put(Transform3D(turn, Vector3(p.x, World.height(p, _clearance, noise), p.y)))
		for crowd in crowds:
			crowd.end()


func _shader(title: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/%s.gdshader" % title)
	Shape.add_patterns(material)
	_materials.append(material)
	return material


func _crowd(crowd: Crowd, material: Material = null, extra_layers := 0) -> Crowd:
	crowd.layers |= extra_layers
	crowd.material_override = material
	add_child(crowd)
	return crowd


func _range_mesh() -> Mesh:
	var result := ArrayMesh.new()
	for ring: Array in [[0.0, 1.0, 0.16], [0.975, 1.0, 0.85]]:
		var points := PackedVector3Array()
		for i in 73:
			var way := Vector2.from_angle(TAU * i / 72.0)
			points.append(Vector3(way.x * ring[0], 0, way.y * ring[0]))
			points.append(Vector3(way.x * ring[1], 0, way.y * ring[1]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
		var material := _clear_material(Color(1, 1, 1, ring[2]))
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		result.surface_set_material(result.get_surface_count() - 1, material)
	return result


func _clear_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _instance(mesh: Mesh, parent: Node) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	parent.add_child(node)
	return node
